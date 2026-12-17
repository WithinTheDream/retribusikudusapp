import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_client.dart';
import '../../utils/rute_helper.dart';
import 'catat_pengambilan_page.dart';
import 'riwayat_pengambilan_petugas_page.dart';
import 'rute_warga_page.dart';
import 'scan_tps_page.dart';

class RuteTpsPage extends StatefulWidget {
  const RuteTpsPage({super.key});

  @override
  State<RuteTpsPage> createState() => _RuteTpsPageState();
}

class _RuteTpsPageState extends State<RuteTpsPage> {
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  final LatLng _centerKudus = const LatLng(-6.8085, 110.8420);

  bool _isLoading = true;
  bool _hasAssignment = true;
  bool _isMapView = false;
  String? _errorMessage;

  List<Map<String, dynamic>> _tpsList = [];
  List<Map<String, dynamic>> _filteredTpsList = [];
  String _selectedFilter = 'Semua'; // 'Semua', 'Perlu Diambil', 'Sudah Selesai'
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    fetchTpsList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> fetchTpsList() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await ApiClient.get('/petugas/tps');
      if (!mounted) return;

      if (response.statusCode == 200) {
        final body = json.decode(response.body) as Map<String, dynamic>;
        final rawList = (body['data'] as List?) ?? [];
        final parsed = rawList
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

        setState(() {
          _hasAssignment = body['has_assignment'] != false;
          _tpsList = parsed;
          _isLoading = false;
          _applyFilters(triggerSetState: false);
        });
      } else {
        String msg = 'Gagal mengambil data zona TPS (HTTP ${response.statusCode}).';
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
            : 'Terjadi kesalahan saat memuat zona TPS.';
        _isLoading = false;
      });
    }
  }

  void _applyFilters({bool triggerSetState = true}) {
    List<Map<String, dynamic>> list = List.from(_tpsList);

    if (_selectedFilter == 'Perlu Diambil') {
      list = list.where(RuteHelper.hasPendingWarga).toList();
    } else if (_selectedFilter == 'Sudah Selesai') {
      list = list.where(RuteHelper.isTpsZoneCompleted).toList();
    }

    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase().trim();
      list = list.where((item) {
        final nama = (item['nama_tps'] ?? '').toString().toLowerCase();
        final kode = (item['kode_tps'] ?? '').toString().toLowerCase();
        final alamat = (item['alamat'] ?? '').toString().toLowerCase();
        final desa = (item['nama_desa'] ?? item['desa'] ?? '').toString().toLowerCase();
        final kec = (item['nama_kecamatan'] ?? item['kecamatan'] ?? '').toString().toLowerCase();
        return nama.contains(q) ||
            kode.contains(q) ||
            alamat.contains(q) ||
            desa.contains(q) ||
            kec.contains(q);
      }).toList();
    }

    list = RuteHelper.sortTpsZones(list);

    if (triggerSetState) {
      setState(() => _filteredTpsList = list);
    } else {
      _filteredTpsList = list;
    }
  }

  Future<void> _openTpsRoute(Map<String, dynamic> tps) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => RuteWargaPage(tps: tps)),
    );
    if (mounted) fetchTpsList();
  }

  Future<void> _openCatatTpsLangsung(Map<String, dynamic> tps) async {
    final res = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => CatatPengambilanPage(tps: tps)),
    );
    if (res == true && mounted) {
      fetchTpsList();
    }
  }

  Future<void> _openTpsMaps(Map<String, dynamic> tps) async {
    final pt = RuteHelper.extractLatLng(tps);
    if (pt == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Koordinat lokasi TPS belum tersedia.')),
      );
      return;
    }
    final uri = RuteHelper.buildSingleStopUri(pt);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tidak dapat membuka Google Maps.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuka peta: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalTps = _tpsList.length;
    int totalWargaSelesai = 0;
    int totalWargaBelum = 0;
    for (final item in _tpsList) {
      totalWargaSelesai += RuteHelper.intVal(item['warga_selesai']);
      totalWargaBelum += RuteHelper.intVal(item['warga_belum']);
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Zona TPS & Pengambilan',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            Text(
              'Pilih zona TPS untuk rute warga atau catat TPS',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        actions: [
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
            icon: const Icon(Icons.people_alt_outlined),
            tooltip: 'Semua Rute Rumah Warga',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RuteWargaPage()),
              );
              if (mounted) fetchTpsList();
            },
          ),
          IconButton(
            icon: Icon(
              _isMapView ? Icons.view_list_rounded : Icons.map_outlined,
              color: const Color(0xFF059669),
            ),
            tooltip: _isMapView ? 'Lihat Daftar Zona TPS' : 'Lihat Peta Zona TPS',
            onPressed: () => setState(() => _isMapView = !_isMapView),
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
                        _buildSummaryHeader(
                          totalTps,
                          totalWargaSelesai,
                          totalWargaBelum,
                        ),
                        _buildFilterBar(),
                        Expanded(
                          child: _isMapView
                              ? _buildMapView()
                              : _buildListView(),
                        ),
                      ],
                    ),
      floatingActionButton: _hasAssignment
          ? FloatingActionButton.extended(
              onPressed: () async {
                final res = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ScanTpsPage()),
                );
                if (res == true && mounted) fetchTpsList();
              },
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
            const Icon(Icons.cloud_off_rounded, size: 52, color: Color(0xFF94A3B8)),
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF475569), fontSize: 14),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: fetchTpsList,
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: const BoxDecoration(
                color: Color(0xFFFEF3C7),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.assignment_late_outlined,
                size: 46,
                color: Color(0xFFD97706),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Belum Ada Penugasan Pengambilan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Akun Anda belum memiliki penugasan wilayah pengambilan sampah. Hubungi Admin Dinas apabila Anda bertugas mengangkut sampah.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryHeader(int totalTps, int selesaiWarga, int belumWarga) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      color: Colors.white,
      child: Row(
        children: [
          _buildStatCard(
            'Zona TPS',
            totalTps.toString(),
            const Color(0xFF0F172A),
            const Color(0xFFF1F5F9),
          ),
          const SizedBox(width: 8),
          _buildStatCard(
            'Warga Belum',
            belumWarga.toString(),
            const Color(0xFFD97706),
            const Color(0xFFFEF3C7),
          ),
          const SizedBox(width: 8),
          _buildStatCard(
            'Warga Selesai',
            selesaiWarga.toString(),
            const Color(0xFF059669),
            const Color(0xFFECFDF5),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    String title,
    String count,
    Color textColor,
    Color bgColor,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              count,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: textColor.withValues(alpha: 0.85),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            onChanged: (val) {
              _searchQuery = val;
              _applyFilters();
            },
            decoration: InputDecoration(
              hintText: 'Cari nama TPS, kode, desa, kecamatan...',
              hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
              prefixIcon: const Icon(Icons.search, size: 20, color: Color(0xFF64748B)),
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
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: ['Semua', 'Perlu Diambil', 'Sudah Selesai'].map((f) {
                final isSel = _selectedFilter == f;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(
                      f,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                        color: isSel ? const Color(0xFF047857) : const Color(0xFF475569),
                      ),
                    ),
                    selected: isSel,
                    selectedColor: const Color(0xFFECFDF5),
                    checkmarkColor: const Color(0xFF059669),
                    side: BorderSide(
                      color: isSel ? const Color(0xFF10B981) : const Color(0xFFCBD5E1),
                    ),
                    onSelected: (_) {
                      _selectedFilter = f;
                      _applyFilters();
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

  Widget _buildListView() {
    if (_filteredTpsList.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_off_outlined, size: 48, color: Color(0xFFCBD5E1)),
              const SizedBox(height: 10),
              const Text(
                'Tidak ada zona TPS yang sesuai filter.',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: fetchTpsList,
      color: const Color(0xFF059669),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
        itemCount: _filteredTpsList.length,
        itemBuilder: (context, index) => _buildTpsZoneCard(_filteredTpsList[index]),
      ),
    );
  }

  Widget _buildTpsZoneCard(Map<String, dynamic> tps) {
    final totalWarga = RuteHelper.intVal(tps['total_warga'] ?? tps['jumlah_warga']);
    final wargaSelesai = RuteHelper.intVal(tps['warga_selesai']);
    final wargaBelum = RuteHelper.intVal(tps['warga_belum']);
    final wargaTerlambat = RuteHelper.intVal(tps['warga_terlambat']);
    final tpsDoneToday = tps['tps_sudah_diambil_hari_ini'] == true ||
        tps['sudah_diambil_hari_ini'] == true;
    final zoneDone = RuteHelper.isTpsZoneCompleted(tps);
    final progress = totalWarga > 0 ? (wargaSelesai / totalWarga).clamp(0.0, 1.0) : (tpsDoneToday ? 1.0 : 0.0);
    final desa = tps['nama_desa'] ?? tps['desa'] ?? '-';
    final kec = tps['nama_kecamatan'] ?? tps['kecamatan'] ?? '-';
    final jarakKm = tps['jarak_km'];

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: wargaTerlambat > 0
              ? const Color(0xFFFCA5A5)
              : (zoneDone ? const Color(0xFFA7F3D0) : const Color(0xFFE2E8F0)),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openTpsRoute(tps),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: zoneDone
                          ? const Color(0xFFECFDF5)
                          : (wargaTerlambat > 0
                              ? const Color(0xFFFEE2E2)
                              : const Color(0xFFFEF3C7)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.local_shipping_rounded,
                      color: zoneDone
                          ? const Color(0xFF059669)
                          : (wargaTerlambat > 0
                              ? const Color(0xFFDC2626)
                              : const Color(0xFFD97706)),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tps['nama_tps']?.toString() ?? '-',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${tps['kode_tps'] ?? '-'} • Desa $desa, Kec. $kec',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF475569),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tps['alamat']?.toString() ?? '-',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (jarakKm != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$jarakKm km',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    totalWarga > 0
                        ? 'Progres Warga: $wargaSelesai / $totalWarga selesai'
                        : (tpsDoneToday ? 'TPS Sudah Diambil Hari Ini' : 'Belum ada warga di zona ini'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      if (wargaTerlambat > 0)
                        _badge('$wargaTerlambat Terlambat', const Color(0xFFDC2626), const Color(0xFFFEE2E2)),
                      if (wargaBelum > 0)
                        _badge('$wargaBelum Belum', const Color(0xFFB45309), const Color(0xFFFEF3C7)),
                      if (zoneDone)
                        _badge('Selesai', const Color(0xFF047857), const Color(0xFFECFDF5)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: const Color(0xFFE2E8F0),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    zoneDone
                        ? const Color(0xFF059669)
                        : (wargaTerlambat > 0
                            ? const Color(0xFFDC2626)
                            : const Color(0xFFD97706)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _openTpsRoute(tps),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.alt_route_rounded, size: 18),
                      label: Text(
                        totalWarga > 0
                            ? 'Rute $totalWarga Warga'
                            : 'Buka Zona TPS',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: tpsDoneToday ? null : () => _openCatatTpsLangsung(tps),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF047857),
                      side: const BorderSide(color: Color(0xFF10B981)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: Icon(
                      tpsDoneToday ? Icons.check_circle : Icons.delete_sweep_outlined,
                      size: 17,
                    ),
                    label: Text(
                      tpsDoneToday ? 'TPS OK' : 'Catat TPS',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: () => _openTpsMaps(tps),
                    tooltip: 'Navigasi ke TPS',
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFFF1F5F9),
                      foregroundColor: const Color(0xFF0F172A),
                    ),
                    icon: const Icon(Icons.directions_rounded, size: 19),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(String text, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }

  Widget _buildMapView() {
    final markers = <Marker>[];
    LatLng initialCenter = _centerKudus;

    for (final tps in _filteredTpsList) {
      final pt = RuteHelper.extractLatLng(tps);
      if (pt == null) continue;
      if (markers.isEmpty) initialCenter = pt;
      final zoneDone = RuteHelper.isTpsZoneCompleted(tps);
      final lateCount = RuteHelper.intVal(tps['warga_terlambat']);
      final color = zoneDone
          ? const Color(0xFF059669)
          : (lateCount > 0 ? const Color(0xFFDC2626) : const Color(0xFFD97706));

      markers.add(
        Marker(
          point: pt,
          width: 110,
          height: 58,
          child: GestureDetector(
            onTap: () => _showTpsMarkerBottomSheet(tps),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: Text(
                    tps['kode_tps']?.toString() ?? 'TPS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Icon(Icons.location_on, color: color, size: 24),
              ],
            ),
          ),
        ),
      );
    }

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: initialCenter,
        initialZoom: 13.0,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.retribusikudusapp',
        ),
        MarkerLayer(markers: markers),
      ],
    );
  }

  void _showTpsMarkerBottomSheet(Map<String, dynamic> tps) {
    final total = RuteHelper.intVal(tps['total_warga'] ?? tps['jumlah_warga']);
    final selesai = RuteHelper.intVal(tps['warga_selesai']);
    final tpsDoneToday = tps['tps_sudah_diambil_hari_ini'] == true ||
        tps['sudah_diambil_hari_ini'] == true;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tps['nama_tps']?.toString() ?? 'TPS',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              '${tps['kode_tps'] ?? '-'} • ${tps['alamat'] ?? '-'}',
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 8),
            Text(
              'Progres warga zona: $selesai / $total selesai',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openTpsRoute(tps);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.alt_route_rounded, size: 18),
                    label: const Text('Buka Peta Rute'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: tpsDoneToday
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _openCatatTpsLangsung(tps);
                        },
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: Text(tpsDoneToday ? 'TPS Selesai' : 'Catat TPS'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
