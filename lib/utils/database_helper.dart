import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../core/api_client.dart';

class SyncSummary {
  final int synced;
  final int failedTransient;
  final int requiresAttention;
  final bool unauthorized;

  const SyncSummary({
    required this.synced,
    required this.failedTransient,
    required this.requiresAttention,
    this.unauthorized = false,
  });

  bool get hasAnyActivity =>
      synced > 0 || failedTransient > 0 || requiresAttention > 0;
}

class OfflineSyncStatus {
  static const String pending = 'pending';
  static const String syncing = 'syncing';
  static const String synced = 'synced';
  static const String failed = 'failed';
  static const String requiresAttention = 'requires_attention';
}

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static const int _maxRetryCount = 5;
  static const Uuid _uuid = Uuid();
  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final String path = join(await getDatabasesPath(), 'retribusi_offline.db');
    return openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        await _createV2Table(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          // Migrasi non-destruktif dari skema v1 ke v2
          final oldRows = await db.query('pembayaran_pending');
          await db.execute(
            'ALTER TABLE pembayaran_pending RENAME TO pembayaran_pending_v1',
          );
          await _createV2Table(db);

          for (final row in oldRows) {
            final isSynced = (row['is_synced'] as int? ?? 0) == 1;
            await db.insert('pembayaran_pending', {
              'user_id': 0, // Legacy unowned row — requires attention
              'tagihan_id': row['tagihan_id'],
              'idempotency_key': _uuid.v4(),
              'original_timestamp':
                  row['tanggal_bayar'] ?? DateTime.now().toIso8601String(),
              'synced_at': isSynced ? DateTime.now().toIso8601String() : null,
              'status':
                  isSynced
                      ? OfflineSyncStatus.synced
                      : OfflineSyncStatus.requiresAttention,
              'retry_count': 0,
              'last_error':
                  isSynced
                      ? null
                      : 'Data legacy sebelum isolasi akun — verifikasi manual.',
            });
          }
          await db.execute('DROP TABLE IF EXISTS pembayaran_pending_v1');
        }
      },
    );
  }

  Future<void> _createV2Table(Database db) async {
    await db.execute('''
      CREATE TABLE pembayaran_pending (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        tagihan_id INTEGER NOT NULL,
        idempotency_key TEXT NOT NULL UNIQUE,
        nama_warga TEXT,
        nominal REAL,
        original_timestamp TEXT NOT NULL,
        synced_at TEXT,
        status TEXT NOT NULL DEFAULT 'pending',
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at TEXT,
        last_error TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_pembayaran_user_status ON pembayaran_pending (user_id, status)',
    );
  }

  /// Menyimpan transaksi tunai offline dengan isolasi `user_id` & UUID idempotency key.
  /// Mencegah duplikasi antrean untuk `(user_id, tagihan_id)` yang belum tersinkronisasi.
  Future<int> insertPembayaranPending({
    required int userId,
    required int tagihanId,
    required String originalTimestamp,
    String? namaWarga,
    double? nominal,
    String? idempotencyKey,
  }) async {
    final db = await database;

    final existing = await db.query(
      'pembayaran_pending',
      where: 'user_id = ? AND tagihan_id = ? AND status != ?',
      whereArgs: [userId, tagihanId, OfflineSyncStatus.synced],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      return existing.first['id'] as int;
    }

    return db.insert('pembayaran_pending', {
      'user_id': userId,
      'tagihan_id': tagihanId,
      'idempotency_key': idempotencyKey ?? _uuid.v4(),
      'nama_warga': namaWarga,
      'nominal': nominal,
      'original_timestamp': originalTimestamp,
      'synced_at': null,
      'status': OfflineSyncStatus.pending,
      'retry_count': 0,
      'next_retry_at': null,
      'last_error': null,
    });
  }

  Future<List<Map<String, dynamic>>> getUnsyncedPembayaran(int userId) async {
    final db = await database;
    return db.query(
      'pembayaran_pending',
      where: 'user_id = ? AND status IN (?, ?, ?)',
      whereArgs: [
        userId,
        OfflineSyncStatus.pending,
        OfflineSyncStatus.failed,
        OfflineSyncStatus.requiresAttention,
      ],
      orderBy: 'original_timestamp ASC',
    );
  }

  Future<int> getPendingCount(int userId) async {
    try {
      final db = await database;
      final count = Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COUNT(*) FROM pembayaran_pending WHERE user_id = ? AND status IN (?, ?, ?, ?)',
          [
            userId,
            OfflineSyncStatus.pending,
            OfflineSyncStatus.syncing,
            OfflineSyncStatus.failed,
            OfflineSyncStatus.requiresAttention,
          ],
        ),
      );
      return count ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<int> getRequiresAttentionCount(int userId) async {
    try {
      final db = await database;
      final count = Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COUNT(*) FROM pembayaran_pending WHERE user_id = ? AND status = ?',
          [userId, OfflineSyncStatus.requiresAttention],
        ),
      );
      return count ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Menghitung jadwal retry berikutnya dengan exponential backoff (30s * 2^retry, max 1 jam).
  static DateTime computeNextRetry(int retryCount, {DateTime? now}) {
    final base = now ?? DateTime.now();
    final exponent = min(retryCount, 7);
    final delaySeconds = min(30 * (1 << exponent), 3600);
    return base.add(Duration(seconds: delaySeconds));
  }

  /// Sinkronisasi transaksi offline KHUSUS milik `userId` yang sedang aktif.
  /// Menerapkan exponential backoff & membedakan error jaringan, 401, 4xx permanen, dan 5xx.
  Future<SyncSummary> syncAllPending({
    required String token,
    required int userId,
    bool forceRetry = false,
  }) async {
    int syncedCount = 0;
    int transientFailed = 0;
    int attentionCount = 0;

    try {
      final db = await database;
      final candidates = await db.query(
        'pembayaran_pending',
        where: 'user_id = ? AND status IN (?, ?)',
        whereArgs: [
          userId,
          OfflineSyncStatus.pending,
          OfflineSyncStatus.failed,
        ],
        orderBy: 'original_timestamp ASC',
      );

      if (candidates.isEmpty) {
        final existingAttention = await getRequiresAttentionCount(userId);
        return SyncSummary(
          synced: 0,
          failedTransient: 0,
          requiresAttention: existingAttention,
        );
      }

      final url = Uri.parse('${ApiClient.baseUrl}/petugas/pembayaran/tunai');
      final now = DateTime.now();

      for (final item in candidates) {
        final id = item['id'] as int;
        final retryCount = (item['retry_count'] as int?) ?? 0;
        final nextRetryRaw = item['next_retry_at']?.toString();

        if (!forceRetry && nextRetryRaw != null && nextRetryRaw.isNotEmpty) {
          final nextRetry = DateTime.tryParse(nextRetryRaw);
          if (nextRetry != null && now.isBefore(nextRetry)) {
            continue;
          }
        }

        await db.update(
          'pembayaran_pending',
          {'status': OfflineSyncStatus.syncing},
          where: 'id = ?',
          whereArgs: [id],
        );

        try {
          final response = await http
              .post(
                url,
                headers: {
                  ...ApiClient.headers,
                  'Authorization': 'Bearer $token',
                },
                body: jsonEncode({
                  'tagihan_id': item['tagihan_id'],
                  'tanggal_bayar': item['original_timestamp'],
                  'idempotency_key': item['idempotency_key'],
                }),
              )
              .timeout(const Duration(seconds: 10));

          if (response.statusCode == 401) {
            // Kembalikan ke pending agar tidak hilang, lalu hentikan sync untuk re-login
            await db.update(
              'pembayaran_pending',
              {
                'status': OfflineSyncStatus.pending,
                'last_error':
                    'Sesi kedaluwarsa (HTTP 401). Login ulang untuk sinkronisasi.',
              },
              where: 'id = ?',
              whereArgs: [id],
            );
            await ApiClient.handleAuthStatusCode(401);
            return SyncSummary(
              synced: syncedCount,
              failedTransient: transientFailed,
              requiresAttention: attentionCount,
              unauthorized: true,
            );
          }

          Map<String, dynamic> body = {};
          try {
            body = jsonDecode(response.body) as Map<String, dynamic>;
          } catch (_) {}

          if (response.statusCode == 200 && body['success'] == true) {
            await db.update(
              'pembayaran_pending',
              {
                'status': OfflineSyncStatus.synced,
                'synced_at': DateTime.now().toIso8601String(),
                'last_error': null,
                'next_retry_at': null,
              },
              where: 'id = ?',
              whereArgs: [id],
            );
            syncedCount++;
          } else if (response.statusCode >= 400 && response.statusCode < 500) {
            // Error permanen (403, 404, 409, 422): JANGAN retry tanpa batas!
            await db.update(
              'pembayaran_pending',
              {
                'status': OfflineSyncStatus.requiresAttention,
                'last_error':
                    body['message']?.toString() ??
                    'Ditolak server (HTTP ${response.statusCode}).',
                'next_retry_at': null,
              },
              where: 'id = ?',
              whereArgs: [id],
            );
            attentionCount++;
          } else {
            // 5xx server error: retry dengan exponential backoff
            await _recordTransientFailure(
              db,
              id,
              retryCount,
              body['message']?.toString() ??
                  'Gangguan server (HTTP ${response.statusCode}).',
            );
            if (retryCount + 1 >= _maxRetryCount) {
              attentionCount++;
            } else {
              transientFailed++;
            }
          }
        } catch (e) {
          // Network / timeout error: retry dengan exponential backoff
          await _recordTransientFailure(
            db,
            id,
            retryCount,
            ApiClient.isNetworkException(e)
                ? 'Koneksi jaringan tidak tersedia.'
                : 'Gagal mengirim transaksi.',
          );
          if (retryCount + 1 >= _maxRetryCount) {
            attentionCount++;
          } else {
            transientFailed++;
          }
        }
      }
    } catch (_) {}

    return SyncSummary(
      synced: syncedCount,
      failedTransient: transientFailed,
      requiresAttention: attentionCount,
    );
  }

  Future<void> _recordTransientFailure(
    Database db,
    int id,
    int currentRetryCount,
    String errorMessage,
  ) async {
    final nextCount = currentRetryCount + 1;
    final exceeded = nextCount >= _maxRetryCount;
    await db.update(
      'pembayaran_pending',
      {
        'status':
            exceeded
                ? OfflineSyncStatus.requiresAttention
                : OfflineSyncStatus.failed,
        'retry_count': nextCount,
        'next_retry_at':
            exceeded ? null : computeNextRetry(nextCount).toIso8601String(),
        'last_error': errorMessage,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
