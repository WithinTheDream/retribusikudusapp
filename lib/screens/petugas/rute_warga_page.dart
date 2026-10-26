import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_client.dart';
import 'catat_pengambilan_page.dart';
import 'scan_tps_page.dart';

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
  bool _isLoading = true;
  List<dynamic> _wargaList = [];
  List<dynamic> _filteredList = [];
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

  Future<void> fetchWargaList() async {
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      String urlStr = '${ApiClient.baseUrl}/petugas/daftar-warga-rute';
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
          _applyFilters();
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

  void _applyFilters() {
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

    setState(() {
      _filteredList = list;
    });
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
        return 'UNKNOWN';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tpsTitle = widget.tps?['nama_tps'] != null
        ? 'Rute Warga - ${widget.tps!['nama_tps']}'
        : 'Rute Pengambilan Rumah Warga';

    final totalCount = _wargaList.length;
    final perluCount = _wargaList.where((w) {
      final st = w['status']?.toString();
      return st == 'terlambat' || st == 'menunggu' || st == 'belum_pernah';
    }).length;
    final selesaiCount = _wargaList.where((w) => w['status'] == 'sudah_diambil').length;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      appBar: AppBar(
        title: Text(
          tpsTitle,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: Color(0xFF0F172A),
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFF059669)),
            tooltip: 'Segarkan Data',
            onPressed: fetchWargaList,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF059669)))
          : Column(
              children: [
                // 1. Ringkasan Status
                _buildSummaryHeader(totalCount, perluCount, selesaiCount),

                // 2. Filter & Search Bar
                _buildFilterBar(),

                // 3. Daftar Warga
                Expanded(
                  child: _buildWargaListView(),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final res = await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const ScanTpsPage()),
          );
          if (res == true) fetchWargaList();
        },
        backgroundColor: const Color(0xFF059669),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.qr_code_scanner_rounded),
        label: const Text(
          'SCAN QR RUMAH',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildSummaryHeader(int total, int perlu, int selesai) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        children: [
          _buildStatCard('Total Rumah', total.toString(), const Color(0xFF0F766E), const Color(0xFFCCFBF1)),
          const SizedBox(width: 8),
          _buildStatCard('Perlu Diambil', perlu.toString(), const Color(0xFFDC2626), const Color(0xFFFEE2E2)),
          const SizedBox(width: 8),
          _buildStatCard('Sudah Selesai', selesai.toString(), const Color(0xFF059669), const Color(0xFFECFDF5)),
        ],
      ),
    );
  }

  Widget _buildStatCard(String title, String count, Color textColor, Color bgColor) {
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
                hintText: 'Cari warga, nomor rumah, alamat...',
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
              children: ['Semua', 'Perlu Diambil', 'Sudah Diambil', 'Terlambat'].map((f) {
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

  Widget _buildWargaListView() {
    if (_filteredList.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.person_search_rounded, size: 60, color: Colors.grey[400]),
            const SizedBox(height: 12),
            const Text(
              'Tidak ada data warga yang sesuai filter',
              style: TextStyle(color: Color(0xFF64748B)),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: fetchWargaList,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
        itemCount: _filteredList.length,
        itemBuilder: (context, index) {
          final warga = _filteredList[index];
          final status = warga['status']?.toString();
          final statusColor = _getStatusColor(status);
          final statusBgColor = _getStatusBgColor(status);
          final statusText = _getStatusLabel(status);
          final statusPengambilan = warga['status_pengambilan'] as Map<String, dynamic>?;

          final isSelesai = status == 'sudah_diambil';

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelesai ? const Color(0xFFA7F3D0) : const Color(0xFFE2E8F0),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Card Warga
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: statusBgColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          isSelesai ? Icons.check_circle_rounded : Icons.home_rounded,
                          color: statusColor,
                          size: 22,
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
                            if ((warga['nama_usaha'] ?? '').toString().isNotEmpty) ...[
                              Text(
                                warga['nama_usaha'],
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF059669),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            Text(
                              '${warga['kode']} • RT ${warga['rt'] ?? '-'}/RW ${warga['rw'] ?? '-'}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusBgColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: statusColor.withValues(alpha: 0.4)),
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
                  const SizedBox(height: 10),

                  // Alamat
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${warga['alamat'] ?? '-'}, Desa ${warga['desa'] ?? '-'}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),

                  // Info Pengambilan Terakhir / Siklus
                  if (statusPengambilan != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelesai ? Icons.event_available : Icons.history_rounded,
                            size: 14,
                            color: const Color(0xFF64748B),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              isSelesai
                                  ? 'Siklus berikutnya: ${statusPengambilan['jadwal_berikutnya_teks']} (${statusPengambilan['sisa_hari'] > 0 ? '${statusPengambilan['sisa_hari']} hari lagi' : '${statusPengambilan['sisa_menit']} mnt lagi'})'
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

                  // Action Buttons
                  Row(
                    children: [
                      if (warga['qr_code'] != null)
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              _showQrCodeDialog(warga);
                            },
                            icon: const Icon(Icons.qr_code, size: 16),
                            label: const Text(
                              'Lihat QR',
                              style: TextStyle(fontSize: 12),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF0F766E),
                              side: const BorderSide(color: Color(0xFF0F766E)),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      if (warga['qr_code'] != null) const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final targetTps = widget.tps ?? {'id': warga['tps_id'], 'nama_tps': warga['nama_tps']};
                            final res = await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => CatatPengambilanPage(
                                  tps: targetTps,
                                  warga: warga,
                                ),
                              ),
                            );
                            if (res == true) fetchWargaList();
                          },
                          icon: Icon(
                            isSelesai ? Icons.check : Icons.local_shipping_outlined,
                            size: 16,
                          ),
                          label: Text(
                            isSelesai ? 'Catat Ulang' : 'Tandai Sampah Diambil',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isSelesai ? const Color(0xFF0F766E) : const Color(0xFF059669),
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
          );
        },
      ),
    );
  }

  void _showQrCodeDialog(Map<String, dynamic> warga) {
    final qrCode = warga['qr_code']?.toString() ?? '';
    final nama = warga['nama_lengkap']?.toString() ?? 'Warga';
    final kode = warga['kode']?.toString() ?? '';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          nama,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Kode: $kode',
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                'https://api.qrserver.com/v1/create-qr-code/?size=200x200&data=${Uri.encodeComponent(qrCode)}',
                width: 180,
                height: 180,
                loadingBuilder: (_, child, progress) {
                  if (progress == null) return child;
                  return const SizedBox(
                    width: 180,
                    height: 180,
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  );
                },
                errorBuilder: (_, _, _) => const Icon(Icons.qr_code, size: 80, color: Colors.grey),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              qrCode,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Color(0xFF059669),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }
}
