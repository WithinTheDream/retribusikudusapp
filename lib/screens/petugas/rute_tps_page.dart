import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_client.dart';
import 'scan_tps_page.dart';
import 'rute_warga_page.dart';

class RuteTpsPage extends StatefulWidget {
  const RuteTpsPage({super.key});

  @override
  State<RuteTpsPage> createState() => _RuteTpsPageState();
}

class _RuteTpsPageState extends State<RuteTpsPage> {
  final MapController _mapController = MapController();
  final LatLng _centerKudus = const LatLng(-6.8085, 110.8420);

  bool _isLoading = true;
  bool _isMapView = false;
  List<dynamic> _tpsList = [];
  List<dynamic> _filteredTpsList = [];
  String _searchQuery = '';
  String _selectedFilter = 'Semua'; // 'Semua', 'Perlu Diambil', 'Sudah Selesai'

  final TextEditingController _searchController = TextEditingController();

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

  int _intVal(dynamic v) => int.tryParse(v?.toString() ?? '0') ?? 0;

  Future<void> fetchTpsList() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      final url = Uri.parse('${ApiClient.baseUrl}/petugas/tps');
      final response = await http.get(
        url,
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
          _tpsList = list;
          _isLoading = false;
          _applyFilters();
        });
      } else {
        if (!mounted) return;
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengambil data zona TPS')),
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

  bool _isTpsCompleted(Map<String, dynamic> tps) {
    final totalWarga = _intVal(tps['total_warga']);
    final wargaBelum = _intVal(tps['warga_belum']);
    if (totalWarga > 0) {
      return wargaBelum == 0;
    }
    return tps['semua_warga_selesai'] == true ||
        tps['sudah_diambil_hari_ini'] == true;
  }

  bool _hasPendingWarga(Map<String, dynamic> tps) {
    final totalWarga = _intVal(tps['total_warga']);
    final wargaBelum = _intVal(tps['warga_belum']);
    if (totalWarga > 0) {
      return wargaBelum > 0;
    }
    return false;
  }

  void _applyFilters() {
    List<dynamic> list = List.from(_tpsList);

    if (_selectedFilter == 'Perlu Diambil') {
      list = list.where((item) => _hasPendingWarga(item)).toList();
    } else if (_selectedFilter == 'Sudah Selesai') {
      list = list.where((item) {
        final totalWarga = _intVal(item['total_warga']);
        return totalWarga > 0 && _isTpsCompleted(item);
      }).toList();
    }

    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase().trim();
      list = list.where((item) {
        final nama = (item['nama_tps'] ?? '').toString().toLowerCase();
        final kode = (item['kode_tps'] ?? '').toString().toLowerCase();
        final kec = (item['nama_kecamatan'] ?? '').toString().toLowerCase();
        final desa = (item['nama_desa'] ?? '').toString().toLowerCase();
        final alamat = (item['alamat'] ?? '').toString().toLowerCase();
        return nama.contains(q) ||
            kode.contains(q) ||
            kec.contains(q) ||
            desa.contains(q) ||
            alamat.contains(q);
      }).toList();
    }

    // Prioritaskan TPS yang memiliki warga perlu diambil di atas
    list.sort((a, b) {
      final aBelum = _intVal(a['warga_belum']);
      final bBelum = _intVal(b['warga_belum']);
      if (aBelum != bBelum) return bBelum.compareTo(aBelum);
      final aTotal = _intVal(a['total_warga']);
      final bTotal = _intVal(b['total_warga']);
      return bTotal.compareTo(aTotal);
    });

    setState(() {
      _filteredTpsList = list;
    });
  }

  Future<void> _openTpsRoute(Map<String, dynamic> tps) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RuteWargaPage(tps: tps),
      ),
    );
    if (mounted) {
      fetchTpsList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalTps = _tpsList.length;
    int totalWargaSelesai = 0;
    int totalWargaBelum = 0;
    for (final item in _tpsList) {
      totalWargaSelesai += _intVal(item['warga_selesai']);
      totalWargaBelum += _intVal(item['warga_belum']);
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pengambilan Sampah',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 17,
                color: Color(0xFF0F172A),
              ),
            ),
            Text(
              'Pilih zona TPS untuk rute & cek warga',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        actions: [
          IconButton(
            icon: const Icon(Icons.people_alt_outlined, color: Color(0xFF059669)),
            tooltip: 'Semua Rumah Warga',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const RuteWargaPage()),
              );
              if (mounted) fetchTpsList();
            },
          ),
          IconButton(
            icon: Icon(
              _isMapView ? Icons.format_list_bulleted : Icons.map_outlined,
              color: const Color(0xFF059669),
            ),
            tooltip: _isMapView ? 'Lihat Daftar TPS' : 'Lihat Peta Zona TPS',
            onPressed: () {
              setState(() => _isMapView = !_isMapView);
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFF059669)),
            tooltip: 'Segarkan Data',
            onPressed: () {
              setState(() => _isLoading = true);
              fetchTpsList();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF059669)),
            )
          : Column(
              children: [
                _buildSummaryHeader(totalTps, totalWargaSelesai, totalWargaBelum),
                _buildFilterBar(),
                Expanded(
                  child: _isMapView ? _buildMapView() : _buildListView(),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final res = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const ScanTpsPage(),
            ),
          );
          if (res == true) {
            setState(() => _isLoading = true);
            fetchTpsList();
          }
        },
        backgroundColor: const Color(0xFF059669),
        foregroundColor: Colors.white,
        elevation: 4,
        icon: const Icon(Icons.qr_code_scanner_rounded),
        label: const Text(
          'SCAN QR WARGA',
          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5),
        ),
      ),
    );
  }

  Widget _buildSummaryHeader(int totalTps, int selesaiWarga, int belumWarga) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        children: [
          _buildStatCard(
            'Zona TPS',
            totalTps.toString(),
            const Color(0xFF0F766E),
            const Color(0xFFCCFBF1),
          ),
          const SizedBox(width: 8),
          _buildStatCard(
            'Warga Selesai',
            selesaiWarga.toString(),
            const Color(0xFF059669),
            const Color(0xFFECFDF5),
          ),
          const SizedBox(width: 8),
          _buildStatCard(
            'Perlu Diambil',
            belumWarga.toString(),
            const Color(0xFFD97706),
            const Color(0xFFFEF3C7),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
      String title, String count, Color textColor, Color bgColor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              count,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            Text(
              title,
              style: TextStyle(
                fontSize: 11,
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
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        children: [
          SizedBox(
            height: 40,
            child: TextField(
              controller: _searchController,
              onChanged: (val) {
                _searchQuery = val;
                _applyFilters();
              },
              decoration: InputDecoration(
                hintText: 'Cari nama TPS, desa, kecamatan...',
                hintStyle: const TextStyle(fontSize: 13),
                prefixIcon: const Icon(Icons.search, size: 20),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                filled: true,
                fillColor: const Color(0xFFF1F5F9),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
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
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['Semua', 'Perlu Diambil', 'Sudah Selesai'].map((f) {
                final isSel = _selectedFilter == f;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: Text(f),
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                      color: isSel ? Colors.white : const Color(0xFF475569),
                    ),
                    selected: isSel,
                    selectedColor: const Color(0xFF059669),
                    backgroundColor: const Color(0xFFF1F5F9),
                    side: BorderSide.none,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    onSelected: (_) {
                      setState(() {
                        _selectedFilter = f;
                        _applyFilters();
                      });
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
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off_rounded, size: 60, color: Colors.grey[400]),
            const SizedBox(height: 12),
            const Text(
              'Tidak ada zona TPS yang sesuai filter',
              style: TextStyle(color: Color(0xFF64748B)),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: fetchTpsList,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        itemCount: _filteredTpsList.length,
        itemBuilder: (context, index) {
          final tps = Map<String, dynamic>.from(_filteredTpsList[index]);
          final totalWarga = _intVal(tps['total_warga']);
          final wargaSelesai = _intVal(tps['warga_selesai']);
          final wargaBelum = _intVal(tps['warga_belum']);
          final wargaTerlambat = _intVal(tps['warga_terlambat']);
          final isSelesai = totalWarga > 0 && wargaBelum == 0;
          final progress = totalWarga > 0 ? (wargaSelesai / totalWarga) : 0.0;

          Color badgeBg;
          Color badgeBorder;
          Color badgeText;
          String badgeLabel;

          if (totalWarga == 0) {
            badgeBg = const Color(0xFFF1F5F9);
            badgeBorder = const Color(0xFFCBD5E1);
            badgeText = const Color(0xFF64748B);
            badgeLabel = '0 WARGA';
          } else if (isSelesai) {
            badgeBg = const Color(0xFFECFDF5);
            badgeBorder = const Color(0xFFA7F3D0);
            badgeText = const Color(0xFF047857);
            badgeLabel = 'SELESAI';
          } else if (wargaTerlambat > 0) {
            badgeBg = const Color(0xFFFEE2E2);
            badgeBorder = const Color(0xFFFECACA);
            badgeText = const Color(0xFFDC2626);
            badgeLabel = '$wargaBelum BELUM';
          } else {
            badgeBg = const Color(0xFFFEF3C7);
            badgeBorder = const Color(0xFFFDE68A);
            badgeText = const Color(0xFFB45309);
            badgeLabel = '$wargaBelum BELUM';
          }

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelesai
                    ? const Color(0xFFA7F3D0)
                    : wargaTerlambat > 0
                        ? const Color(0xFFFECACA)
                        : const Color(0xFFE2E8F0),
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
              onTap: () => _openTpsRoute(tps),
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.all(14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            isSelesai
                                ? Icons.check_circle_rounded
                                : Icons.hub_rounded,
                            color: badgeText,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tps['nama_tps'] ?? '-',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${tps['kode_tps'] ?? '-'} • Desa ${tps['nama_desa'] ?? '-'}, Kec. ${tps['nama_kecamatan'] ?? '-'}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: badgeBorder),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: badgeText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: Color(0xFF94A3B8),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            tps['alamat'] ?? '-',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Progress pengambilan per warga di zona TPS ini
                    Row(
                      children: [
                        const Icon(
                          Icons.group_outlined,
                          size: 15,
                          color: Color(0xFF059669),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$wargaSelesai / $totalWarga Warga Diambil',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        const Spacer(),
                        if (wargaTerlambat > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '$wargaTerlambat Terlambat',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFDC2626),
                              ),
                            ),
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
                          isSelesai
                              ? const Color(0xFF059669)
                              : wargaTerlambat > 0
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFFF59E0B),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.route_rounded,
                            color: Color(0xFF059669),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              totalWarga > 0
                                  ? 'Buka Peta Rute & Daftar $totalWarga Warga'
                                  : 'Lihat Zona TPS (Belum ada warga terdaftar)',
                              style: const TextStyle(
                                color: Color(0xFF047857),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_ios_rounded,
                            color: Color(0xFF059669),
                            size: 13,
                          ),
                        ],
                      ),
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

  Widget _buildMapView() {
    final markers = <Marker>[];

    for (var rawTps in _filteredTpsList) {
      final tps = Map<String, dynamic>.from(rawTps);
      final lat = double.tryParse(tps['latitude']?.toString() ?? '');
      final lng = double.tryParse(tps['longitude']?.toString() ?? '');
      final totalWarga = _intVal(tps['total_warga']);
      final wargaSelesai = _intVal(tps['warga_selesai']);
      final isSelesai = totalWarga > 0 && _isTpsCompleted(tps);

      if (lat != null && lng != null) {
        markers.add(
          Marker(
            point: LatLng(lat, lng),
            width: 66,
            height: 60,
            child: GestureDetector(
              onTap: () => _openTpsRoute(tps),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: isSelesai
                          ? const Color(0xFF059669)
                          : totalWarga == 0
                              ? const Color(0xFF64748B)
                              : const Color(0xFFD97706),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.28),
                          blurRadius: 5,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isSelesai ? Icons.check : Icons.people_alt_rounded,
                          color: Colors.white,
                          size: 13,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '$wargaSelesai/$totalWarga',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      tps['kode_tps']?.toString() ?? 'TPS',
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    }

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _centerKudus,
            initialZoom: 12.5,
            minZoom: 10.0,
            maxZoom: 18.0,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.retribusikudus.app',
            ),
            MarkerLayer(markers: markers),
          ],
        ),
        Positioned(
          top: 12,
          left: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 4,
                ),
              ],
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tap pin TPS untuk rute warga',
                  style: TextStyle(
                    fontSize: 10,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 11, color: Color(0xFF059669)),
                    SizedBox(width: 6),
                    Text(
                      'Semua Warga Selesai',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 3),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 11, color: Color(0xFFD97706)),
                    SizedBox(width: 6),
                    Text(
                      'Ada Warga Perlu Diambil',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Positioned(
          bottom: 90,
          right: 12,
          child: FloatingActionButton.small(
            heroTag: 'reset_tps_map',
            onPressed: () {
              _mapController.move(_centerKudus, 12.5);
            },
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF059669),
            child: const Icon(Icons.my_location),
          ),
        ),
      ],
    );
  }
}
