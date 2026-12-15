import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_client.dart';
import 'map_picker_page.dart';

class PengajuanScreen extends StatefulWidget {
  final Map<String, dynamic>? existingPengajuan;

  const PengajuanScreen({super.key, this.existingPengajuan});

  @override
  State<PengajuanScreen> createState() => _PengajuanScreenState();
}

class _PengajuanScreenState extends State<PengajuanScreen> {
  final _nikController = TextEditingController();
  final _namaLengkapController = TextEditingController();
  final _noHpController = TextEditingController();
  final _namaUsahaController = TextEditingController();
  final _npwpController = TextEditingController();
  final _nibController = TextEditingController();
  final _alamatController = TextEditingController();
  final _rtController = TextEditingController();
  final _rwController = TextEditingController();
  final _koordinatController = TextEditingController();
  LatLng? _pinnedLocation;

  final ImagePicker _picker = ImagePicker();
  XFile? _ktpImageFile;
  bool _isLoading = false;
  bool _isLoadingMaster = true;

  // Master Data State
  List<dynamic> _jenisRetribusis = [];
  List<dynamic> _kecamatans = [];
  List<dynamic> _desas = [];

  int? _selectedJenisRetribusiId;
  int? _selectedKecamatanId;
  int? _selectedDesaId;

  bool get _isEditMode => widget.existingPengajuan != null;
  String? _existingKtpUrl;

  @override
  void initState() {
    super.initState();
    _prefillExistingIfAny();
    _loadUserInitialData();
    _fetchMasterData();
  }

  void _prefillExistingIfAny() {
    final p = widget.existingPengajuan;
    if (p == null) return;

    _nikController.text = p['nik']?.toString() ?? '';
    _namaLengkapController.text = p['nama_lengkap']?.toString() ?? '';
    _noHpController.text = p['no_hp']?.toString() ?? '';
    _namaUsahaController.text = p['nama_usaha']?.toString() ?? '';
    _npwpController.text = p['npwp']?.toString() ?? '';
    _nibController.text = p['nib']?.toString() ?? '';
    _alamatController.text = p['alamat']?.toString() ?? '';
    _rtController.text = p['rt']?.toString() ?? '';
    _rwController.text = p['rw']?.toString() ?? '';

    _selectedJenisRetribusiId = int.tryParse(p['jenis_retribusi_id']?.toString() ?? '');
    _selectedKecamatanId = int.tryParse(p['kecamatan_id']?.toString() ?? '');
    final existingDesaId = int.tryParse(p['desa_id']?.toString() ?? '');

    final lat = double.tryParse(p['lat']?.toString() ?? '');
    final lng = double.tryParse(p['lokasi_long']?.toString() ?? '');
    if (lat != null && lng != null) {
      _pinnedLocation = LatLng(lat, lng);
      _koordinatController.text = '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}';
    }

    if (p['dokumen'] is List && (p['dokumen'] as List).isNotEmpty) {
      final firstDoc = (p['dokumen'] as List).first;
      if (firstDoc is Map) {
        _existingKtpUrl = ApiClient.resolveMediaUrl(firstDoc['file_path']?.toString());
      }
    }

    if (_selectedKecamatanId != null) {
      _fetchDesa(_selectedKecamatanId!, presetDesaId: existingDesaId);
    }
  }

  @override
  void dispose() {
    _nikController.dispose();
    _namaLengkapController.dispose();
    _noHpController.dispose();
    _namaUsahaController.dispose();
    _npwpController.dispose();
    _nibController.dispose();
    _alamatController.dispose();
    _rtController.dispose();
    _rwController.dispose();
    _koordinatController.dispose();
    super.dispose();
  }

  Future<void> _loadUserInitialData() async {
    final prefs = await SharedPreferences.getInstance();
    final nama = prefs.getString('nama');
    final noHp = prefs.getString('no_hp');
    final token = prefs.getString('token');

    if (mounted) {
      setState(() {
        if (_namaLengkapController.text.isEmpty && nama != null && nama.isNotEmpty) {
          _namaLengkapController.text = nama;
        }
        if (_noHpController.text.isEmpty && noHp != null && noHp.isNotEmpty) {
          _noHpController.text = noHp;
        }
      });
    }

    // Jika no_hp belum tersimpan di lokal (sesi lama), ambil dari /profile
    if ((noHp == null || noHp.isEmpty) && token != null) {
      try {
        final res = await http.get(
          Uri.parse('${ApiClient.baseUrl}/profile'),
          headers: {
            ...ApiClient.headers,
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 5));
        if (res.statusCode == 200) {
          final body = json.decode(res.body);
          final userData = body['data'];
          if (userData is Map && mounted) {
            final serverNoHp = userData['no_hp']?.toString() ?? '';
            final serverNama = userData['nama_lengkap']?.toString() ?? '';
            if (serverNoHp.isNotEmpty) {
              await prefs.setString('no_hp', serverNoHp);
            }
            setState(() {
              if (_namaLengkapController.text.isEmpty && serverNama.isNotEmpty) {
                _namaLengkapController.text = serverNama;
              }
              if (_noHpController.text.isEmpty && serverNoHp.isNotEmpty) {
                _noHpController.text = serverNoHp;
              }
            });
          }
        }
      } catch (_) {}
    }
  }

  Future<void> _fetchMasterData() async {
    try {
      final resJenis = await http.get(
        Uri.parse('${ApiClient.baseUrl}/master/jenis-retribusi'),
        headers: ApiClient.headers,
      );
      final resKec = await http.get(
        Uri.parse('${ApiClient.baseUrl}/master/kecamatan'),
        headers: ApiClient.headers,
      );

      if (resJenis.statusCode == 200 && resKec.statusCode == 200) {
        final dataJenis = json.decode(resJenis.body)['data'] ?? [];
        final dataKec = json.decode(resKec.body)['data'] ?? [];

        if (mounted) {
          setState(() {
            _jenisRetribusis = dataJenis;
            _kecamatans = dataKec;
            _isLoadingMaster = false;
          });
        }
      } else {
        _setFallbackMasterData();
      }
    } catch (_) {
      _setFallbackMasterData();
    }
  }

  void _setFallbackMasterData() {
    if (!mounted) return;
    setState(() {
      _isLoadingMaster = false;
      if (_jenisRetribusis.isEmpty) {
        _jenisRetribusis = [
          {'id': 1, 'nama': 'Rumah Tinggal'},
          {'id': 2, 'nama': 'Komersial / Usaha'},
          {'id': 3, 'nama': 'Instansi / Industri'},
        ];
      }
      if (_kecamatans.isEmpty) {
        _kecamatans = [
          {'id': 1, 'kecamatan': 'Kota Kudus'},
          {'id': 2, 'kecamatan': 'Jati'},
          {'id': 3, 'kecamatan': 'Bae'},
          {'id': 4, 'kecamatan': 'Gebog'},
          {'id': 5, 'kecamatan': 'Kaliwungu'},
          {'id': 6, 'kecamatan': 'Dawe'},
          {'id': 7, 'kecamatan': 'Mejobo'},
          {'id': 8, 'kecamatan': 'Jekulo'},
          {'id': 9, 'kecamatan': 'Undaan'},
        ];
      }
    });
  }

  Future<void> _fetchDesa(int kecamatanId, {int? presetDesaId}) async {
    setState(() {
      _desas = [];
      _selectedDesaId = presetDesaId;
    });

    try {
      final resDesa = await http.get(
        Uri.parse('${ApiClient.baseUrl}/master/desa/$kecamatanId'),
        headers: ApiClient.headers,
      );
      if (resDesa.statusCode == 200) {
        final data = json.decode(resDesa.body)['data'] ?? [];
        if (mounted) {
          setState(() {
            _desas = data;
            if (presetDesaId != null) {
              final exists = _desas.any(
                (d) => int.tryParse(d['id'].toString()) == presetDesaId,
              );
              _selectedDesaId = exists ? presetDesaId : null;
            }
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (picked != null) {
        setState(() => _ktpImageFile = picked);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memilih gambar: $e')),
      );
    }
  }

  void _showImageSourceDialog() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Pilih Sumber Foto KTP',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE0F2FE),
                  child: Icon(Icons.camera_alt, color: Color(0xFF0284C7)),
                ),
                title: const Text('Buka Kamera', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDCFCE7),
                  child: Icon(Icons.photo_library, color: Color(0xFF16A34A)),
                ),
                title: const Text('Pilih dari Galeri', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openMapPicker() async {
    LatLng initialPoint = _pinnedLocation ?? const LatLng(-6.804825, 110.840660);
    if (_koordinatController.text.isNotEmpty) {
      final parts = _koordinatController.text.split(RegExp(r'[, ]+'));
      if (parts.length >= 2) {
        final lat = double.tryParse(parts[0]);
        final lng = double.tryParse(parts[1]);
        if (lat != null && lng != null) {
          initialPoint = LatLng(lat, lng);
        }
      }
    }

    final picked = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (context) => MapPickerPage(initialLocation: initialPoint),
      ),
    );

    if (picked != null) {
      setState(() {
        _pinnedLocation = picked;
        _koordinatController.text =
            "${picked.latitude.toStringAsFixed(6)}, ${picked.longitude.toStringAsFixed(6)}";
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✓ Titik lokasi berhasil di-pin dari peta!'),
          backgroundColor: Color(0xFF059669),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _submitPengajuan() async {
    // 1. Validasi Form
    if (_nikController.text.trim().length != 16) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('NIK harus terdiri dari tepat 16 digit!')),
      );
      return;
    }

    if (_namaLengkapController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama Lengkap Pemohon wajib diisi!')),
      );
      return;
    }

    if (_selectedJenisRetribusiId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan pilih Jenis Retribusi!')),
      );
      return;
    }

    if (_selectedKecamatanId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan pilih Kecamatan!')),
      );
      return;
    }

    if (_selectedDesaId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan pilih Desa / Kelurahan!')),
      );
      return;
    }

    if (_alamatController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alamat jalan/lokasi wajib diisi!')),
      );
      return;
    }

    if (_rtController.text.trim().isEmpty || _rwController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('RT dan RW wajib diisi!')),
      );
      return;
    }

    if (_noHpController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nomor WhatsApp / HP wajib diisi!')),
      );
      return;
    }

    // 2. Validasi & Parsing Single Coordinate Input
    final rawCoord = _koordinatController.text.trim();
    if (rawCoord.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Titik koordinat Latitude & Longitude wajib diisi untuk penugasan petugas!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    List<String> parts = [];
    if (rawCoord.contains(',')) {
      parts = rawCoord.split(',');
    } else if (rawCoord.contains(' ')) {
      parts = rawCoord.split(RegExp(r'\s+'));
    }

    if (parts.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Format koordinat tidak valid. Contoh format: -6.804825, 110.840660'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final latStr = parts[0].trim();
    final longStr = parts[1].trim();
    final latVal = double.tryParse(latStr);
    final longVal = double.tryParse(longStr);

    if (latVal == null || longVal == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nilai Latitude dan Longitude harus berupa angka desimal valid!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (_ktpImageFile == null && !_isEditMode) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan upload foto KTP terlebih dahulu!')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      final url = _isEditMode
          ? Uri.parse('${ApiClient.baseUrl}/warga/pengajuan/${widget.existingPengajuan!['id']}/perbaiki')
          : Uri.parse('${ApiClient.baseUrl}/warga/pengajuan');

      final request = http.MultipartRequest('POST', url);
      request.headers.addAll({
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });

      request.fields['nik'] = _nikController.text.trim();
      request.fields['nama_lengkap'] = _namaLengkapController.text.trim();
      request.fields['nama_usaha'] = _namaUsahaController.text.trim();
      request.fields['npwp'] = _npwpController.text.trim();
      request.fields['nib'] = _nibController.text.trim();
      request.fields['jenis_retribusi_id'] = _selectedJenisRetribusiId.toString();
      request.fields['kecamatan_id'] = _selectedKecamatanId.toString();
      request.fields['desa_id'] = _selectedDesaId.toString();
      request.fields['alamat'] = _alamatController.text.trim();
      request.fields['rt'] = _rtController.text.trim();
      request.fields['rw'] = _rwController.text.trim();
      request.fields['lat'] = latVal.toString();
      request.fields['lokasi_long'] = longVal.toString();
      request.fields['koordinat'] = rawCoord;
      request.fields['no_hp'] = _noHpController.text.trim();

      // Unggah Dokumen KTP (wajib saat baru; opsional saat perbaikan jika tidak diganti)
      if (_ktpImageFile != null) {
        if (kIsWeb) {
          final bytes = await _ktpImageFile!.readAsBytes();
          request.files.add(
            http.MultipartFile.fromBytes(
              'dokumen[KTP]',
              bytes,
              filename: _ktpImageFile!.name,
            ),
          );
        } else {
          request.files.add(
            await http.MultipartFile.fromPath(
              'dokumen[KTP]',
              _ktpImageFile!.path,
              filename: _ktpImageFile!.name,
            ),
          );
        }
      }

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      final data = json.decode(response.body);

      if (!mounted) return;

      if ((response.statusCode == 200 || response.statusCode == 201) && data['success'] == true) {
        _showSuccessPengajuanDialog(data['message'] ?? 'Pengajuan berhasil dikirim! Menunggu verifikasi.');
      } else {
        String msg = data['message'] ?? 'Gagal memproses pengajuan';
        if (data['errors'] != null) {
          final errMap = data['errors'] as Map<String, dynamic>;
          msg += ': ${errMap.values.map((e) => e.toString()).join(", ")}';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Terjadi kesalahan jaringan: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSuccessPengajuanDialog(String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          elevation: 10,
          backgroundColor: Colors.white,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // SweetAlert style success badge
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFA7F3D0),
                      width: 2.5,
                    ),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.check_rounded,
                      size: 40,
                      color: Color(0xFF059669),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Pengajuan Terkirim! 🎉',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  message.isNotEmpty
                      ? message
                      : 'Permohonan pendaftaran wajib retribusi Anda berhasil dikirim dan sedang menunggu verifikasi dari admin.',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                    height: 1.4,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                      Navigator.pop(context, true);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      elevation: 2,
                      shadowColor: const Color(0xFF059669).withValues(alpha: 0.35),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'SELESAI',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStepHeader({required String step, required String title, required IconData icon}) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFA7F3D0)),
          ),
          child: Icon(icon, color: const Color(0xFF059669), size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                step.toUpperCase(),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF059669), letterSpacing: 0.5),
              ),
              Text(
                title,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCardWrapper({required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          _isEditMode ? 'Perbaiki Pengajuan Retribusi' : 'Pendaftaran Objek Retribusi',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: const Color(0xFFE2E8F0), height: 1),
        ),
      ),
      body: _isLoadingMaster
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF059669)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isEditMode && (widget.existingPengajuan?['catatan_admin']?.toString() ?? '').isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF1F2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFECDD3)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Color(0xFFBE123C), size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Catatan Perbaikan dari Admin:',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF9F1239),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  widget.existingPengajuan!['catatan_admin'].toString(),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF881337),
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  // Banner Info
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Icon(Icons.info_outline, color: Color(0xFF2563EB), size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Lengkapi formulir di bawah ini untuk pendaftaran wajib retribusi sampah resmi Kabupaten Kudus.',
                            style: TextStyle(fontSize: 12.5, color: Color(0xFF1E40AF), height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // STEP 1: IDENTITAS PEMOHON
                  _buildCardWrapper(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildStepHeader(step: 'Langkah 1', title: 'Data Identitas Pemohon', icon: Icons.person_outline),
                        const Divider(height: 24, color: Color(0xFFF1F5F9)),
                        TextField(
                          controller: _nikController,
                          keyboardType: TextInputType.number,
                          maxLength: 16,
                          decoration: const InputDecoration(
                            labelText: 'Nomor Induk Kependudukan (NIK)*',
                            hintText: '16 digit sesuai KTP',
                            prefixIcon: Icon(Icons.badge_outlined),
                            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _namaLengkapController,
                          decoration: const InputDecoration(
                            labelText: 'Nama Lengkap Pemohon*',
                            prefixIcon: Icon(Icons.person),
                            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _noHpController,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Nomor WhatsApp / HP Aktif*',
                            hintText: 'Contoh: 08123456789',
                            prefixIcon: Icon(Icons.phone_android),
                            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // STEP 2: KATEGORI OBJEK RETRIBUSI
                  _buildCardWrapper(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildStepHeader(step: 'Langkah 2', title: 'Kategori Objek Retribusi', icon: Icons.category_outlined),
                        const Divider(height: 24, color: Color(0xFFF1F5F9)),
                        DropdownButtonFormField<int>(
                          initialValue: _selectedJenisRetribusiId,
                          decoration: const InputDecoration(
                            labelText: 'Pilih Jenis Objek Retribusi*',
                            prefixIcon: Icon(Icons.home_work_outlined),
                            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                          ),
                          items: _jenisRetribusis.map<DropdownMenuItem<int>>((item) {
                            return DropdownMenuItem<int>(
                              value: item['id'],
                              child: Text(item['nama'] ?? '-', overflow: TextOverflow.ellipsis),
                            );
                          }).toList(),
                          onChanged: (val) => setState(() => _selectedJenisRetribusiId = val),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _namaUsahaController,
                          decoration: const InputDecoration(
                            labelText: 'Nama Toko / Usaha (Opsional)',
                            hintText: 'Isi jika objek berupa tempat usaha/kios',
                            prefixIcon: Icon(Icons.storefront_outlined),
                            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _npwpController,
                          decoration: const InputDecoration(
                            labelText: 'Nomor Pokok Wajib Pajak / NPWP (Opsional)',
                            hintText: 'Contoh: 01.234.567.8-901.000',
                            prefixIcon: Icon(Icons.receipt_outlined),
                            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _nibController,
                          decoration: const InputDecoration(
                            labelText: 'Nomor Induk Berusaha / NIB (Opsional)',
                            hintText: 'Contoh: 1234567890123',
                            prefixIcon: Icon(Icons.business_center_outlined),
                            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // STEP 3: ALAMAT & TITIK KOORDINAT LOKASI
                  _buildCardWrapper(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildStepHeader(step: 'Langkah 3', title: 'Alamat & Titik Koordinat', icon: Icons.location_on_outlined),
                        const Divider(height: 24, color: Color(0xFFF1F5F9)),
                        DropdownButtonFormField<int>(
                          initialValue: _selectedKecamatanId,
                          decoration: const InputDecoration(
                            labelText: 'Kecamatan*',
                            prefixIcon: Icon(Icons.map_outlined),
                            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                          ),
                          items: _kecamatans.map<DropdownMenuItem<int>>((item) {
                            return DropdownMenuItem<int>(
                              value: item['id'],
                              child: Text(item['kecamatan'] ?? '-', overflow: TextOverflow.ellipsis),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedKecamatanId = val);
                              _fetchDesa(val);
                            }
                          },
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<int>(
                          initialValue: _selectedDesaId,
                          decoration: const InputDecoration(
                            labelText: 'Desa / Kelurahan*',
                            prefixIcon: Icon(Icons.holiday_village_outlined),
                            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                          ),
                          items: _desas.map<DropdownMenuItem<int>>((item) {
                            return DropdownMenuItem<int>(
                              value: item['id'],
                              child: Text(item['desa'] ?? '-', overflow: TextOverflow.ellipsis),
                            );
                          }).toList(),
                          onChanged: _desas.isEmpty ? null : (val) => setState(() => _selectedDesaId = val),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _alamatController,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Alamat Lengkap / Nama Jalan*',
                            hintText: 'Contoh: Jl. Diponegoro No. 45',
                            prefixIcon: Icon(Icons.home_outlined),
                            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _rtController,
                                keyboardType: TextInputType.number,
                                maxLength: 3,
                                decoration: const InputDecoration(
                                  labelText: 'RT*',
                                  hintText: '001',
                                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                                  counterText: '',
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: _rwController,
                                keyboardType: TextInputType.number,
                                maxLength: 3,
                                decoration: const InputDecoration(
                                  labelText: 'RW*',
                                  hintText: '005',
                                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                                  counterText: '',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // PIN MAPS FEATURE
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.location_on, color: Color(0xFFDC2626), size: 20),
                                  ),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Titik Pin Peta (Lokasi Objek)*',
                                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFF1E293B)),
                                        ),
                                        Text(
                                          'Tandai titik rumah / toko langsung di peta Kudus',
                                          style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (_pinnedLocation != null) ...[
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                    height: 140,
                                    child: FlutterMap(
                                      options: MapOptions(
                                        initialCenter: _pinnedLocation!,
                                        initialZoom: 15.0,
                                        interactionOptions: const InteractionOptions(
                                          flags: InteractiveFlag.none,
                                        ),
                                      ),
                                      children: [
                                        TileLayer(
                                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                          userAgentPackageName: 'com.kudus.retribusikudusapp',
                                        ),
                                        MarkerLayer(
                                          markers: [
                                            Marker(
                                              point: _pinnedLocation!,
                                              width: 40,
                                              height: 40,
                                              alignment: Alignment.topCenter,
                                              child: const Icon(
                                                Icons.location_pin,
                                                color: Color(0xFFDC2626),
                                                size: 38,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFA7F3D0)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.check_circle, color: Color(0xFF059669), size: 16),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Pin Lokasi: ${_pinnedLocation!.latitude.toStringAsFixed(6)}, ${_pinnedLocation!.longitude.toStringAsFixed(6)}',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () {
                                          setState(() {
                                            _pinnedLocation = null;
                                            _koordinatController.clear();
                                          });
                                        },
                                        child: const Icon(Icons.close, size: 16, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                              ElevatedButton.icon(
                                onPressed: _openMapPicker,
                                icon: const Icon(Icons.map_outlined, size: 18),
                                label: Text(
                                  _pinnedLocation == null ? 'PILIH TITIK DI PETA (PIN MAPS)' : 'UBAH TITIK PIN LOKASI',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF059669),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  elevation: 1,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),

                  // STEP 4: FOTO DOKUMEN KTP
                  _buildCardWrapper(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildStepHeader(step: 'Langkah 4', title: 'Upload Dokumen KTP', icon: Icons.upload_file),
                        const Divider(height: 24, color: Color(0xFFF1F5F9)),
                        if (_ktpImageFile == null && _existingKtpUrl != null)
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFA7F3D0)),
                            ),
                            child: Column(
                              children: [
                                ClipRRect(
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                                  child: Image.network(
                                    _existingKtpUrl!,
                                    height: 160,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      height: 100,
                                      color: const Color(0xFFF8FAFC),
                                      alignment: Alignment.center,
                                      child: const Text('Berkas KTP sebelumnya tersimpan di server'),
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFF0FDF4),
                                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.check_circle, color: Color(0xFF059669), size: 18),
                                      const SizedBox(width: 8),
                                      const Expanded(
                                        child: Text(
                                          'KTP sebelumnya sudah ada (opsional diganti)',
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                                        ),
                                      ),
                                      TextButton.icon(
                                        onPressed: _showImageSourceDialog,
                                        icon: const Icon(Icons.edit, size: 16),
                                        label: const Text('Ganti', style: TextStyle(fontSize: 12)),
                                        style: TextButton.styleFrom(foregroundColor: const Color(0xFF059669)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (_ktpImageFile == null)
                          InkWell(
                            onTap: _showImageSourceDialog,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFCBD5E1), style: BorderStyle.solid),
                              ),
                              child: Column(
                                children: const [
                                  CircleAvatar(
                                    radius: 26,
                                    backgroundColor: Color(0xFFE2E8F0),
                                    child: Icon(Icons.add_a_photo_outlined, color: Color(0xFF475569), size: 26),
                                  ),
                                  SizedBox(height: 12),
                                  Text(
                                    'Pilih / Ambil Foto KTP',
                                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Format JPG/PNG, pastikan teks KTP terbaca jelas',
                                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFA7F3D0)),
                            ),
                            child: Column(
                              children: [
                                ClipRRect(
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                                  child: kIsWeb
                                      ? Image.network(_ktpImageFile!.path, height: 180, width: double.infinity, fit: BoxFit.cover)
                                      : Image.file(File(_ktpImageFile!.path), height: 180, width: double.infinity, fit: BoxFit.cover),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFF0FDF4),
                                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.check_circle, color: Color(0xFF059669), size: 18),
                                      const SizedBox(width: 8),
                                      const Expanded(
                                        child: Text(
                                          'Foto KTP siap diunggah',
                                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                                        ),
                                      ),
                                      TextButton.icon(
                                        onPressed: _showImageSourceDialog,
                                        icon: const Icon(Icons.edit, size: 16),
                                        label: const Text('Ganti', style: TextStyle(fontSize: 12)),
                                        style: TextButton.styleFrom(foregroundColor: const Color(0xFF059669)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 8),

                  // SUBMIT BUTTON
                  ElevatedButton(
                    onPressed: _isLoading ? null : _submitPengajuan,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 2,
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                          )
                        : Text(
                            _isEditMode ? 'KIRIM PERBAIKAN SEKARANG' : 'KIRIM PENGAJUAN SEKARANG',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                          ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
    );
  }
}
