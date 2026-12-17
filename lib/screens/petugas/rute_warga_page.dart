import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_client.dart';
import '../../utils/rute_helper.dart';
import '../../widgets/warga_qr_dialog.dart';
import 'catat_pengambilan_page.dart';
import 'riwayat_pengambilan_petugas_page.dart';
import 'scan_tps_page.dart';

enum _RouteViewMode { split, mapOnly, listOnly }

class RuteWargaPage extends StatefulWidget {
  final Map<String, dynamic>? tps;

  const RuteWargaPage({
    super.key,
    this.tps,
  });

  @override
  State<RuteWargaPage> createState() => _RuteWargaPageState();
}

class _RuteWargaPageState extends State<RuteWargaPage> {
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  final LatLng _centerKudus = const LatLng(-6.8085, 110.8420);

  bool _isLoading = true;
  bool _hasAssignment = true;
  String? _errorMessage;
  _RouteViewMode _viewMode = _RouteViewMode.split;

  List<Map<String, dynamic>> _wargaList = [];
  List<Map<String, dynamic>> _filteredList = [];
  Map<String, dynamic>? _selectedWarga;

  String _searchQuery = '';
  String _selectedFilter = 'Semua'; // 'Semua', 'Perlu Diambil', 'Terlambat', 'Sudah Diambil'

  @override
  void initState() {
    super.initState();
    fetchWargaList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int? _tpsIdInt() {
    final raw = widget.tps?['id'];
    if (raw == null) return null;
    return int.tryParse(raw.toString());
  }

  LatLng? _tpsLatLng() => RuteHelper.extractLatLng(widget.tps);

  Future<void> fetchWargaList() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      String path = '/petugas/rute-warga';
      final tpsId = _tpsIdInt();
      if (tpsId != null) {
        path += '?tps_id=$tpsId';
      }

      final response = await ApiClient.get(path);
      if (!mounted) return;

      if (response.statusCode == 200) {
        final body = json.decode(response.body) as Map<String, dynamic>;
        final rawList = (body['data'] as List?) ?? [];
        final parsed = rawList
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

        setState(() {
          _hasAssignment = body['has_assignment'] != false;
          _wargaList = RuteHelper.sortWargaByPriority(parsed);
          _selectedWarga = null;
          _isLoading = false;
          _applyFilters(triggerSetState: false);
        });

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _viewMode != _RouteViewMode.listOnly) {
            _fitMapToMarkers();
          }
        });
      } else {
        String msg = 'Gagal memuat daftar warga rute (HTTP ${response.statusCode}).';
        try {
          final err = json.decode(response.body) as Map<String, dynamic>;
          if (err['message'] != null) msg = err['message'].toString();
        } catch (_) {}
        setState(() {
          _errorMessage = msg;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = ApiClient.isNetworkException(e)
            ? 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.'
            : 'Terjadi kesalahan saat memuat rute warga.';
        _isLoading = false;
      });
    }
  }

  void _applyFilters({bool triggerSetState = true}) {
    List<Map<String, dynamic>> list = List.from(_wargaList);

    if (_selectedFilter == 'Perlu Diambil') {
      list = list.where(RuteHelper.needsPickup).toList();
    } else if (_selectedFilter == 'Sudah Diambil') {
      list = list
          .where((w) => RuteHelper.extractWargaStatus(w) == 'sudah_diambil')
          .toList();
    } else if (_selectedFilter == 'Terlambat') {
      list = list
          .where((w) => RuteHelper.extractWargaStatus(w) == 'terlambat')
          .toList();
    }

    list = RuteHelper.filterManualWarga(list, _searchQuery);
    list = RuteHelper.sortWargaByPriority(list);

    if (triggerSetState) {
      setState(() => _filteredList = list);
    } else {
      _filteredList = list;
    }
  }

  void _fitMapToMarkers() {
    if (_viewMode == _RouteViewMode.listOnly) return;
    final points = <LatLng>[];
    final tpsPos = _tpsLatLng();
    if (tpsPos != null) points.add(tpsPos);

    for (final w in _filteredList) {
      final pt = RuteHelper.extractLatLng(w);
      if (pt != null) points.add(pt);
    }

    if (points.isEmpty) {
      try {
        _mapController.move(_centerKudus, 13.0);
      } catch (_) {}
      return;
    }

    if (points.length == 1) {
      try {
        _mapController.move(points.first, 16.0);
      } catch (_) {}
      return;
    }

    double minLat = points.first.latitude;
    double maxLat = points.first.latitude;
    double minLng = points.first.longitude;
    double maxLng = points.first.longitude;

    for (final p in points) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }

    final center = LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2);
    final maxDiff = math.max((maxLat - minLat).abs(), (maxLng - minLng).abs());

    double zoom = 15.5;
    if (maxDiff > 0.12) {
      zoom = 11.5;
    } else if (maxDiff > 0.06) {
      zoom = 12.5;
    } else if (maxDiff > 0.03) {
      zoom = 13.5;
    } else if (maxDiff > 0.012) {
      zoom = 14.5;
    } else if (maxDiff > 0.004) {
      zoom = 15.5;
    } else {
      zoom = 16.5;
    }

    try {
      _mapController.move(center, zoom);
    } catch (_) {}
  }

  Future<void> _openGoogleMapsSingle(LatLng point) async {
    await _launchExternal(
      RuteHelper.buildSingleStopUri(point),
      'Tidak dapat membuka Google Maps',
    );
  }

  Future<void> _openMultiStopRoute() async {
    // Prioritaskan warga yang belum diambil sesuai urutan prioritas kunjungan.
    // Jika semua sudah diambil, gunakan seluruh warga berkoordinat agar tetap dapat dinavigasi.
    final pendingPoints = <LatLng>[];
    final allPoints = <LatLng>[];

    for (final w in _filteredList) {
      final pt = RuteHelper.extractLatLng(w);
      if (pt == null) continue;
      allPoints.add(pt);
      if (RuteHelper.needsPickup(w)) {
        pendingPoints.add(pt);
      }
    }

    final targetPoints = pendingPoints.isNotEmpty ? pendingPoints : allPoints;
    if (targetPoints.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada titik koordinat rumah warga pada rute ini.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (targetPoints.length == 1) {
      await _openGoogleMapsSingle(targetPoints.first);
      return;
    }

    final chunks = RuteHelper.buildMultiStopChunks(
      targetPoints,
      origin: _tpsLatLng(),
    );

    if (chunks.length == 1) {
      await _launchExternal(
        chunks.first.googleMapsUri,
        'Tidak dapat membuka rute Google Maps',
      );
      return;
    }

    // Jika lebih dari 9 titik, tampilkan selector batch rute agar tidak ada warga yang hilang!
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Navigasi Multi-Titik Google Maps',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'Terdapat ${targetPoints.length} titik sesuai urutan prioritas kunjungan. '
              'Google Maps membatasi maksimal ${RuteHelper.maxGoogleMapsStopsPerUrl} tujuan per sesi, '
              'sehingga rute dibagi menjadi ${chunks.length} bagian tanpa menghilangkan warga:',
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569), height: 1.4),
            ),
            const SizedBox(height: 14),
            ...chunks.map(
              (chunk) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFFECFDF5),
                    child: Text(
                      '${chunk.batchNumber}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF059669),
                      ),
                    ),
                  ),
                  title: Text(
                    'Bagian ${chunk.batchNumber}: Urutan #${chunk.startIndex} – #${chunk.endIndex}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    '${chunk.stops.length} titik tujuan berurutan',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  trailing: const Icon(Icons.directions_rounded, color: Color(0xFF059669)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _launchExternal(
                      chunk.googleMapsUri,
                      'Tidak dapat membuka Google Maps',
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _launchExternal(Uri uri, String errorMessage) async {
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMessage)),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error membuka navigasi: $e')),
      );
    }
  }

  Future<void> _openCatatPengambilan(Map<String, dynamic> warga) async {
    final targetTps = widget.tps ??
        {
          'id': warga['tps_id'],
          'nama_tps': warga['nama_tps'] ?? warga['tps_nama'] ?? '-',
        };
    final res = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CatatPengambilanPage(
          tps: targetTps,
          warga: warga,
        ),
      ),
    );
    if (res == true && mounted) {
      fetchWargaList();
    }
  }

  Future<void> _openQrScanner() async {
    final res = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ScanTpsPage(
          tpsId: _tpsIdInt(),
          tpsName: widget.tps?['nama_tps']?.toString(),
        ),
      ),
    );
    if (res == true && mounted) {
      fetchWargaList();
    }
  }

  void _showQrCodeDialog(Map<String, dynamic> warga) {
    final qrCode = warga['qr_code']?.toString() ?? '';
    if (qrCode.isEmpty) return;
    WargaQrDialog.show(
      context,
      nama: warga['nama_lengkap']?.toString() ?? 'Warga',
      kodeWr: warga['kode']?.toString() ?? '-',
      qrData: qrCode,
      alamat: '${warga['alamat'] ?? ''}, Desa ${warga['desa'] ?? '-'}',
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'terlambat':
        return const Color(0xFFDC2626);
      case 'menunggu':
        return const Color(0xFFD97706);
      case 'sudah_diambil':
        return const Color(0xFF059669);
      case 'belum_pernah':
      default:
        return const Color(0xFF64748B);
    }
  }

  Color _statusBgColor(String status) {
    switch (status) {
      case 'terlambat':
        return const Color(0xFFFEE2E2);
      case 'menunggu':
        return const Color(0xFFFEF3C7);
      case 'sudah_diambil':
        return const Color(0xFFECFDF5);
      case 'belum_pernah':
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tpsName = widget.tps?['nama_tps']?.toString();
    final tpsSub = widget.tps != null
        ? 'Desa ${widget.tps!['nama_desa'] ?? widget.tps!['desa'] ?? '-'}, Kec. ${widget.tps!['nama_kecamatan'] ?? widget.tps!['kecamatan'] ?? '-'}'
        : 'Seluruh rumah warga wilayah tugas';

    final totalCount = _wargaList.length;
    final perluCount = _wargaList.where(RuteHelper.needsPickup).length;
    final selesaiCount = totalCount - perluCount;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tpsName ?? 'Rute Rumah Warga',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
            ),
            Text(
              tpsSub,
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        actions: [
          IconButton(
            icon: const Icon(Icons.directions_rounded, color: Color(0xFF059669)),
            tooltip: 'Navigasi Rute di Google Maps',
            onPressed: _openMultiStopRoute,
          ),
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Riwayat Pengambilan',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const RiwayatPengambilanPetugasPage(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Muat ulang',
            onPressed: fetchWargaList,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF059669)),
            )
          : _errorMessage != null
              ? _buildErrorState()
              : !_hasAssignment
                  ? _buildNoAssignmentState()
                  : Column(
                      children: [
                        _buildSummaryAndModeBar(totalCount, perluCount, selesaiCount),
                        if (_viewMode != _RouteViewMode.mapOnly) _buildFilterBar(),
                        if (_viewMode == _RouteViewMode.split) ...[
                          SizedBox(
                            height: MediaQuery.of(context).size.height * 0.36,
                            child: _buildRouteMapSection(),
                          ),
                          Expanded(child: _buildWargaListView()),
                        ] else if (_viewMode == _RouteViewMode.mapOnly) ...[
                          Expanded(child: _buildRouteMapSection()),
                        ] else ...[
                          Expanded(child: _buildWargaListView()),
                        ],
                      ],
                    ),
      floatingActionButton: _hasAssignment
          ? FloatingActionButton.extended(
              onPressed: _openQrScanner,
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text(
                'SCAN QR',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            )
          : null,
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 50, color: Color(0xFF94A3B8)),
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF475569), fontSize: 14),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: fetchWargaList,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba Lagi'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoAssignmentState() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Anda belum memiliki penugasan wilayah pengambilan sampah.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
        ),
      ),
    );
  }

  Widget _buildSummaryAndModeBar(int total, int perlu, int selesai) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _statBox('Total', total.toString(), const Color(0xFF0F172A), const Color(0xFFF1F5F9)),
              const SizedBox(width: 8),
              _statBox('Perlu Diambil', perlu.toString(), const Color(0xFFD97706), const Color(0xFFFEF3C7)),
              const SizedBox(width: 8),
              _statBox('Selesai', selesai.toString(), const Color(0xFF059669), const Color(0xFFECFDF5)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _modeTab(_RouteViewMode.split, Icons.vertical_split_rounded, 'Split'),
              const SizedBox(width: 6),
              _modeTab(_RouteViewMode.mapOnly, Icons.map_rounded, 'Peta Rute'),
              const SizedBox(width: 6),
              _modeTab(_RouteViewMode.listOnly, Icons.view_list_rounded, 'Daftar'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statBox(String label, String value, Color fg, Color bg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: fg),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: fg),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeTab(_RouteViewMode mode, IconData icon, String label) {
    final active = _viewMode == mode;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          setState(() {
            _viewMode = mode;
            if (mode == _RouteViewMode.listOnly) _selectedWarga = null;
          });
          if (mode != _RouteViewMode.listOnly) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _fitMapToMarkers();
            });
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF059669) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? Colors.white : const Color(0xFF475569),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: active ? Colors.white : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      color: Colors.white,
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            onChanged: (v) {
              _searchQuery = v;
              _applyFilters();
              if (_viewMode != _RouteViewMode.listOnly) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _fitMapToMarkers();
                });
              }
            },
            decoration: InputDecoration(
              hintText: 'Cari nama warga, kode WR, alamat, desa...',
              hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
              prefixIcon: const Icon(Icons.search, size: 19),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        _searchQuery = '';
                        _applyFilters();
                      },
                    )
                  : null,
              isDense: true,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 32,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: ['Semua', 'Perlu Diambil', 'Terlambat', 'Sudah Diambil']
                  .map((key) {
                final isSel = _selectedFilter == key;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: Text(
                      key,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                        color: isSel
                            ? const Color(0xFF047857)
                            : const Color(0xFF475569),
                      ),
                    ),
                    selected: isSel,
                    selectedColor: const Color(0xFFECFDF5),
                    checkmarkColor: const Color(0xFF059669),
                    onSelected: (_) {
                      _selectedFilter = key;
                      _applyFilters();
                      if (_viewMode != _RouteViewMode.listOnly) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _fitMapToMarkers();
                        });
                      }
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRouteMapSection() {
    final markers = <Marker>[];
    final pendingPolylinePoints = <LatLng>[];
    final allPolylinePoints = <LatLng>[];

    final tpsPos = _tpsLatLng();
    if (tpsPos != null) {
      pendingPolylinePoints.add(tpsPos);
      allPolylinePoints.add(tpsPos);
      markers.add(
        Marker(
          point: tpsPos,
          width: 84,
          height: 52,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: const Text(
                  'TITIK TPS',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Icon(Icons.local_shipping_rounded, color: Color(0xFF0F172A), size: 22),
            ],
          ),
        ),
      );
    }

    for (int i = 0; i < _filteredList.length; i++) {
      final warga = _filteredList[i];
      final pt = RuteHelper.extractLatLng(warga);
      if (pt == null) continue;

      final orderNum = i + 1;
      final status = RuteHelper.extractWargaStatus(warga);
      final markerColor = _statusColor(status);
      final isSelected = _selectedWarga != null && _selectedWarga!['id'] == warga['id'];

      allPolylinePoints.add(pt);
      if (status != 'sudah_diambil') {
        pendingPolylinePoints.add(pt);
      }

      markers.add(
        Marker(
          point: pt,
          width: isSelected ? 40 : 32,
          height: isSelected ? 40 : 32,
          child: GestureDetector(
            onTap: () {
              setState(() => _selectedWarga = warga);
              _mapController.move(pt, 16.0);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              decoration: BoxDecoration(
                color: markerColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? const Color(0xFF0F172A) : Colors.white,
                  width: isSelected ? 3 : 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  '$orderNum',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Jika masih ada warga belum diambil, hubungkan TPS -> warga belum diambil sesuai prioritas.
    // Jika semua sudah diambil, hubungkan seluruh titik agar garis urutan tetap terlihat.
    final activePolyline = pendingPolylinePoints.length >= 2
        ? pendingPolylinePoints
        : (allPolylinePoints.length >= 2 ? allPolylinePoints : <LatLng>[]);

    final initialCenter = tpsPos ??
        (allPolylinePoints.isNotEmpty ? allPolylinePoints.first : _centerKudus);

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: initialCenter,
            initialZoom: 14.5,
            onMapReady: _fitMapToMarkers,
            onTap: (_, _) {
              if (_selectedWarga != null) {
                setState(() => _selectedWarga = null);
              }
            },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.retribusikudusapp',
            ),
            if (activePolyline.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: activePolyline,
                    strokeWidth: 3.5,
                    color: const Color(0xFF059669).withValues(alpha: 0.78),
                  ),
                ],
              ),
            MarkerLayer(markers: markers),
          ],
        ),
        // Legend jujur: garis adalah urutan prioritas kunjungan, bukan jalur jalan optimal
        Positioned(
          top: 8,
          left: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 6,
                ),
              ],
            ),
            child: const Text(
              'Garis = urutan prioritas kunjungan (bukan jalur jalan)',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Color(0xFF334155),
              ),
            ),
          ),
        ),
        // Tombol Fit Camera & Multi-Stop Google Maps
        Positioned(
          top: 8,
          right: 10,
          child: Column(
            children: [
              FloatingActionButton.small(
                heroTag: 'fit_camera_rute',
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF0F172A),
                tooltip: 'Paskan semua marker',
                onPressed: _fitMapToMarkers,
                child: const Icon(Icons.my_location_rounded, size: 19),
              ),
              const SizedBox(height: 6),
              FloatingActionButton.small(
                heroTag: 'multi_stop_maps',
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                tooltip: 'Navigasi Multi-Titik di Google Maps',
                onPressed: _openMultiStopRoute,
                child: const Icon(Icons.directions_rounded, size: 19),
              ),
            ],
          ),
        ),
        if (_selectedWarga != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: _viewMode == _RouteViewMode.mapOnly ? 82 : 10,
            child: _buildSelectedWargaMapCard(_selectedWarga!),
          ),
      ],
    );
  }

  Widget _buildSelectedWargaMapCard(Map<String, dynamic> warga) {
    final status = RuteHelper.extractWargaStatus(warga);
    final pt = RuteHelper.extractLatLng(warga);
    final isDoneToday = warga['sudah_diambil_hari_ini'] == true;
    final statusColor = _statusColor(status);

    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(14),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        warga['nama_lengkap']?.toString() ?? '-',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        '${warga['kode'] ?? '-'} • ${warga['alamat'] ?? '-'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: _statusBgColor(status),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    RuteHelper.statusLabel(status),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _selectedWarga = null),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (pt != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openGoogleMapsSingle(pt),
                      icon: const Icon(Icons.directions_rounded, size: 16),
                      label: const Text('Maps', style: TextStyle(fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0F172A),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                if (pt != null) const SizedBox(width: 6),
                if ((warga['qr_code']?.toString() ?? '').isNotEmpty) ...[
                  OutlinedButton.icon(
                    onPressed: () => _showQrCodeDialog(warga),
                    icon: const Icon(Icons.qr_code, size: 16),
                    label: const Text('QR', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF059669),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: isDoneToday ? null : () => _openCatatPengambilan(warga),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    icon: Icon(
                      isDoneToday ? Icons.check_circle : Icons.check_rounded,
                      size: 16,
                    ),
                    label: Text(
                      isDoneToday ? 'Selesai' : 'Catat',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWargaListView() {
    if (_filteredList.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Tidak ada data warga yang sesuai filter.',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: fetchWargaList,
      color: const Color(0xFF059669),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 90),
        itemCount: _filteredList.length,
        itemBuilder: (context, index) {
          final warga = _filteredList[index];
          final orderNum = index + 1;
          final status = RuteHelper.extractWargaStatus(warga);
          final color = _statusColor(status);
          final bgColor = _statusBgColor(status);
          final pt = RuteHelper.extractLatLng(warga);
          final isSelected = _selectedWarga != null && _selectedWarga!['id'] == warga['id'];
          final isDoneToday = warga['sudah_diambil_hari_ini'] == true;
          final terakhirTeks = warga['terakhir_diambil_teks']?.toString() ??
              (warga['status_pengambilan'] is Map
                  ? (warga['status_pengambilan']['terakhir_diambil_teks']?.toString() ?? 'Belum pernah')
                  : 'Belum pernah');

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelected ? const Color(0xFF059669) : const Color(0xFFE2E8F0),
                width: isSelected ? 1.8 : 1,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                if (pt != null && _viewMode != _RouteViewMode.listOnly) {
                  setState(() => _selectedWarga = warga);
                  _mapController.move(pt, 16.0);
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: color,
                          child: Text(
                            '$orderNum',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                warga['nama_lengkap']?.toString() ?? '-',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                '${warga['kode'] ?? '-'} • RT ${warga['rt'] ?? '-'}/RW ${warga['rw'] ?? '-'}',
                                style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                              ),
                              Text(
                                '${warga['alamat'] ?? '-'}, Desa ${warga['desa'] ?? '-'}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569)),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: bgColor,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            RuteHelper.statusLabel(status),
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.schedule_rounded, size: 13, color: Color(0xFF64748B)),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'Terakhir diambil: $terakhirTeks',
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                        ),
                        if (pt == null)
                          const Text(
                            'Tanpa koordinat',
                            style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (pt != null) ...[
                          OutlinedButton.icon(
                            onPressed: () => _openGoogleMapsSingle(pt),
                            icon: const Icon(Icons.directions_rounded, size: 15),
                            label: const Text('Maps', style: TextStyle(fontSize: 11.5)),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF334155),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if ((warga['qr_code']?.toString() ?? '').isNotEmpty) ...[
                          OutlinedButton.icon(
                            onPressed: () => _showQrCodeDialog(warga),
                            icon: const Icon(Icons.qr_code, size: 15),
                            label: const Text('QR', style: TextStyle(fontSize: 11.5)),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF059669),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: isDoneToday
                                ? null
                                : () => _openCatatPengambilan(warga),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF059669),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              elevation: 0,
                            ),
                            icon: Icon(
                              isDoneToday ? Icons.check_circle : Icons.check_rounded,
                              size: 16,
                            ),
                            label: Text(
                              isDoneToday ? 'Sudah Diambil Hari Ini' : 'Catat Pengambilan',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
