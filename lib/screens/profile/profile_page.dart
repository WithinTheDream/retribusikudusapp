import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_client.dart';
import '../../services/auth_service.dart';
import '../../utils/database_helper.dart';
import '../auth/login_screen.dart';
import 'settings_page.dart';
import 'help_center_page.dart';
import 'status_pengajuan_page.dart';
import '../../widgets/warga_qr_dialog.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  String _nama = '';
  String _role = '';
  String _email = '';
  String _noHp = '';
  bool _isWajibRetribusiActive = false;
  bool _hasWajibRetribusiProfile = false;
  bool _isLoadingStatus = true;
  Map<String, dynamic>? _profilData;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await AuthService.getToken();
    setState(() {
      _nama = prefs.getString('nama') ?? 'Pengguna';
      _role = prefs.getString('role') ?? 'user';
      _email = prefs.getString('email') ?? '';
      _noHp = prefs.getString('no_hp') ?? '';
    });

    if (token != null && token.isNotEmpty) {
      // Ambil profil user terbaru untuk Warga maupun Petugas
      try {
        final profileRes = await ApiClient.get('/profile');
        if (profileRes.statusCode == 200) {
          final decoded = json.decode(profileRes.body);
          final user = decoded['data']?['user'] ?? decoded['data'];
          if (user is Map<String, dynamic> && mounted) {
            final apiNama = user['nama_lengkap']?.toString();
            final apiEmail = user['email']?.toString();
            final apiNoHp = user['no_hp']?.toString();
            setState(() {
              if (apiNama != null && apiNama.isNotEmpty) _nama = apiNama;
              if (apiEmail != null && apiEmail.isNotEmpty) _email = apiEmail;
              if (apiNoHp != null) _noHp = apiNoHp;
            });
            if (apiNama != null && apiNama.isNotEmpty) {
              await prefs.setString('nama', apiNama);
            }
            if (apiEmail != null && apiEmail.isNotEmpty) {
              await prefs.setString('email', apiEmail);
            }
            if (apiNoHp != null) {
              await prefs.setString('no_hp', apiNoHp);
            }
          }
        }
      } catch (_) {}
    }

    if (_role.toLowerCase() != 'petugas' && token != null && token.isNotEmpty) {
      try {
        final response = await ApiClient.get('/warga/dashboard');

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final profil = data['data']?['profil'];
          if (mounted) {
            setState(() {
              _profilData = profil is Map<String, dynamic> ? profil : null;
              if (_profilData != null) {
                _hasWajibRetribusiProfile = true;
                _isWajibRetribusiActive = (_profilData!['status_aktif'] == true ||
                    _profilData!['status_aktif'] == 1 ||
                    _profilData!['status_aktif'].toString() == '1');
                if (_profilData!['nama_lengkap'] != null &&
                    _profilData!['nama_lengkap'].toString().isNotEmpty) {
                  _nama = _profilData!['nama_lengkap'].toString();
                }
                final emailFromApi = _profilData!['email']?.toString() ??
                    _profilData!['user']?['email']?.toString();
                if (emailFromApi != null && emailFromApi.isNotEmpty) {
                  _email = emailFromApi;
                }
              } else {
                _hasWajibRetribusiProfile = false;
                _isWajibRetribusiActive = false;
              }
              _isLoadingStatus = false;
            });
          }
        } else {
          if (mounted) setState(() => _isLoadingStatus = false);
        }
      } catch (_) {
        if (mounted) setState(() => _isLoadingStatus = false);
      }
    } else {
      if (mounted) {
        setState(() {
          _isLoadingStatus = false;
          _isWajibRetribusiActive = true;
        });
      }
    }
  }

  void _showEditProfileSheet() {
    final namaController = TextEditingController(text: _nama);
    final emailController = TextEditingController(text: _email);
    final noHpController = TextEditingController(text: _noHp);
    bool isSaving = false;
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xFFCBD5E1),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Edit Profil Saya',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Perbarui nama lengkap, email, dan nomor HP aktif Anda.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (errorMsg != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFFECACA)),
                          ),
                          child: Text(
                            errorMsg!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFFB91C1C),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: namaController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Nama Lengkap*',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.all(Radius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Alamat Email*',
                          prefixIcon: Icon(Icons.email_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.all(Radius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: noHpController,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Nomor HP / WhatsApp*',
                          hintText: 'Contoh: 081234567890',
                          prefixIcon: Icon(Icons.phone_android_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.all(Radius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed:
                            isSaving
                                ? null
                                : () async {
                                  final nama = namaController.text.trim();
                                  final email = emailController.text.trim();
                                  final noHp = noHpController.text.trim();

                                  if (nama.isEmpty ||
                                      email.isEmpty ||
                                      noHp.length < 8) {
                                    setSheetState(() {
                                      errorMsg =
                                          'Nama lengkap, email valid, dan nomor HP (min. 8 karakter) wajib diisi.';
                                    });
                                    return;
                                  }

                                  setSheetState(() {
                                    isSaving = true;
                                    errorMsg = null;
                                  });

                                  try {
                                    final response = await ApiClient.put(
                                      '/profile',
                                      body: json.encode({
                                        'nama_lengkap': nama,
                                        'email': email,
                                        'no_hp': noHp,
                                      }),
                                    );
                                    final decoded = json.decode(response.body);
                                    if (response.statusCode == 200 &&
                                        decoded['success'] == true) {
                                      final updated =
                                          decoded['data']?['user'] ??
                                          decoded['data'];
                                      final newNama =
                                          updated?['nama_lengkap']
                                              ?.toString() ??
                                          nama;
                                      final newEmail =
                                          updated?['email']?.toString() ??
                                          email;
                                      final newNoHp =
                                          updated?['no_hp']?.toString() ?? noHp;

                                      final prefs =
                                          await SharedPreferences.getInstance();
                                      await prefs.setString('nama', newNama);
                                      await prefs.setString('email', newEmail);
                                      await prefs.setString('no_hp', newNoHp);

                                      if (mounted) {
                                        setState(() {
                                          _nama = newNama;
                                          _email = newEmail;
                                          _noHp = newNoHp;
                                        });
                                      }
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      if (mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              '✓ Profil berhasil diperbarui.',
                                            ),
                                            backgroundColor: Color(0xFF059669),
                                          ),
                                        );
                                      }
                                    } else {
                                      String msg =
                                          decoded['message']?.toString() ??
                                          'Gagal memperbarui profil.';
                                      if (decoded['errors'] is Map) {
                                        final errs =
                                            (decoded['errors'] as Map).values
                                                .expand(
                                                  (v) =>
                                                      v is List ? v : [v],
                                                )
                                                .join(', ');
                                        if (errs.isNotEmpty) msg = errs;
                                      }
                                      setSheetState(() {
                                        isSaving = false;
                                        errorMsg = msg;
                                      });
                                    }
                                  } catch (e) {
                                    setSheetState(() {
                                      isSaving = false;
                                      errorMsg =
                                          ApiClient.isNetworkException(e)
                                              ? 'Tidak dapat terhubung ke server.'
                                              : 'Terjadi kesalahan saat menyimpan profil.';
                                    });
                                  }
                                },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child:
                            isSaving
                                ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                                : const Text(
                                  'SIMPAN PERUBAHAN',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmLogout() async {
    final userId = await AuthService.getUserId();
    int pendingOffline = 0;
    if (_role.toLowerCase() == 'petugas' && userId != null) {
      pendingOffline = await DatabaseHelper().getPendingCount(userId);
    }

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Konfirmasi Logout'),
        content: Text(
          pendingOffline > 0
              ? 'PERINGATAN: Anda masih memiliki $pendingOffline transaksi pembayaran offline yang belum tersinkronisasi ke server.\n\nTransaksi tersebut tetap aman tersimpan di perangkat untuk akun Anda, namun disarankan untuk menyinkronkannya terlebih dahulu. Tetap keluar?'
              : 'Apakah Anda yakin ingin keluar dari aplikasi?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(dialogCtx);
              _handleLogout();
            },
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }

  void _handleLogout() async {
    await AuthService.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPetugas = _role.toLowerCase() == 'petugas';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      appBar: AppBar(
        title: const Text('Profil Saya', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
        backgroundColor: Colors.white,
        elevation: 0.5,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFF0F172A)),
            tooltip: 'Segarkan Status',
            onPressed: () {
              setState(() => _isLoadingStatus = true);
              _loadProfile();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadProfile,
        color: const Color(0xFF059669),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16.0),
          children: [
            // Header Card Identitas & Status
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24.0, horizontal: 20.0),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 42,
                    backgroundColor: isPetugas ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF),
                    child: Icon(
                      isPetugas ? Icons.badge : Icons.person,
                      size: 48,
                      color: isPetugas ? const Color(0xFF059669) : const Color(0xFF2563EB),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _nama,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _email.isNotEmpty
                        ? _email
                        : (isPetugas
                            ? 'Petugas Lapangan Kudus'
                            : 'Wajib Retribusi Warga'),
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  if (_noHp.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      _noHp,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _showEditProfileSheet,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text(
                      'Edit Profil',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF047857),
                      side: const BorderSide(color: Color(0xFFA7F3D0)),
                      backgroundColor: const Color(0xFFECFDF5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Role & Status Badges
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      // Role Pill
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: isPetugas ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isPetugas ? const Color(0xFFA7F3D0) : const Color(0xFFBFDBFE),
                          ),
                        ),
                        child: Text(
                          isPetugas ? 'PETUGAS LAPANGAN' : 'WAJIB RETRIBUSI',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isPetugas ? const Color(0xFF047857) : const Color(0xFF1D4ED8),
                          ),
                        ),
                      ),

                      // Status Aktif / Inaktif Pill
                      if (_isLoadingStatus)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text('Memuat...', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                        )
                      else if (isPetugas || (_hasWajibRetribusiProfile && _isWajibRetribusiActive))
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFA7F3D0)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.check_circle, color: Color(0xFF059669), size: 13),
                              SizedBox(width: 4),
                              Text(
                                'STATUS: AKTIF',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF047857),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFFECDD3)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.cancel, color: Color(0xFFDC2626), size: 13),
                              SizedBox(width: 4),
                              Text(
                                'STATUS: BELUM AKTIF',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFB91C1C),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Menu List Card
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            color: Colors.white,
            child: Column(
              children: [
                if (!isPetugas) ...[
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Color(0xFFECFDF5),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.qr_code_2_rounded, color: Color(0xFF047857), size: 20),
                    ),
                    title: const Text(
                      'Kartu Digital WR (QR Code)',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF1E293B)),
                    ),
                    subtitle: Text(
                      _profilData?['kode_wajib_retribusi'] != null
                          ? 'Kode: ${_profilData!['kode_wajib_retribusi']} • Tampilkan untuk scan'
                          : 'Tampilkan QR Code resmi rumah Anda',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Color(0xFF94A3B8)),
                    onTap: () {
                      final qr = _profilData?['qr_code']?.toString() ?? '';
                      if (qr.isNotEmpty) {
                        final desaRaw = _profilData?['nama_desa'] ??
                            (_profilData?['desa'] is Map
                                ? _profilData!['desa']['desa']
                                : _profilData?['desa']);
                        WargaQrDialog.show(
                          context,
                          qrData: qr,
                          nama: _profilData?['nama_lengkap']?.toString() ?? _nama,
                          kodeWr: (_profilData?['kode_wajib_retribusi'] ?? _profilData?['kode'])?.toString() ?? '',
                          alamat: _profilData?['alamat']?.toString(),
                          desa: desaRaw?.toString(),
                          rt: _profilData?['rt']?.toString(),
                          rw: _profilData?['rw']?.toString(),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Akun Anda belum memiliki data Wajib Retribusi Aktif.'),
                            backgroundColor: Color(0xFFDC2626),
                          ),
                        );
                      }
                    },
                  ),
                  const Divider(height: 1, indent: 60, endIndent: 16, color: Color(0xFFF1F5F9)),
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Color(0xFFECFDF5),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.assignment_outlined, color: Color(0xFF059669), size: 20),
                    ),
                    title: const Text(
                      'Status Pengajuan Retribusi',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF1E293B)),
                    ),
                    subtitle: const Text(
                      'Cek persetujuan pendaftaran objek retribusi Anda',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Color(0xFF94A3B8)),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const StatusPengajuanPage(),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                ],
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: Color(0xFFEFF6FF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.settings_outlined, color: Color(0xFF2563EB), size: 20),
                  ),
                  title: const Text(
                    'Pengaturan Akun',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF1E293B)),
                  ),
                  subtitle: const Text('Ubah sandi, notifikasi & informasi', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Color(0xFF94A3B8)),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const SettingsPage(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFFBEB),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.help_outline, color: Color(0xFFD97706), size: 20),
                  ),
                  title: const Text(
                    'Pusat Bantuan & FAQ',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF1E293B)),
                  ),
                  subtitle: const Text('Kontak dinas PKPLH & tanya jawab', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Color(0xFF94A3B8)),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const HelpCenterPage(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFEF2F2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.logout_rounded, color: Color(0xFFDC2626), size: 20),
                  ),
                  title: const Text(
                    'Keluar dari Akun',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                  subtitle: const Text('Logout sesi dari perangkat ini', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                  trailing: const Icon(
                    Icons.arrow_forward_ios,
                    size: 14,
                    color: Color(0xFFDC2626),
                  ),
                  onTap: _confirmLogout,
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          Center(
            child: Text(
              'Aplikasi Retribusi Kudus v1.0.0\nKabupaten Kudus © 2026',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    ),
  );
}
}
