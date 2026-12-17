import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class RiwayatPengambilanPetugasPage extends StatefulWidget {
  const RiwayatPengambilanPetugasPage({super.key});

  @override
  State<RiwayatPengambilanPetugasPage> createState() =>
      _RiwayatPengambilanPetugasPageState();
}

class _RiwayatPengambilanPetugasPageState
    extends State<RiwayatPengambilanPetugasPage> {
  bool _isLoading = true;
  String? _errorMessage;
  bool _onlyToday = false;
  String _targetFilter = 'semua'; // 'semua' | 'warga' | 'tps'
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _fetchRiwayat();
  }

  Future<void> _fetchRiwayat() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final params = <String>[];
      if (_onlyToday) params.add('hari_ini=1');
      if (_targetFilter != 'semua') params.add('tipe_target=$_targetFilter');
      final query = params.isNotEmpty ? '?${params.join('&')}' : '';

      final response = await ApiClient.get('/petugas/pengambilan-sampah$query');
      if (!mounted) return;

      if (response.statusCode == 200) {
        final body = json.decode(response.body) as Map<String, dynamic>;
        final rawList = (body['data'] as List?) ?? [];
        setState(() {
          _items = rawList
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _isLoading = false;
        });
      } else {
        String msg = 'Gagal memuat riwayat pengambilan (HTTP ${response.statusCode}).';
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
            : 'Terjadi kesalahan saat memuat riwayat pengambilan.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      appBar: AppBar(
        title: const Text(
          'Riwayat Pengambilan Sampah',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Muat ulang',
            onPressed: _fetchRiwayat,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('Hari Ini'),
                    selected: _onlyToday,
                    selectedColor: const Color(0xFFECFDF5),
                    checkmarkColor: const Color(0xFF059669),
                    onSelected: (val) {
                      setState(() => _onlyToday = val);
                      _fetchRiwayat();
                    },
                  ),
                  const SizedBox(width: 8),
                  for (final opt in const [
                    ('semua', 'Semua Target'),
                    ('warga', 'Rumah Warga'),
                    ('tps', 'TPS'),
                  ]) ...[
                    ChoiceChip(
                      label: Text(opt.$2),
                      selected: _targetFilter == opt.$1,
                      selectedColor: const Color(0xFF059669),
                      labelStyle: TextStyle(
                        color: _targetFilter == opt.$1
                            ? Colors.white
                            : const Color(0xFF334155),
                        fontWeight: _targetFilter == opt.$1
                            ? FontWeight.bold
                            : FontWeight.normal,
                        fontSize: 12,
                      ),
                      onSelected: (selected) {
                        if (!selected) return;
                        setState(() => _targetFilter = opt.$1);
                        _fetchRiwayat();
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF059669)),
                  )
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.cloud_off_rounded,
                                size: 48,
                                color: Color(0xFF94A3B8),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _errorMessage!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFF475569),
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: _fetchRiwayat,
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
                      )
                    : _items.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(
                                    Icons.history_toggle_off_rounded,
                                    size: 52,
                                    color: Color(0xFFCBD5E1),
                                  ),
                                  SizedBox(height: 12),
                                  Text(
                                    'Belum ada riwayat pengambilan sampah.',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _fetchRiwayat,
                            color: const Color(0xFF059669),
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _items.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) =>
                                  _buildRiwayatCard(_items[index]),
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildRiwayatCard(Map<String, dynamic> item) {
    final isWarga = item['tipe_target'] == 'warga';
    final warga = item['warga'] is Map
        ? Map<String, dynamic>.from(item['warga'] as Map)
        : null;
    final tps = item['tps'] is Map
        ? Map<String, dynamic>.from(item['tps'] as Map)
        : null;
    final title = isWarga
        ? (warga?['nama_lengkap']?.toString() ?? 'Rumah Warga')
        : (tps?['nama_tps']?.toString() ?? 'TPS');
    final subtitle = isWarga
        ? '${warga?['kode'] ?? '-'} • ${warga?['alamat'] ?? '-'}'
        : '${tps?['kode_tps'] ?? '-'} • Pengambilan Langsung TPS';
    final metode = (item['metode_verifikasi'] ?? 'manual').toString();
    final isQr = metode == 'qr_scan';
    final tanggal = item['tanggal_pengambilan']?.toString() ?? '-';
    final jam = item['jam_ambil']?.toString() ?? '';
    final volume = item['volume_sampah']?.toString() ?? 'normal';
    final catatan = item['catatan']?.toString() ?? '';
    final fotoUrl = ApiClient.resolveStorageUrl(
      item['foto_bukti_url']?.toString() ?? item['foto_bukti']?.toString(),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isWarga
                      ? const Color(0xFFECFDF5)
                      : const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isWarga ? Icons.home_rounded : Icons.delete_sweep_rounded,
                  color: isWarga
                      ? const Color(0xFF059669)
                      : const Color(0xFF0284C7),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
                  color: isQr
                      ? const Color(0xFFECFDF5)
                      : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isQr ? 'QR Scan' : 'Manual',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isQr
                        ? const Color(0xFF047857)
                        : const Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _metaChip(Icons.calendar_today_rounded, '$tanggal $jam WIB'),
              _metaChip(Icons.inventory_2_outlined, 'Volume: $volume'),
              if (tps != null && isWarga)
                _metaChip(
                  Icons.local_shipping_outlined,
                  tps['nama_tps']?.toString() ?? '-',
                ),
            ],
          ),
          if (catatan.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Catatan: $catatan',
              style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
            ),
          ],
          if (fotoUrl != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                fotoUrl,
                height: 130,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metaChip(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: const Color(0xFF64748B)),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569)),
        ),
      ],
    );
  }
}
