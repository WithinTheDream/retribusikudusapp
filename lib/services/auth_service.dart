import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_client.dart';
import 'fcm_service.dart';

class AuthService {
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const String _tokenKey = 'auth_token';
  static const String _tokenExpiryKey = 'auth_token_expires_at';

  static Future<void> saveToken(String token, {String? expiresAt}) async {
    try {
      await _secureStorage.write(key: _tokenKey, value: token);
      if (expiresAt != null) {
        await _secureStorage.write(key: _tokenExpiryKey, value: expiresAt);
      }
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, token);
    }
  }

  static Future<String?> getToken() async {
    try {
      final secure = await _secureStorage.read(key: _tokenKey);
      if (secure != null && secure.isNotEmpty) return secure;
    } catch (_) {}

    // Fallback migrasi token lama dari SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString('token') ?? prefs.getString(_tokenKey);
    if (legacy != null && legacy.isNotEmpty) {
      await saveToken(legacy);
      await prefs.remove('token');
      return legacy;
    }
    return null;
  }

  static Future<Map<String, dynamic>> login(
    String username,
    String password,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('${ApiClient.baseUrl}/login'),
            headers: ApiClient.headers,
            body: jsonEncode({
              'email_or_username': username.trim(),
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 15));

      Map<String, dynamic> data = {};
      try {
        data = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {}

      if (response.statusCode == 200 && data['success'] == true) {
        final payload = data['data'] as Map<String, dynamic>;
        final user = payload['user'] as Map<String, dynamic>;
        final token = payload['token']?.toString() ?? '';
        final expiresAt = payload['expires_at']?.toString();

        await saveToken(token, expiresAt: expiresAt);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('user_id', (user['id'] as num).toInt());
        await prefs.setString(
          'role',
          (user['role'] ?? 'user').toString().toLowerCase(),
        );
        await prefs.setString('nama', (user['nama_lengkap'] ?? '').toString());
        await prefs.setString('email', (user['email'] ?? '').toString());
        await prefs.setString('no_hp', (user['no_hp'] ?? '').toString());

        // Sinkronisasi token FCM perangkat ke akun yang baru login
        unawaited(FcmService.syncTokenWithBackend());

        return {
          'success': true,
          'role': (user['role'] ?? 'user').toString().toLowerCase(),
        };
      }

      return {
        'success': false,
        'message':
            data['message']?.toString() ??
            'Login gagal (HTTP ${response.statusCode}).',
      };
    } on TimeoutException {
      return {
        'success': false,
        'message':
            'Koneksi ke server melebihi batas waktu. Periksa jaringan Anda.',
      };
    } catch (e) {
      return {
        'success': false,
        'message':
            ApiClient.isNetworkException(e)
                ? 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.'
                : 'Terjadi kesalahan saat login.',
      };
    }
  }

  /// Validasi sesi token di SplashScreen.
  /// Mengembalikan `true` jika valid (atau tetap diizinkan saat offline),
  /// dan `false` jika token tidak ada / sudah kedaluwarsa / ditolak 401.
  static Future<bool> validateSession() async {
    final token = await getToken();
    if (token == null || token.isEmpty) return false;

    try {
      final expiryRaw = await _secureStorage.read(key: _tokenExpiryKey);
      if (expiryRaw != null && expiryRaw.isNotEmpty) {
        final expiry = DateTime.tryParse(expiryRaw);
        if (expiry != null && DateTime.now().isAfter(expiry)) {
          await clearLocalSessionOnly();
          return false;
        }
      }
    } catch (_) {}

    try {
      final response = await http
          .get(
            Uri.parse('${ApiClient.baseUrl}/profile'),
            headers: {
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        if (body is Map && body['data'] is Map) {
          final user = body['data'] as Map<String, dynamic>;
          final prefs = await SharedPreferences.getInstance();
          if (user['id'] != null) {
            await prefs.setInt('user_id', (user['id'] as num).toInt());
          }
          if (user['role'] != null) {
            await prefs.setString(
              'role',
              user['role'].toString().toLowerCase(),
            );
          }
          if (user['nama_lengkap'] != null) {
            await prefs.setString('nama', user['nama_lengkap'].toString());
          }
          if (user['email'] != null) {
            await prefs.setString('email', user['email'].toString());
          }
        }
        return true;
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        await clearLocalSessionOnly();
        return false;
      }

      return true;
    } catch (_) {
      // Tetap izinkan akses offline jika jaringan tidak tersedia & token lokal masih ada
      return true;
    }
  }

  static Future<bool> isLoggedIn() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  static Future<int?> getUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('user_id');
  }

  static Future<String?> getRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('role')?.toLowerCase();
  }

  static Future<String?> getUserName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('nama');
  }

  static Future<String?> getUserEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('email');
  }

  /// Menghapus sesi lokal milik user aktif TANPA menghapus `fcm_token` perangkat
  /// dan TANPA menghapus data antrean offline SQLite milik akun mana pun.
  static Future<void> clearLocalSessionOnly() async {
    try {
      await _secureStorage.delete(key: _tokenKey);
      await _secureStorage.delete(key: _tokenExpiryKey);
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('user_id');
    await prefs.remove('role');
    await prefs.remove('nama');
    await prefs.remove('email');
    await prefs.remove('no_hp');
  }

  static Future<void> logout() async {
    final token = await getToken();
    final prefs = await SharedPreferences.getInstance();
    final fcmToken = prefs.getString('fcm_token');

    if (token != null && token.isNotEmpty) {
      await FcmService.revokeTokenFromBackend(token: token);
      try {
        await http
            .post(
              Uri.parse('${ApiClient.baseUrl}/logout'),
              headers: {...ApiClient.headers, 'Authorization': 'Bearer $token'},
              body: jsonEncode({
                if (fcmToken != null && fcmToken.isNotEmpty)
                  'fcm_token': fcmToken,
              }),
            )
            .timeout(const Duration(seconds: 6));
      } catch (_) {}
    }

    await clearLocalSessionOnly();
  }
}
