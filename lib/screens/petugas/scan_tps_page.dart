import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/api_client.dart';
import '../../utils/rute_helper.dart';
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
  String? _manualLoadError;

  @override
  void initState() {
    super.initState();
    _fetchDynamicWargaList();
  }

  Future<void> _fetchDynamicWargaList() async {
    if (!mounted) return;
    setState(() {
      _isLoadingDynamicWarga = true;
      _manualLoadError = null;
    });
    try {
      String path = '/petugas/rute-warga';
      if (widget.tpsId != null) {
        path += '?tps_id=${widget.tpsId}';
      }
      final response = await ApiClient.get(
        path,
        timeout: const Duration(seconds: 10),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final body = json.decode(response.body) as Map<String, dynamic>;
        if (body['success'] == true && body['data'] is List) {
          final parsed = (body['data'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          setState(() {
            _dynamicWargaList = RuteHelper.sortWargaByPriority(parsed);
            _isLoadingDynamicWarga = false;
          });
          return;
        }
      }
      setState(() {
        _manualLoadError = 'Gagal memuat daftar warga rute (HTTP ${response.statusCode}).';
        _isLoadingDynamicWarga = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _manualLoadError = ApiClient.isNetworkException(e)
            ? 'Koneksi internet tidak tersedia.'
            : 'Gagal memuat daftar warga.';
        _isLoadingDynamicWarga = false;
      });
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
      final payload = <String, dynamic>{
        'qr_code': qrCode,
        if (widget.tpsId != null) 'tps_id': widget.tpsId,
      };
      final response = await ApiClient.post(
        '/petugas/scan-qr',
        body: json.encode(payload),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final resData = json.decode(response.body) as Map<String, dynamic>;
        final target = resData['target']?.toString() ?? 'tps';
        final data = resData['data'] as Map<String, dynamic>? ?? {};

        if (target == 'warga') {
          final wargaData = data['warga'] as Map<String, dynamic>?;
          final tpsData = data['tps'] as Map<String, dynamic>?;
          final sudahHariIni = data['sudah_diambil_hari_ini'] == true;
          final peringatan = data['peringatan_siklus']?.toString();
          final sesuaiTps = data['sesuai_tps_rute'] != false;

          if (wargaData != null) {
            if (sudahHariIni) {
              await _showAlreadyPickedDialog(
                peringatan ?? 'Pengambilan sampah rumah ini pada hari ini sudah tercatat.',
              );
              if (mounted) setState(() => _isProcessing = false);
              return;
            }

            if (!sesuaiTps && widget.tpsName != null) {
              final proceed = await _showDifferentTpsWarning(
                wargaData['nama_lengkap']?.toString() ?? 'Warga',
                tpsData?['nama_tps']?.toString() ?? 'TPS lain',
                widget.tpsName!,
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
                  tps: tpsData ??
                      (widget.tpsId != null
                          ? {'id': widget.tpsId, 'nama_tps': widget.tpsName}
                          : {}),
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
          final tpsData = data['tps'] as Map<String, dynamic>?;
          final sudahHariIni = data['sudah_diambil_hari_ini'] == true;

          if (tpsData != null) {
            if (sudahHariIni) {
              await _showAlreadyPickedDialog(
                'Pengambilan langsung untuk ${tpsData['nama_tps'] ?? 'TPS ini'} pada hari ini sudah tercatat.',
              );
              if (mounted) setState(() => _isProcessing = false);
              return;
            }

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

      String errorMsg =
          'QR Code tidak dikenali sebagai stiker tempat sampah warga / TPS Kudus.';
      try {
        final errorRes = json.decode(response.body) as Map<String, dynamic>;
        if (errorRes['message'] != null) {
          errorMsg = errorRes['message'].toString();
        }
      } catch (_) {}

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
          content: Text(
            ApiClient.isNetworkException(e)
                ? 'Koneksi terputus saat memverifikasi QR.'
                : 'Terjadi kesalahan verifikasi QR.',
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _showAlreadyPickedDialog(String message) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.check_circle_outline, color: Color(0xFF059669)),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Sudah Tercatat Hari Ini',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(message, style: const TextStyle(fontSize: 13, height: 1.4)),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
            ),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  Future<bool?> _showDifferentTpsWarning(
    String wargaName,
    String wargaTpsName,
    String routeTpsName,
  ) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.info_outline, color: Color(0xFFD97706)),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Zona TPS Berbeda',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(
          '$wargaName terdaftar di $wargaTpsName, bukan di zona $routeTpsName. '
          'Warga ini tetap berada di wilayah tugas Anda. Lanjutkan pencatatan?',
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
            child: const Text('Lanjutkan'),
          ),
        ],
      ),
    );
  }

  Future<void> _openManualWargaCatat(Map<String, dynamic> warga) async {
    final targetTps = <String, dynamic>{
      'id': widget.tpsId ?? warga['tps_id'],
      'nama_tps': widget.tpsName ?? warga['nama_tps'] ?? warga['tps_nama'] ?? '-',
    };
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CatatPengambilanPage(
          tps: targetTps,
          warga: warga,
          // scannedQr null -> metode_verifikasi = 'manual', tetap lewat validasi wilayah & anti-duplikat backend!
        ),
      ),
    );
    if (!mounted) return;
    if (result == true) {
      Navigator.pop(context, true);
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
          final items = RuteHelper.filterManualWarga(_dynamicWargaList, query);
          return DraggableScrollableSheet(
            initialChildSize: 0.72,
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
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.list_alt_rounded, color: Color(0xFF059669)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Pilih Warga Secara Manual',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            if (widget.tpsName != null)
                              Text(
                                'Zona: ${widget.tpsName}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF047857),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: _isLoadingDynamicWarga
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF059669),
                                ),
                              )
                            : const Icon(
                                Icons.refresh,
                                size: 20,
                                color: Color(0xFF059669),
                              ),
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
                      hintText: 'Cari nama, kode WR, alamat, atau desa...',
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
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _manualLoadError ??
                          'Menampilkan ${items.length} dari ${_dynamicWargaList.length} warga dalam wilayah tugas Anda (tervalidasi server).',
                      style: TextStyle(
                        fontSize: 12,
                        color: _manualLoadError != null
                            ? const Color(0xFFDC2626)
                            : const Color(0xFF64748B),
                      ),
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
                        final nama = (rawItem['nama_lengkap'] ?? 'Warga').toString();
                        final kode = (rawItem['kode'] ?? '').toString();
                        final status = RuteHelper.extractWargaStatus(rawItem);
                        final isDoneToday = rawItem['sudah_diambil_hari_ini'] == true;
                        final alamatParts = [
                          rawItem['alamat'],
                          rawItem['desa'] != null ? 'Desa ${rawItem['desa']}' : null,
                          rawItem['kecamatan'],
                        ].where((s) => s != null && s.toString().trim().isNotEmpty).toList();

                        final statusColor = switch (status) {
                          'terlambat' => const Color(0xFFDC2626),
                          'menunggu' => const Color(0xFFD97706),
                          'sudah_diambil' => const Color(0xFF059669),
                          _ => const Color(0xFF64748B),
                        };

                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: statusColor.withValues(alpha: 0.14),
                            child: Text(
                              '${index + 1}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                                fontSize: 13,
                              ),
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
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  RuteHelper.statusLabel(status),
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: statusColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            [
                              if (kode.isNotEmpty) kode,
                              if (alamatParts.isNotEmpty) alamatParts.join(', '),
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Icon(
                            isDoneToday
                                ? Icons.check_circle_rounded
                                : Icons.arrow_forward_ios,
                            size: isDoneToday ? 18 : 14,
                            color: isDoneToday
                                ? const Color(0xFF059669)
                                : const Color(0xFF94A3B8),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            if (isDoneToday) {
                              _showAlreadyPickedDialog(
                                '$nama sudah tercatat pengambilannya pada hari ini.',
                              );
                            } else {
                              _openManualWargaCatat(rawItem);
                            }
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Scan QR Pengambilan Sampah',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            if (widget.tpsName != null)
              Text(
                'Zona: ${widget.tpsName}',
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
          ],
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
          MobileScanner(
            controller: _scannerController,
            onDetect: _handleBarcode,
          ),
          Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFF10B981), width: 3),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          Positioned(
            top: 32,
            left: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                widget.tpsName != null
                    ? 'Arahkan kamera ke stiker QR warga atau QR ${widget.tpsName}'
                    : 'Arahkan kamera ke stiker QR Code rumah warga atau TPS resmi Kudus',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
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
                      'Memverifikasi QR Code...',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            bottom: 28,
            left: 20,
            right: 20,
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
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
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Alternatif aman saat stiker QR rusak — tetap melalui validasi wilayah & anti-duplikasi server',
                  style: TextStyle(color: Colors.white70, fontSize: 11),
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
