import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_client.dart';
import '../../utils/formatters.dart';

class RekapSetoranPage extends StatefulWidget {
  const RekapSetoranPage({super.key});

  @override
  State<RekapSetoranPage> createState() => _RekapSetoranPageState();
}

class _RekapSetoranPageState extends State<RekapSetoranPage> {
  bool _isLoading = true;
  bool _isSubmitting = false;
  Map<String, dynamic> _rekapData = {};
  List<dynamic> _rincian = [];
  List<dynamic> _riwayatSetoran = [];

  final List<String> _namaBulan = const [
    '',
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  @override
  void initState() {
    super.initState();
    fetchRekap();
  }

  String _formatPeriode(dynamic bulan, dynamic tahun) {
    final b = int.tryParse(bulan?.toString() ?? '') ?? 0;
    final bLabel = (b >= 1 && b <= 12) ? _namaBulan[b] : (bulan?.toString() ?? '-');
    final t = tahun?.toString() ?? '';
    return '$bLabel $t'.trim();
  }

  Future<void> fetchRekap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      final url = Uri.parse('${ApiClient.baseUrl}/petugas/setoran/rekap');
      final response = await http.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        final data = (body['data'] as Map<String, dynamic>?) ?? {};
        if (!mounted) return;
        setState(() {
          _rekapData = data;
          _rincian = (data['rincian'] as List<dynamic>?) ?? [];
          _riwayatSetoran = (data['riwayat_setoran'] as List<dynamic>?) ?? [];
          _isLoading = false;
        });
      } else {
        if (!mounted) return;
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengambil data rekap setoran')),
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

  Future<void> _confirmAndSubmitSetoran() async {
    if (_isSubmitting || _rincian.isEmpty) return;

    final totalUang = _rekapData['total_uang'] ?? 0;
    final count = _rincian.length;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Konfirmasi Setoran Tunai',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Text(
          'Kirim setoran sebesar ${AppFormatters.formatRupiah(totalUang)} dari $count warga (pembayaran tunai) ke Bendahara?',
          style: const TextStyle(fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
            ),
            child: const Text('Ya, Submit Setoran'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _submitSetoran();
    }
  }

  Future<void> _submitSetoran() async {
    setState(() => _isSubmitting = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      final url = Uri.parse('${ApiClient.baseUrl}/petugas/setoran/submit');
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      );

      final data = json.decode(response.body);
      if (!mounted) return;

      if (response.statusCode == 200 && data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Setoran tunai berhasil dikirim ke Bendahara!'),
            backgroundColor: Color(0xFF059669),
            duration: Duration(seconds: 3),
          ),
        );
        setState(() => _isSubmitting = false);
        await fetchRekap();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'Gagal mengirim setoran'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
        setState(() => _isSubmitting = false);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Terjadi kesalahan: $e')),
      );
      setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAF9),
        appBar: AppBar(
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Rekap Setoran Tunai',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                  color: Color(0xFF0F172A),
                ),
              ),
              Text(
                'Penerimaan tunai langsung oleh Anda',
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
              icon: const Icon(Icons.refresh, color: Color(0xFF059669)),
              tooltip: 'Perbarui',
              onPressed: _isSubmitting
                  ? null
                  : () {
                      setState(() => _isLoading = true);
                      fetchRekap();
                    },
            ),
          ],
          bottom: TabBar(
            labelColor: const Color(0xFF059669),
            unselectedLabelColor: const Color(0xFF64748B),
            indicatorColor: const Color(0xFF059669),
            labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            tabs: [
              Tab(text: 'Belum Disetor (${_rincian.length})'),
              Tab(text: 'Riwayat Setoran (${_riwayatSetoran.length})'),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFF059669)),
              )
            : TabBarView(
                children: [
                  _buildBelumDisetorTab(),
                  _buildRiwayatTab(),
                ],
              ),
      ),
    );
  }

  Widget _buildBelumDisetorTab() {
    final totalUang = _rekapData['total_uang'] ?? 0;

    if (_rincian.isEmpty) {
      return RefreshIndicator(
        onRefresh: fetchRekap,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 80),
          children: const [
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 64,
                    color: Color(0xFF94A3B8),
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Belum Ada Setoran Tunai',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Data warga yang membayar langsung secara tunai kepada Anda (tidak melalui E-Banking) akan tampil di sini sebelum disetor ke Bendahara.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: fetchRekap,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              children: [
                // Summary Card Total Uang Tunai
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF065F46), Color(0xFF059669)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF059669).withValues(alpha: 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.payments_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Total Uang Tunai Belum Disetor',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.white70,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  'Pembayaran langsung (tunai) ke Anda',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.white60,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        AppFormatters.formatRupiah(totalUang),
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${_rincian.length} Warga Bayar Tunai',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Section Title
                Row(
                  children: [
                    const Icon(
                      Icons.people_alt_rounded,
                      size: 18,
                      color: Color(0xFF059669),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Daftar Warga Pembayar Tunai (${_rincian.length})',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // List of citizens who paid cash to this petugas
                ..._rincian.map(
                  (item) => _buildPayerCard(Map<String, dynamic>.from(item)),
                ),
              ],
            ),
          ),
        ),

        // Sticky Submit Footer
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _confirmAndSubmitSetoran,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 19),
                label: Text(
                  _isSubmitting
                      ? 'Mengirim Setoran...'
                      : 'Submit Setoran ke Bendahara',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPayerCard(Map<String, dynamic> item, {bool compact = false}) {
    final warga = (item['warga'] as Map<String, dynamic>?) ??
        (item['tagihan']?['wajib_retribusi'] as Map<String, dynamic>?) ??
        {};
    final nama = warga['nama_lengkap']?.toString() ?? 'Warga';
    final kodeWr = warga['kode']?.toString() ?? '';
    final alamat = warga['alamat']?.toString() ?? '-';
    final desa = warga['desa'] is Map
        ? warga['desa']['desa']?.toString()
        : warga['desa']?.toString();
    final rt = warga['rt']?.toString() ?? '';
    final rw = warga['rw']?.toString() ?? '';
    final nominal = item['nominal_bayar'] ?? 0;
    final noBayar = item['nomor_pembayaran']?.toString() ?? '-';
    final waktu = item['waktu_bayar_teks']?.toString() ??
        item['waktu_bayar']?.toString() ??
        '-';
    final periode = _formatPeriode(
      item['bulan'] ?? item['tagihan']?['bulan'],
      item['tahun'] ?? item['tagihan']?['tahun'],
    );

    final alamatLengkap = [
      alamat,
      if (rt.isNotEmpty || rw.isNotEmpty) 'RT $rt/RW $rw',
      if (desa != null && desa.isNotEmpty) 'Desa $desa',
    ].join(', ');

    return Container(
      margin: EdgeInsets.only(bottom: compact ? 8 : 10),
      padding: EdgeInsets.all(compact ? 11 : 14),
      decoration: BoxDecoration(
        color: compact ? const Color(0xFFF8FAFC) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: compact ? 16 : 19,
                backgroundColor: const Color(0xFFECFDF5),
                child: const Icon(
                  Icons.person_rounded,
                  color: Color(0xFF059669),
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nama,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: compact ? 13 : 14,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    if (kodeWr.isNotEmpty)
                      Text(
                        '$kodeWr • Periode $periode',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                        ),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    AppFormatters.formatRupiah(nominal),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: compact ? 13 : 15,
                      color: const Color(0xFF059669),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: const Text(
                      'TUNAI',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF047857),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 13,
                color: Color(0xFF94A3B8),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  alamatLengkap,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(
                Icons.receipt_outlined,
                size: 13,
                color: Color(0xFF94A3B8),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '$noBayar • $waktu',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRiwayatTab() {
    if (_riwayatSetoran.isEmpty) {
      return RefreshIndicator(
        onRefresh: fetchRekap,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 80),
          children: const [
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.history_rounded,
                    size: 60,
                    color: Color(0xFF94A3B8),
                  ),
                  SizedBox(height: 14),
                  Text(
                    'Belum Ada Riwayat Setoran',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Setoran tunai yang sudah Anda kirim ke Bendahara akan tercatat di sini beserta daftar warganya.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: fetchRekap,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _riwayatSetoran.length,
        itemBuilder: (context, index) {
          final s = Map<String, dynamic>.from(_riwayatSetoran[index]);
          final status = (s['status_setoran'] ?? 'menunggu').toString().toLowerCase();
          final items = (s['rincian'] as List<dynamic>?) ?? [];

          Color statusBg;
          Color statusColor;
          String statusLabel;

          if (status == 'diterima' || status == 'terverifikasi' || status == 'disetujui') {
            statusBg = const Color(0xFFECFDF5);
            statusColor = const Color(0xFF047857);
            statusLabel = 'DITERIMA';
          } else if (status == 'ditolak') {
            statusBg = const Color(0xFFFEE2E2);
            statusColor = const Color(0xFFDC2626);
            statusLabel = 'DITOLAK';
          } else {
            statusBg = const Color(0xFFFEF3C7);
            statusColor = const Color(0xFFB45309);
            statusLabel = 'MENUNGGU';
          }

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                leading: Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    status == 'diterima'
                        ? Icons.verified_rounded
                        : Icons.receipt_long_rounded,
                    color: statusColor,
                    size: 20,
                  ),
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s['nomor_setoran']?.toString() ?? '-',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppFormatters.formatRupiah(s['total_setoran'] ?? 0),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Color(0xFF059669),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${s['jumlah_transaksi'] ?? items.length} warga • ${s['tanggal_teks'] ?? s['tanggal_setor'] ?? '-'}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      if (s['bendahara'] != null)
                        Text(
                          'Bendahara: ${s['bendahara']}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF475569),
                          ),
                        ),
                    ],
                  ),
                ),
                children: [
                  const Divider(height: 14, color: Color(0xFFE2E8F0)),
                  if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Tidak ada rincian warga pada setoran ini.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    )
                  else
                    ...items.map(
                      (p) => _buildPayerCard(
                        Map<String, dynamic>.from(p),
                        compact: true,
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
