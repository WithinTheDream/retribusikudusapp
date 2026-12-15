import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_client.dart';
import '../../services/auth_service.dart';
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
  String _username = '';
  String _email = '';
  String _noHp = '';
  List<dynamic> _wilayahTugas = [];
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
    final token = prefs.getString('token');

    if (mounted) {
      setState(() {
        _nama = prefs.getString('nama') ?? 'Pengguna';
        _role = prefs.getString('role') ?? 'user';
        _username = prefs.getString('username') ?? '';
        _email = prefs.getString('email') ?? '';
        _noHp = prefs.getString('no_hp') ?? '';
      });
    }

    if (token == null) {
      if (mounted) setState(() => _isLoadingStatus = false);
      return;
    }

    final authHeaders = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };

    // 1. Ambil data akun real dari /api/mobile/profile (berlaku untuk Warga & Petugas)
    try {
      final profileRes = await http
          .get(Uri.parse('${ApiClient.baseUrl}/profile'), headers: authHeaders)
          .timeout(const Duration(seconds: 6));

      if (profileRes.statusCode == 200) {
        final body = json.decode(profileRes.body);
        final u = body['data'];
        if (u is Map<String, dynamic>) {
          final nama = u['nama_lengkap']?.toString() ?? _nama;
          final username = u['username']?.toString() ?? _username;
          final email = u['email']?.toString() ?? _email;
          final noHp = u['no_hp']?.toString() ?? _noHp;
          final wilayah = u['wilayah_tugas'] is List
              ? (u['wilayah_tugas'] as List)
              : <dynamic>[];

          await prefs.setString('nama', nama);
          await prefs.setString('username', username);
          await prefs.setString('email', email);
          await prefs.setString('no_hp', noHp);

          if (mounted) {
            setState(() {
              _nama = nama;
              _username = username;
              _email = email;
              _noHp = noHp;
              _wilayahTugas = wilayah;
            });
          }
        }
      }
    } catch (_) {}

    // 2. Ambil data Wajib Retribusi jika role bukan petugas
    if (_role.toLowerCase() != 'petugas') {
      try {
        final url = Uri.parse('${ApiClient.baseUrl}/warga/dashboard');
        final response = await http
            .get(url, headers: authHeaders)
            .timeout(const Duration(seconds: 6));

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final profil = data['data']?['profil'];
          if (mounted) {
            setState(() {
              _profilData = profil is Map<String, dynamic> ? profil : null;
              if (_profilData != null) {
                _hasWajibRetribusiProfile = true;
                _isWajibRetribusiActive =
                    (_profilData!['status_aktif'] == true ||
                    _profilData!['status_aktif'] == 1 ||
                    _profilData!['status_aktif'].toString() == '1');
                if ((_profilData!['nama_lengkap']?.toString() ?? '')
                    .isNotEmpty) {
                  _nama = _profilData!['nama_lengkap'].toString();
                }
                if ((_profilData!['no_hp']?.toString() ?? '').isNotEmpty &&
                    _noHp.isEmpty) {
                  _noHp = _profilData!['no_hp'].toString();
                }
                final userObj = _profilData!['user'];
                if (userObj is Map &&
                    (userObj['email']?.toString() ?? '').isNotEmpty) {
                  _email = userObj['email'].toString();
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

  String _extractKodeWr() {
    return _profilData?['kode']?.toString() ??
        _profilData?['kode_wajib_retribusi']?.toString() ??
        '';
  }

  String _extractNamaDesa() {
    final desa = _profilData?['desa'];
    if (desa is Map) return desa['desa']?.toString() ?? '';
    return desa?.toString() ?? '';
  }

  String _extractNamaKecamatan() {
    final kec = _profilData?['kecamatan'];
    if (kec is Map) return kec['kecamatan']?.toString() ?? '';
    return kec?.toString() ?? '';
  }

  String _extractJenisRetribusi() {
    final jenis = _profilData?['jenis_retribusi'];
    if (jenis is Map) {
      return jenis['nama']?.toString() ??
          jenis['nama_jenis']?.toString() ??
          '-';
    }
    return '-';
  }

  String _extractNamaTps() {
    final tps = _profilData?['tps'];
    if (tps is Map) return tps['nama_tps']?.toString() ?? '-';
    return '-';
  }

  void _showEditProfileSheet() {
    final namaController = TextEditingController(text: _nama);
    final noHpController = TextEditingController(text: _noHp);
    final messenger = ScaffoldMessenger.of(context);
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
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
                'Edit Profil Akun',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Perubahan nomor HP akan disinkronkan dengan data retribusi Anda.',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: namaController,
                decoration: const InputDecoration(
                  labelText: 'Nama Lengkap',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noHpController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Nomor WhatsApp / HP',
                  hintText: 'Contoh: 081234567890',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: isSaving
                    ? null
                    : () async {
                        final namaVal = namaController.text.trim();
                        final noHpVal = noHpController.text.trim();
                        if (namaVal.isEmpty || noHpVal.isEmpty) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Nama lengkap dan nomor HP wajib diisi.',
                              ),
                              backgroundColor: Color(0xFFDC2626),
                            ),
                          );
                          return;
                        }

                        setModalState(() => isSaving = true);
                        try {
                          final prefs = await SharedPreferences.getInstance();
                          final token = prefs.getString('token');
                          final res = await http
                              .put(
                                Uri.parse('${ApiClient.baseUrl}/profile'),
                                headers: {
                                  ...ApiClient.headers,
                                  if (token != null)
                                    'Authorization': 'Bearer $token',
                                },
                                body: json.encode({
                                  'nama_lengkap': namaVal,
                                  'no_hp': noHpVal,
                                }),
                              )
                              .timeout(const Duration(seconds: 8));

                          final data = json.decode(res.body);
                          if (!ctx.mounted) return;
                          if (res.statusCode == 200 &&
                              data['success'] == true) {
                            await prefs.setString('nama', namaVal);
                            await prefs.setString('no_hp', noHpVal);
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _loadProfile();
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('Profil berhasil diperbarui.'),
                                backgroundColor: Color(0xFF059669),
                              ),
                            );
                          } else {
                            setModalState(() => isSaving = false);
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  data['message'] ??
                                      'Gagal memperbarui profil.',
                                ),
                                backgroundColor: const Color(0xFFDC2626),
                              ),
                            );
                          }
                        } catch (e) {
                          if (!ctx.mounted) return;
                          setModalState(() => isSaving = false);
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text('Terjadi kesalahan: $e'),
                              backgroundColor: const Color(0xFFDC2626),
                            ),
                          );
                        }
                      },
                child: isSaving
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

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: const Color(0xFF059669)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value.isNotEmpty ? value : '-',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPetugas = _role.toLowerCase() == 'petugas';
    final kodeWr = _extractKodeWr();
    final desaNama = _extractNamaDesa();
    final kecNama = _extractNamaKecamatan();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      appBar: AppBar(
        title: const Text(
          'Profil Saya',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Color(0xFF0F172A),
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined, color: Color(0xFF059669)),
            tooltip: 'Edit Profil',
            onPressed: _showEditProfileSheet,
          ),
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
                padding: const EdgeInsets.symmetric(
                  vertical: 24.0,
                  horizontal: 20.0,
                ),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 42,
                      backgroundColor: isPetugas
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFEFF6FF),
                      child: Icon(
                        isPetugas ? Icons.badge : Icons.person,
                        size: 48,
                        color: isPetugas
                            ? const Color(0xFF059669)
                            : const Color(0xFF2563EB),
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
                    const SizedBox(height: 4),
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
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.phone_outlined,
                            size: 14,
                            color: Color(0xFF059669),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _noHp,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),

                    // Role & Status Badges
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isPetugas
                                ? const Color(0xFFECFDF5)
                                : const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isPetugas
                                  ? const Color(0xFFA7F3D0)
                                  : const Color(0xFFBFDBFE),
                            ),
                          ),
                          child: Text(
                            isPetugas
                                ? 'PETUGAS LAPANGAN'
                                : 'WAJIB RETRIBUSI',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isPetugas
                                  ? const Color(0xFF047857)
                                  : const Color(0xFF1D4ED8),
                            ),
                          ),
                        ),
                        if (_isLoadingStatus)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'Memuat...',
                              style: TextStyle(
                                fontSize: 11,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          )
                        else if (isPetugas ||
                            (_hasWajibRetribusiProfile &&
                                _isWajibRetribusiActive))
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFFA7F3D0),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle,
                                  color: Color(0xFF059669),
                                  size: 13,
                                ),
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFFFECDD3),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.cancel,
                                  color: Color(0xFFDC2626),
                                  size: 13,
                                ),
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
            const SizedBox(height: 16),

            // Informasi Akun & Objek Retribusi / Wilayah Tugas
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Informasi Akun',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _showEditProfileSheet,
                          icon: const Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: Color(0xFF059669),
                          ),
                          label: const Text(
                            'Ubah',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF059669),
                            ),
                          ),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16, color: Color(0xFFF1F5F9)),
                    _buildInfoRow(
                      Icons.alternate_email_rounded,
                      'Username',
                      _username.isNotEmpty ? '@$_username' : '-',
                    ),
                    _buildInfoRow(
                      Icons.email_outlined,
                      'Email',
                      _email,
                    ),
                    _buildInfoRow(
                      Icons.phone_android_rounded,
                      'Nomor WhatsApp / HP',
                      _noHp.isNotEmpty ? _noHp : 'Belum diisi',
                    ),
                    if (isPetugas) ...[
                      const Divider(height: 16, color: Color(0xFFF1F5F9)),
                      _buildInfoRow(
                        Icons.map_outlined,
                        'Wilayah Tugas',
                        _wilayahTugas.isEmpty
                            ? 'Semua Wilayah Kabupaten Kudus'
                            : _wilayahTugas
                                .map((w) {
                                  final kec = w['kecamatan']?.toString() ?? '';
                                  final des = w['desa']?.toString() ?? '';
                                  if (des.isNotEmpty && kec.isNotEmpty) {
                                    return 'Desa $des, Kec. $kec';
                                  }
                                  return kec.isNotEmpty ? 'Kec. $kec' : '-';
                                })
                                .join(' • '),
                      ),
                    ] else if (_profilData != null) ...[
                      const Divider(height: 16, color: Color(0xFFF1F5F9)),
                      _buildInfoRow(
                        Icons.confirmation_number_outlined,
                        'Kode Wajib Retribusi',
                        kodeWr,
                      ),
                      if ((_profilData!['nik']?.toString() ?? '').isNotEmpty)
                        _buildInfoRow(
                          Icons.badge_outlined,
                          'NIK',
                          _profilData!['nik'].toString(),
                        ),
                      _buildInfoRow(
                        Icons.category_outlined,
                        'Kategori Retribusi',
                        _extractJenisRetribusi(),
                      ),
                      _buildInfoRow(
                        Icons.location_on_outlined,
                        'Alamat Objek Retribusi',
                        [
                          _profilData!['alamat']?.toString() ?? '',
                          if ((_profilData!['rt']?.toString() ?? '')
                                  .isNotEmpty ||
                              (_profilData!['rw']?.toString() ?? '').isNotEmpty)
                            'RT ${_profilData!['rt'] ?? '-'}/RW ${_profilData!['rw'] ?? '-'}',
                          if (desaNama.isNotEmpty) 'Desa $desaNama',
                          if (kecNama.isNotEmpty) 'Kec. $kecNama',
                        ].where((e) => e.trim().isNotEmpty).join(', '),
                      ),
                      _buildInfoRow(
                        Icons.delete_outline_rounded,
                        'TPS Penampungan',
                        _extractNamaTps(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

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
                        child: const Icon(
                          Icons.qr_code_2_rounded,
                          color: Color(0xFF047857),
                          size: 20,
                        ),
                      ),
                      title: const Text(
                        'Kartu Digital WR (QR Code)',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      subtitle: Text(
                        kodeWr.isNotEmpty
                            ? 'Kode: $kodeWr • Tampilkan untuk scan petugas'
                            : 'Tampilkan QR Code resmi rumah Anda',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      trailing: const Icon(
                        Icons.arrow_forward_ios,
                        size: 14,
                        color: Color(0xFF94A3B8),
                      ),
                      onTap: () {
                        final qr = _profilData?['qr_code']?.toString() ?? '';
                        if (qr.isNotEmpty) {
                          WargaQrDialog.show(
                            context,
                            qrData: qr,
                            nama:
                                _profilData?['nama_lengkap']?.toString() ??
                                _nama,
                            kodeWr: kodeWr,
                            alamat: _profilData?['alamat']?.toString(),
                            desa: desaNama.isNotEmpty ? desaNama : null,
                            rt: _profilData?['rt']?.toString(),
                            rw: _profilData?['rw']?.toString(),
                          );
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Akun Anda belum memiliki data Wajib Retribusi Aktif.',
                              ),
                              backgroundColor: Color(0xFFDC2626),
                            ),
                          );
                        }
                      },
                    ),
                    const Divider(
                      height: 1,
                      indent: 60,
                      endIndent: 16,
                      color: Color(0xFFF1F5F9),
                    ),
                    ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                          color: Color(0xFFECFDF5),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.assignment_outlined,
                          color: Color(0xFF059669),
                          size: 20,
                        ),
                      ),
                      title: const Text(
                        'Status Pengajuan Retribusi',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      subtitle: const Text(
                        'Cek persetujuan pendaftaran objek retribusi Anda',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      trailing: const Icon(
                        Icons.arrow_forward_ios,
                        size: 14,
                        color: Color(0xFF94A3B8),
                      ),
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
                      child: const Icon(
                        Icons.settings_outlined,
                        color: Color(0xFF2563EB),
                        size: 20,
                      ),
                    ),
                    title: const Text(
                      'Pengaturan Akun',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    subtitle: const Text(
                      'Ubah sandi, notifikasi & informasi',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    trailing: const Icon(
                      Icons.arrow_forward_ios,
                      size: 14,
                      color: Color(0xFF94A3B8),
                    ),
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
                      child: const Icon(
                        Icons.help_outline,
                        color: Color(0xFFD97706),
                        size: 20,
                      ),
                    ),
                    title: const Text(
                      'Pusat Bantuan & FAQ',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    subtitle: const Text(
                      'Kontak dinas PKPLH & tanya jawab',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    trailing: const Icon(
                      Icons.arrow_forward_ios,
                      size: 14,
                      color: Color(0xFF94A3B8),
                    ),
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
                      child: const Icon(
                        Icons.logout_rounded,
                        color: Color(0xFFDC2626),
                        size: 20,
                      ),
                    ),
                    title: const Text(
                      'Keluar dari Akun',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                    subtitle: const Text(
                      'Logout sesi dari perangkat ini',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    trailing: const Icon(
                      Icons.arrow_forward_ios,
                      size: 14,
                      color: Color(0xFFDC2626),
                    ),
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Konfirmasi Logout'),
                          content: const Text(
                            'Apakah Anda yakin ingin keluar dari aplikasi?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Batal'),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFDC2626),
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () {
                                Navigator.pop(context);
                                _handleLogout();
                              },
                              child: const Text('Logout'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            Center(
              child: Text(
                'Aplikasi Retribusi Kudus v1.0.0\nDinas PKPLH Kabupaten Kudus © 2026',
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
