import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_client.dart';
import 'catat_pengambilan_page.dart';

class ScanTpsPage extends StatefulWidget {
  final int? tpsId;
  final String? tpsName;

  const ScanTpsPage({
    super.key,
    this.tpsId,
    this.tpsName,
  });

  @override
  State<ScanTpsPage> createState() => _ScanTpsPageState();
}

class _ScanTpsPageState extends State<ScanTpsPage> {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    facing: CameraFacing.back,
    torchEnabled: false,
  );

  bool _isProcessing = false;
  bool _isTorchOn = false;
  List<Map<String, dynamic>> _dynamicWargaList = [];
  bool _isLoadingDynamicWarga = false;

  @override
  void initState() {
    super.initState();
    _fetchDynamicWargaList();
  }

  Future<void> _fetchDynamicWargaList() async {
    if (!mounted) return;
    setState(() => _isLoadingDynamicWarga = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      String urlStr = '${ApiClient.baseUrl}/petugas/rute-warga';
      if (widget.tpsId != null) {
        urlStr += '?tps_id=${widget.tpsId}';
      }
      final url = Uri.parse(urlStr);
      final response = await http.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        if (body['success'] == true && body['data'] is List) {
          if (mounted) {
            setState(() {
              _dynamicWargaList = List<Map<String, dynamic>>.from(body['data']);
              _isLoadingDynamicWarga = false;
            });
            return;
          }
        }
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _isLoadingDynamicWarga = false);
    }
  }

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _handleBarcode(BarcodeCapture capture) async {
    if (_isProcessing) return;

    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final code = barcodes.first.rawValue;
    if (code == null || code.trim().isEmpty) return;

    _processQrCode(code.trim());
  }

  Future<void> _processQrCode(String qrCode) async {
    setState(() => _isProcessing = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      // Gunakan endpoint scan-qr baru yang mendukung warga & TPS
      final url = Uri.parse('${ApiClient.baseUrl}/petugas/scan-qr');
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
        body: json.encode({'qr_code': qrCode}),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final resData = json.decode(response.body);
        final target = resData['target']?.toString() ?? 'tps';

        if (target == 'warga') {
          // QR milik stiker tempat sampah / tong sampah warga
          final wargaData = resData['data']?['warga'] as Map<String, dynamic>?;
          final tpsData = resData['data']?['tps'] as Map<String, dynamic>?;
          final peringatan = resData['data']?['peringatan_siklus'] as String?;

          if (wargaData != null) {
            if (peringatan != null) {
              final proceed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  title: const Row(
                    children: [
                      Icon(Icons.info_outline, color: Color(0xFFD97706)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Sampah Sudah Diambil',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  content: Text(
                    peringatan,
                    style: const TextStyle(fontSize: 13, height: 1.4),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Batal'),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Tetap Catat'),
                    ),
                  ],
                ),
              );

              if (proceed != true) {
                if (mounted) setState(() => _isProcessing = false);
                return;
              }
            }

            if (!mounted) return;

            final result = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => CatatPengambilanPage(
                  tps: tpsData ?? {},
                  warga: wargaData,
                  scannedQr: qrCode,
                ),
              ),
            );

            if (!mounted) return;
            if (result == true) {
              Navigator.pop(context, true);
            } else {
              setState(() => _isProcessing = false);
            }
            return;
          }
        } else {
          // Fallback: QR milik TPS penampungan
          final tpsData = resData['data']?['tps'] as Map<String, dynamic>?;

          if (tpsData != null) {
            final result = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => CatatPengambilanPage(
                  tps: tpsData,
                  scannedQr: qrCode,
                ),
              ),
            );

            if (!mounted) return;
            if (result == true) {
              Navigator.pop(context, true);
            } else {
              setState(() => _isProcessing = false);
            }
            return;
          }
        }
      }

      final errorRes = json.decode(response.body);
      final errorMsg = errorRes['message'] ??
          'QR Code tidak dikenali sebagai stiker tempat sampah warga / TPS Kudus.';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMsg),
          backgroundColor: const Color(0xFFDC2626),
          duration: const Duration(seconds: 3),
        ),
      );

      await Future.delayed(const Duration(seconds: 2));
      if (mounted) setState(() => _isProcessing = false);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Terjadi kesalahan verifikasi: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _showManualWargaSelector() {
    if (_dynamicWargaList.isEmpty && !_isLoadingDynamicWarga) {
      _fetchDynamicWargaList();
    }

    String query = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (modalContext, setModalState) {
          final items = _dynamicWargaList.where((w) {
            if (query.trim().isEmpty) return true;
            final q = query.trim().toLowerCase();
            final nama = (w['nama_lengkap'] ?? '').toString().toLowerCase();
            final kode = (w['kode'] ?? '').toString().toLowerCase();
            final alamat = (w['alamat'] ?? '').toString().toLowerCase();
            return nama.contains(q) || kode.contains(q) || alamat.contains(q);
          }).toList();

          return DraggableScrollableSheet(
            initialChildSize: 0.7,
            minChildSize: 0.45,
            maxChildSize: 0.92,
            expand: false,
            builder: (_, scrollController) => Column(
              children: [
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                  child: Row(
                    children: [
                      const Icon(Icons.list_alt_rounded, color: Color(0xFF059669)),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Pilih Warga Secara Manual',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: _isLoadingDynamicWarga
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF059669)),
                              )
                            : const Icon(Icons.refresh, size: 20, color: Color(0xFF059669)),
                        tooltip: 'Muat ulang data warga',
                        onPressed: _isLoadingDynamicWarga
                            ? null
                            : () async {
                                setModalState(() {});
                                await _fetchDynamicWargaList();
                                setModalState(() {});
                              },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: TextField(
                    onChanged: (v) => setModalState(() => query = v),
                    decoration: InputDecoration(
                      hintText: 'Cari nama, kode WR, atau alamat...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Menampilkan ${items.length} dari ${_dynamicWargaList.length} warga terdaftar di rute ini.',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ),
                ),
                const Divider(),
                if (_isLoadingDynamicWarga && _dynamicWargaList.isEmpty)
                  const Expanded(
                    child: Center(
                      child: CircularProgressIndicator(color: Color(0xFF059669)),
                    ),
                  )
                else if (items.isEmpty)
                  const Expanded(
                    child: Center(
                      child: Text(
                        'Data warga tidak ditemukan.',
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final rawItem = items[index];
                        final qr = (rawItem['qr_code'] ?? rawItem['qr'])?.toString() ?? '';
                        final nama = (rawItem['nama_lengkap'] ?? rawItem['nama'])?.toString() ?? 'Warga';
                        final kode = rawItem['kode']?.toString() ?? '';
                        final label = rawItem['label']?.toString();
                        final alamatList = [
                          rawItem['alamat'],
                          rawItem['desa'] != null ? 'Desa ${rawItem['desa']}' : null,
                          rawItem['kecamatan']
                        ].where((s) => s != null && s.toString().trim().isNotEmpty).toList();
                        final alamat = alamatList.join(', ');

                        return ListTile(
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.home_outlined,
                              color: Color(0xFF059669),
                            ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  nama,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              if (label != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: const Color(0xFFCBD5E1)),
                                  ),
                                  child: Text(
                                    label,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Text(
                            [
                              if (kode.isNotEmpty) kode,
                              if (alamat.isNotEmpty) alamat,
                              qr,
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(
                            Icons.arrow_forward_ios,
                            size: 14,
                            color: Color(0xFF94A3B8),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            _processQrCode(qr);
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'Scan QR Stiker Tempat Sampah Warga',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(
              _isTorchOn ? Icons.flash_on : Icons.flash_off,
              color: Colors.white,
            ),
            tooltip: 'Senter',
            onPressed: () {
              setState(() => _isTorchOn = !_isTorchOn);
              _scannerController.toggleTorch();
            },
          ),
          IconButton(
            icon: const Icon(Icons.flip_camera_ios, color: Colors.white),
            tooltip: 'Ganti Kamera',
            onPressed: () => _scannerController.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        children: [
          // Kamera Pemindai QR
          MobileScanner(
            controller: _scannerController,
            onDetect: _handleBarcode,
          ),

          // Custom Overlay Target Kotak Pemindai
          Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                border: Border.all(
                  color: const Color(0xFF10B981),
                  width: 3,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: const BoxDecoration(
                        border: Border(
                          top: BorderSide(color: Colors.white, width: 3),
                          left: BorderSide(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: const BoxDecoration(
                        border: Border(
                          top: BorderSide(color: Colors.white, width: 3),
                          right: BorderSide(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    left: 8,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Colors.white, width: 3),
                          left: BorderSide(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Colors.white, width: 3),
                          right: BorderSide(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Teks Instruksi di atas kotak
          Positioned(
            top: 40,
            left: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Arahkan kamera ke stiker QR Code di tong sampah atau dinding rumah pelanggan',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),

          // Loading Indicator saat memverifikasi
          if (_isProcessing)
            Container(
              color: Colors.black.withValues(alpha: 0.7),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Color(0xFF10B981)),
                    SizedBox(height: 16),
                    Text(
                      'Memverifikasi QR Tempat Sampah...',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Bagian Bawah: Alternatif Pilih Warga Manual jika stiker QR rusak/tidak terbaca
          Positioned(
            bottom: 30,
            left: 20,
            right: 20,
            child: Column(
              children: [
                ElevatedButton.icon(
                  onPressed: _showManualWargaSelector,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 3,
                  ),
                  icon: const Icon(Icons.list_alt_rounded),
                  label: const Text(
                    'PILIH WARGA MANUAL (TANPA SCAN)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Gunakan opsi manual apabila stiker QR warga rusak atau sulit dipindai',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
