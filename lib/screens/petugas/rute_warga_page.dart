import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_client.dart';
import '../../widgets/warga_qr_dialog.dart';
import 'catat_pengambilan_page.dart';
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
  final LatLng _centerKudus = const LatLng(-6.8085, 110.8420);

  bool _isLoading = true;
  bool _hasFittedMap = false;
  _RouteViewMode _viewMode = _RouteViewMode.split;

  List<dynamic> _wargaList = [];
  List<dynamic> _filteredList = [];
  Map<String, dynamic>? _selectedWarga;

  String _searchQuery = '';
  String _selectedFilter = 'Semua'; // 'Semua', 'Perlu Diambil', 'Sudah Diambil', 'Terlambat'

  final TextEditingController _searchController = TextEditingController();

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

  double? _parseCoord(dynamic val) {
    if (val == null) return null;
    final parsed = double.tryParse(val.toString());
    if (parsed == null || parsed == 0.0) return null;
    return parsed;
  }

  LatLng? _wargaLatLng(dynamic warga) {
    final lat = _parseCoord(warga['latitude'] ?? warga['lat']);
    final lng = _parseCoord(warga['longitude'] ?? warga['lokasi_long']);
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  LatLng? _tpsLatLng() {
    final lat = _parseCoord(widget.tps?['latitude']);
    final lng = _parseCoord(widget.tps?['longitude']);
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  int? _tpsIdInt() {
    final raw = widget.tps?['id'];
    if (raw == null) return null;
    return int.tryParse(raw.toString());
  }

  Future<void> fetchWargaList() async {
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      String urlStr = '${ApiClient.baseUrl}/petugas/rute-warga';
      if (widget.tps != null && widget.tps!['id'] != null) {
        urlStr += '?tps_id=${widget.tps!['id']}';
      }

      final response = await http.get(
        Uri.parse(urlStr),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final resData = json.decode(response.body);
        final list = (resData['data'] as List<dynamic>?) ?? [];

        if (!mounted) return;
        setState(() {
          _wargaList = list;
          _isLoading = false;
          _hasFittedMap = false;
          _selectedWarga = null;
          _applyFilters(triggerSetState: false);
        });

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _viewMode != _RouteViewMode.listOnly) {
            _fitMapToMarkers();
          }
        });
      } else {
        if (!mounted) return;
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal memuat daftar warga rute')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Terjadi kesalahan: $e')),
      );
    }
  }

  void _applyFilters({bool triggerSetState = true}) {
    List<dynamic> list = List.from(_wargaList);

    if (_selectedFilter == 'Perlu Diambil') {
      list = list.where((w) {
        final st = w['status']?.toString() ?? '';
        return st == 'terlambat' || st == 'menunggu' || st == 'belum_pernah';
      }).toList();
    } else if (_selectedFilter == 'Sudah Diambil') {
      list = list.where((w) => w['status'] == 'sudah_diambil').toList();
    } else if (_selectedFilter == 'Terlambat') {
      list = list.where((w) => w['status'] == 'terlambat').toList();
    }

    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase().trim();
      list = list.where((w) {
        final nama = (w['nama_lengkap'] ?? '').toString().toLowerCase();
        final usaha = (w['nama_usaha'] ?? '').toString().toLowerCase();
        final kode = (w['kode'] ?? '').toString().toLowerCase();
        final alamat = (w['alamat'] ?? '').toString().toLowerCase();
        final desa = (w['desa'] ?? '').toString().toLowerCase();
        return nama.contains(q) ||
            usaha.contains(q) ||
            kode.contains(q) ||
            alamat.contains(q) ||
            desa.contains(q);
      }).toList();
    }

    if (triggerSetState) {
      setState(() {
        _filteredList = list;
      });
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
      final pt = _wargaLatLng(w);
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
    final latDiff = (maxLat - minLat).abs();
    final lngDiff = (maxLng - minLng).abs();
    final maxDiff = math.max(latDiff, lngDiff);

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
      _hasFittedMap = true;
    } catch (_) {}
  }

  Future<void> _openGoogleMapsSingle(LatLng point) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${point.latitude},${point.longitude}',
    );
    await _launchExternal(uri, 'Tidak dapat membuka Google Maps');
  }

  Future<void> _openMultiStopRoute() async {
    // Prioritaskan warga yang belum diambil, fallback ke semua warga berkoordinat
    final uncollectedPoints = <LatLng>[];
    final allPoints = <LatLng>[];

    for (final w in _filteredList) {
      final pt = _wargaLatLng(w);
      if (pt == null) continue;
      allPoints.add(pt);
      if (w['status'] != 'sudah_diambil') {
        uncollectedPoints.add(pt);
      }
    }

    final targetPoints =
        uncollectedPoints.isNotEmpty ? uncollectedPoints : allPoints;

    if (targetPoints.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada titik koordinat rumah warga di zona TPS ini.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (targetPoints.length == 1) {
      await _openGoogleMapsSingle(targetPoints.first);
      return;
    }

    // Batasi maksimal 9 titik untuk Google Maps URL waypoints
    final capped = targetPoints.take(9).toList();
    final dest = capped.last;
    final waypoints = capped
        .sublist(0, capped.length - 1)
        .map((p) => '${p.latitude},${p.longitude}')
        .join('|');

    final tpsPos = _tpsLatLng();
    final originParam =
        tpsPos != null ? '&origin=${tpsPos.latitude},${tpsPos.longitude}' : '';

    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1$originParam&destination=${dest.latitude},${dest.longitude}&waypoints=${Uri.encodeComponent(waypoints)}&travelmode=driving',
    );
    await _launchExternal(uri, 'Tidak dapat membuka rute Google Maps');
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
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  Future<void> _openCatatPengambilan(Map<String, dynamic> warga) async {
    final targetTps = widget.tps ??
        {'id': warga['tps_id'], 'nama_tps': warga['nama_tps']};
    final res = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CatatPengambilanPage(
          tps: targetTps,
          warga: warga,
        ),
      ),
    );
    if (res == true) {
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
    if (res == true) {
      fetchWargaList();
    }
  }

  Color _getStatusColor(String? status) {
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

  Color _getStatusBgColor(String? status) {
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

  String _getStatusLabel(String? status) {
    switch (status) {
      case 'terlambat':
        return 'TERLAMBAT';
      case 'menunggu':
        return 'MENUNGGU';
      case 'sudah_diambil':
        return 'SUDAH DIAMBIL';
      case 'belum_pernah':
        return 'BELUM PERNAH';
      default:
        return 'MENUNGGU';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tpsName = widget.tps?['nama_tps']?.toString();
    final tpsSub = widget.tps != null
        ? 'Desa ${widget.tps!['nama_desa'] ?? '-'}, Kec. ${widget.tps!['nama_kecamatan'] ?? '-'}'
        : 'Seluruh rumah warga terdaftar';

    final totalCount = _wargaList.length;
    final perluCount = _wargaList.where((w) {
      final st = w['status']?.toString();
      return st == 'terlambat' || st == 'menunggu' || st == 'belum_pernah';
    }).length;
    final selesaiCount =
        _wargaList.where((w) => w['status'] == 'sudah_diambil').length;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tpsName ?? 'Rute Rumah Warga',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Color(0xFF0F172A),
              ),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              tpsSub,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.normal,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        actions: [
          IconButton(
            icon: const Icon(Icons.directions_rounded, color: Color(0xFF0F766E)),
            tooltip: 'Navigasi Rute di Google Maps',
            onPressed: _openMultiStopRoute,
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFF059669)),
            tooltip: 'Segarkan Data',
            onPressed: fetchWargaList,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF059669)),
            )
          : Column(
              children: [
                _buildSummaryAndModeBar(totalCount, perluCount, selesaiCount),
                if (_viewMode != _RouteViewMode.mapOnly) _buildFilterBar(),
                if (_viewMode == _RouteViewMode.split) ...[
                  SizedBox(
                    height: math.min(
                      MediaQuery.of(context).size.height * 0.34,
                      280,
                    ),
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openQrScanner,
        backgroundColor: const Color(0xFF059669),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.qr_code_scanner_rounded),
        label: const Text(
          'SCAN QR WARGA',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildSummaryAndModeBar(int total, int perlu, int selesai) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _buildStatCard(
                'Total Warga',
                total.toString(),
                const Color(0xFF0F766E),
                const Color(0xFFCCFBF1),
              ),
              const SizedBox(width: 8),
              _buildStatCard(
                'Perlu Diambil',
                perlu.toString(),
                const Color(0xFFDC2626),
                const Color(0xFFFEE2E2),
              ),
              const SizedBox(width: 8),
              _buildStatCard(
                'Sudah Diambil',
                selesai.toString(),
                const Color(0xFF059669),
                const Color(0xFFECFDF5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Mode switcher: Peta + Daftar / Peta Penuh / Daftar
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                _buildModeTab(
                  mode: _RouteViewMode.split,
                  icon: Icons.vertical_split_rounded,
                  label: 'Peta + Daftar',
                ),
                _buildModeTab(
                  mode: _RouteViewMode.mapOnly,
                  icon: Icons.map_rounded,
                  label: 'Peta Rute',
                ),
                _buildModeTab(
                  mode: _RouteViewMode.listOnly,
                  icon: Icons.format_list_bulleted_rounded,
                  label: 'Daftar Warga',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeTab({
    required _RouteViewMode mode,
    required IconData icon,
    required String label,
  }) {
    final isSelected = _viewMode == mode;
    return Expanded(
      child: GestureDetector(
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF059669) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: isSelected ? Colors.white : const Color(0xFF475569),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(
      String title, String count, Color textColor, Color bgColor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              count,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            Text(
              title,
              style: TextStyle(
                fontSize: 10,
                color: textColor,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Column(
        children: [
          SizedBox(
            height: 38,
            child: TextField(
              controller: _searchController,
              onChanged: (val) {
                _searchQuery = val;
                _applyFilters();
              },
              decoration: InputDecoration(
                hintText: 'Cari nama warga, kode WR, alamat...',
                hintStyle: const TextStyle(fontSize: 12),
                prefixIcon: const Icon(Icons.search, size: 19),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                filled: true,
                fillColor: const Color(0xFFF1F5F9),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 17),
                        onPressed: () {
                          _searchController.clear();
                          _searchQuery = '';
                          _applyFilters();
                        },
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                {'key': 'Semua', 'label': 'Semua (${_wargaList.length})'},
                {
                  'key': 'Perlu Diambil',
                  'label':
                      'Perlu Diambil (${_wargaList.where((w) { final st = w['status']?.toString() ?? ''; return st == 'terlambat' || st == 'menunggu' || st == 'belum_pernah'; }).length})'
                },
                {
                  'key': 'Sudah Diambil',
                  'label':
                      'Sudah Diambil (${_wargaList.where((w) => w['status'] == 'sudah_diambil').length})'
                },
                if (_wargaList.any((w) => w['status'] == 'terlambat'))
                  {
                    'key': 'Terlambat',
                    'label':
                        'Terlambat (${_wargaList.where((w) => w['status'] == 'terlambat').length})'
                  },
              ].map((item) {
                final key = item['key']!;
                final label = item['label']!;
                final isSel = _selectedFilter == key;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: Text(label),
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                      color: isSel ? Colors.white : const Color(0xFF475569),
                    ),
                    selected: isSel,
                    selectedColor: const Color(0xFF059669),
                    backgroundColor: const Color(0xFFF1F5F9),
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    onSelected: (_) {
                      setState(() {
                        _selectedFilter = key;
                        _applyFilters(triggerSetState: false);
                      });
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
    final routePoints = <LatLng>[];

    final tpsPos = _tpsLatLng();
    if (tpsPos != null) {
      routePoints.add(tpsPos);
      markers.add(
        Marker(
          point: tpsPos,
          width: 72,
          height: 52,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 5,
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.hub_rounded, color: Colors.white, size: 13),
                    SizedBox(width: 3),
                    Text(
                      'TPS',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    int mappedCount = 0;
    for (int i = 0; i < _filteredList.length; i++) {
      final warga = Map<String, dynamic>.from(_filteredList[i]);
      final pt = _wargaLatLng(warga);
      if (pt == null) continue;
      mappedCount++;

      final status = warga['status']?.toString();
      final isSelesai = status == 'sudah_diambil';
      final isSelected =
          _selectedWarga != null && _selectedWarga!['id'] == warga['id'];
      final pinColor = _getStatusColor(status);

      if (!isSelesai) {
        routePoints.add(pt);
      }

      markers.add(
        Marker(
          point: pt,
          width: isSelected ? 46 : 38,
          height: isSelected ? 46 : 38,
          child: GestureDetector(
            onTap: () {
              setState(() {
                _selectedWarga = warga;
              });
              try {
                _mapController.move(pt, math.max(_mapController.camera.zoom, 15.5));
              } catch (_) {}
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: pinColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? const Color(0xFF0F172A) : Colors.white,
                  width: isSelected ? 3 : 2.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Center(
                child: isSelesai
                    ? const Icon(Icons.check, color: Colors.white, size: 18)
                    : Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
    }

    // Jika semua warga sudah diambil, tetap hubungkan titik warga agar rute terlihat
    if (routePoints.length <= 1) {
      for (final w in _filteredList) {
        final pt = _wargaLatLng(w);
        if (pt != null) routePoints.add(pt);
      }
    }

    final initialCenter = tpsPos ??
        (routePoints.isNotEmpty ? routePoints.first : _centerKudus);

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: initialCenter,
            initialZoom: 14.5,
            minZoom: 10.0,
            maxZoom: 18.5,
            onMapReady: () {
              if (!_hasFittedMap) {
                _fitMapToMarkers();
              }
            },
            onTap: (_, _) {
              if (_selectedWarga != null) {
                setState(() => _selectedWarga = null);
              }
            },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.retribusikudus.app',
            ),
            if (routePoints.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: routePoints,
                    strokeWidth: 4,
                    color: const Color(0xFF059669).withValues(alpha: 0.8),
                  ),
                ],
              ),
            MarkerLayer(markers: markers),
          ],
        ),

        // Info jumlah titik lokasi warga di peta
        Positioned(
          top: 10,
          left: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 4,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.pin_drop_rounded,
                  size: 15,
                  color: Color(0xFF059669),
                ),
                const SizedBox(width: 5),
                Text(
                  '$mappedCount / ${_filteredList.length} Lokasi Warga di Peta',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Tombol Fit Camera & Buka Rute Google Maps
        Positioned(
          top: 10,
          right: 10,
          child: Column(
            children: [
              Material(
                color: Colors.white.withValues(alpha: 0.95),
                shape: const CircleBorder(),
                elevation: 2,
                child: IconButton(
                  icon: const Icon(
                    Icons.center_focus_strong_rounded,
                    color: Color(0xFF059669),
                    size: 20,
                  ),
                  tooltip: 'Fokus Semua Lokasi',
                  constraints: const BoxConstraints.tightFor(width: 38, height: 38),
                  padding: EdgeInsets.zero,
                  onPressed: _fitMapToMarkers,
                ),
              ),
              const SizedBox(height: 6),
              Material(
                color: const Color(0xFF0F766E),
                shape: const CircleBorder(),
                elevation: 2,
                child: IconButton(
                  icon: const Icon(
                    Icons.navigation_rounded,
                    color: Colors.white,
                    size: 19,
                  ),
                  tooltip: 'Navigasi Multi-Titik di Google Maps',
                  constraints: const BoxConstraints.tightFor(width: 38, height: 38),
                  padding: EdgeInsets.zero,
                  onPressed: _openMultiStopRoute,
                ),
              ),
            ],
          ),
        ),

        // Kartu preview saat pin warga diklik di peta
        if (_selectedWarga != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: _viewMode == _RouteViewMode.mapOnly ? 80 : 10,
            child: _buildSelectedWargaMapCard(_selectedWarga!),
          ),
      ],
    );
  }

  Widget _buildSelectedWargaMapCard(Map<String, dynamic> warga) {
    final status = warga['status']?.toString();
    final isSelesai = status == 'sudah_diambil';
    final statusColor = _getStatusColor(status);
    final statusBg = _getStatusBgColor(status);
    final pt = _wargaLatLng(warga);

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
                        warga['nama_lengkap'] ?? '-',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        '${warga['alamat'] ?? '-'} • RT ${warga['rt'] ?? '-'}/RW ${warga['rw'] ?? '-'}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _getStatusLabel(status),
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                  padding: EdgeInsets.zero,
                  onPressed: () => setState(() => _selectedWarga = null),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (pt != null)
                  OutlinedButton.icon(
                    onPressed: () => _openGoogleMapsSingle(pt),
                    icon: const Icon(Icons.directions, size: 15),
                    label: const Text('Maps', style: TextStyle(fontSize: 11)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0F766E),
                      side: const BorderSide(color: Color(0xFF0F766E)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                if (pt != null) const SizedBox(width: 6),
                OutlinedButton.icon(
                  onPressed: _openQrScanner,
                  icon: const Icon(Icons.qr_code_scanner, size: 15),
                  label: const Text('Scan QR', style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF059669),
                    side: const BorderSide(color: Color(0xFF059669)),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _openCatatPengambilan(warga),
                    icon: Icon(
                      isSelesai ? Icons.check : Icons.check_circle_outline,
                      size: 15,
                    ),
                    label: Text(
                      isSelesai ? 'Catat Ulang' : 'Cek Manual',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isSelesai
                          ? const Color(0xFF0F766E)
                          : const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      visualDensity: VisualDensity.compact,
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
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.person_search_rounded, size: 56, color: Colors.grey[400]),
            const SizedBox(height: 10),
            const Text(
              'Tidak ada warga di zona TPS ini',
              style: TextStyle(color: Color(0xFF64748B)),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: fetchWargaList,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        itemCount: _filteredList.length,
        itemBuilder: (context, index) {
          final warga = Map<String, dynamic>.from(_filteredList[index]);
          final status = warga['status']?.toString();
          final statusColor = _getStatusColor(status);
          final statusBgColor = _getStatusBgColor(status);
          final statusText = _getStatusLabel(status);
          final statusPengambilan =
              warga['status_pengambilan'] as Map<String, dynamic>?;
          final pt = _wargaLatLng(warga);

          final isSelesai = status == 'sudah_diambil';
          final isSelected =
              _selectedWarga != null && _selectedWarga!['id'] == warga['id'];

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelected
                    ? const Color(0xFF059669)
                    : isSelesai
                        ? const Color(0xFFA7F3D0)
                        : const Color(0xFFE2E8F0),
                width: isSelected ? 1.8 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                if (pt != null && _viewMode != _RouteViewMode.listOnly) {
                  setState(() => _selectedWarga = warga);
                  try {
                    _mapController.move(pt, 16.0);
                  } catch (_) {}
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Nomor urutan titik rute di peta
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isSelesai ? statusColor : statusBgColor,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Center(
                            child: isSelesai
                                ? const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  )
                                : Text(
                                    '${index + 1}',
                                    style: TextStyle(
                                      color: statusColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                warga['nama_lengkap'] ?? '-',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              if ((warga['nama_usaha'] ?? '')
                                  .toString()
                                  .isNotEmpty)
                                Text(
                                  warga['nama_usaha'],
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF059669),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              Text(
                                '${warga['kode'] ?? '-'} • RT ${warga['rt'] ?? '-'}/RW ${warga['rw'] ?? '-'}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: statusBgColor,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            statusText,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    Row(
                      children: [
                        Icon(
                          pt != null
                              ? Icons.location_on_outlined
                              : Icons.location_off_outlined,
                          size: 14,
                          color: pt != null
                              ? const Color(0xFF059669)
                              : const Color(0xFF94A3B8),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${warga['alamat'] ?? '-'}, Desa ${warga['desa'] ?? '-'}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (pt != null)
                          InkWell(
                            onTap: () => _openGoogleMapsSingle(pt),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.directions,
                                    size: 14,
                                    color: Color(0xFF2563EB),
                                  ),
                                  SizedBox(width: 2),
                                  Text(
                                    'Maps',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF2563EB),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),

                    if (statusPengambilan != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isSelesai
                                  ? Icons.event_available
                                  : Icons.history_rounded,
                              size: 14,
                              color: const Color(0xFF64748B),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                isSelesai
                                    ? 'Siklus berikutnya: ${statusPengambilan['jadwal_berikutnya_teks']} (${(statusPengambilan['sisa_hari'] ?? 0) > 0 ? '${statusPengambilan['sisa_hari']} hari lagi' : '${statusPengambilan['sisa_menit']} mnt lagi'})'
                                    : 'Terakhir diambil: ${statusPengambilan['terakhir_diambil_teks'] ?? 'Belum ada data'}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF475569),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),

                    // Action Buttons: Lihat QR + Scan QR + Manual Catat
                    Row(
                      children: [
                        if (warga['qr_code'] != null)
                          OutlinedButton(
                            onPressed: () => _showQrCodeDialog(warga),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF0F766E),
                              side: const BorderSide(color: Color(0xFF0F766E)),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              minimumSize: const Size(0, 36),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: const Icon(Icons.qr_code_2, size: 18),
                          ),
                        if (warga['qr_code'] != null) const SizedBox(width: 6),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _openQrScanner,
                            icon: const Icon(Icons.qr_code_scanner, size: 15),
                            label: const Text(
                              'Scan QR',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF059669),
                              side: const BorderSide(color: Color(0xFF059669)),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _openCatatPengambilan(warga),
                            icon: Icon(
                              isSelesai
                                  ? Icons.check
                                  : Icons.fact_check_outlined,
                              size: 15,
                            ),
                            label: Text(
                              isSelesai ? 'Catat Ulang' : 'Cek Manual',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isSelesai
                                  ? const Color(0xFF0F766E)
                                  : const Color(0xFF059669),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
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

  void _showQrCodeDialog(Map<String, dynamic> warga) {
    final qrCode = warga['qr_code']?.toString() ?? '';
    final nama = warga['nama_lengkap']?.toString() ?? 'Warga';
    final kode = warga['kode']?.toString() ?? '';

    WargaQrDialog.show(
      context,
      qrData: qrCode,
      nama: nama,
      kodeWr: kode,
      alamat: warga['alamat']?.toString(),
      desa: warga['desa']?.toString(),
      rt: warga['rt']?.toString(),
      rw: warga['rw']?.toString(),
    );
  }
}
