import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/api_client.dart';
import '../../utils/formatters.dart';

class RekapSetoranPage extends StatefulWidget {
  const RekapSetoranPage({super.key});

  @override
  State<RekapSetoranPage> createState() => _RekapSetoranPageState();
}

class _RekapSetoranPageState extends State<RekapSetoranPage> {
  bool isLoading = true;
  bool isSubmitting = false;
  String? errorMessage;
  Map<String, dynamic> rekapData = {};

  DateTime? _tanggalDari;
  DateTime? _tanggalSampai;

  @override
  void initState() {
    super.initState();
    fetchRekap();
  }

  String _formatQueryDate(DateTime date) =>
      DateFormat('yyyy-MM-dd').format(date);

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDateRange:
          _tanggalDari != null && _tanggalSampai != null
              ? DateTimeRange(start: _tanggalDari!, end: _tanggalSampai!)
              : null,
    );
    if (picked != null) {
      setState(() {
        _tanggalDari = picked.start;
        _tanggalSampai = picked.end;
        isLoading = true;
      });
      await fetchRekap();
    }
  }

  void _clearDateFilter() {
    setState(() {
      _tanggalDari = null;
      _tanggalSampai = null;
      isLoading = true;
    });
    fetchRekap();
  }

  Future<void> fetchRekap() async {
    setState(() => errorMessage = null);
    try {
      final params = <String>[];
      if (_tanggalDari != null) {
        params.add('tanggal_dari=${_formatQueryDate(_tanggalDari!)}');
      }
      if (_tanggalSampai != null) {
        params.add('tanggal_sampai=${_formatQueryDate(_tanggalSampai!)}');
      }
      final query = params.isEmpty ? '' : '?${params.join('&')}';

      final response = await ApiClient.get('/petugas/setoran/rekap$query');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (!mounted) return;
        setState(() {
          rekapData = (data['data'] as Map<String, dynamic>?) ?? {};
          isLoading = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          isLoading = false;
          errorMessage =
              'Gagal mengambil data rekap setoran (HTTP ${response.statusCode}).';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        errorMessage =
            ApiClient.isNetworkException(e)
                ? 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.'
                : 'Terjadi kesalahan saat memuat rekap setoran.';
      });
    }
  }

  Future<void> _confirmAndSubmitSetoran() async {
    final total = rekapData['total_uang'] ?? 0;
    final jumlah = rekapData['jumlah_transaksi'] ?? 0;

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Konfirmasi Submit Setoran'),
            content: Text(
              'Ajukan setoran sebesar ${AppFormatters.formatRupiah(total)} untuk $jumlah transaksi tunai ke Bendahara?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Batal'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Ya, Ajukan Setoran'),
              ),
            ],
          ),
    );

    if (confirmed == true) {
      await _submitSetoran();
    }
  }

  Future<void> _submitSetoran() async {
    if (isSubmitting) return;
    setState(() => isSubmitting = true);

    try {
      final body = <String, dynamic>{};
      if (_tanggalDari != null) {
        body['tanggal_dari'] = _formatQueryDate(_tanggalDari!);
      }
      if (_tanggalSampai != null) {
        body['tanggal_sampai'] = _formatQueryDate(_tanggalSampai!);
      }

      final response = await ApiClient.post(
        '/petugas/setoran/submit',
        body: json.encode(body),
      );

      final data = json.decode(response.body);
      if (!mounted) return;

      if (response.statusCode == 200 && data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Setoran berhasil dikirim ke Bendahara!'),
            backgroundColor: Color(0xFF059669),
            duration: Duration(seconds: 3),
          ),
        );
        setState(() => isSubmitting = false);
        await fetchRekap();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'Gagal mengirim setoran.'),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => isSubmitting = false);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ApiClient.isNetworkException(e)
                ? 'Koneksi jaringan tidak tersedia.'
                : 'Terjadi kesalahan saat mengirim setoran.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      setState(() => isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final int jumlahTransaksi =
        (rekapData['jumlah_transaksi'] as num?)?.toInt() ?? 0;
    final int hariSebelumnya =
        (rekapData['transaksi_hari_sebelumnya'] as num?)?.toInt() ?? 0;
    final List<dynamic> rincian =
        (rekapData['rincian'] as List<dynamic>?) ?? [];
    final List<dynamic> riwayat =
        (rekapData['riwayat_setoran'] as List<dynamic>?) ?? [];

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Rekap & Setoran Kas'),
          actions: [
            IconButton(
              icon: const Icon(Icons.date_range_outlined),
              tooltip: 'Filter Tanggal',
              onPressed: _pickDateRange,
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Perbarui',
              onPressed:
                  isSubmitting
                      ? null
                      : () {
                        setState(() => isLoading = true);
                        fetchRekap();
                      },
            ),
          ],
          bottom: TabBar(
            indicatorColor: const Color(0xFF059669),
            labelColor: const Color(0xFF047857),
            unselectedLabelColor: const Color(0xFF64748B),
            labelStyle: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
            tabs: [
              Tab(text: 'Belum Disetor ($jumlahTransaksi)'),
              Tab(text: 'Riwayat Setoran (${riwayat.length})'),
            ],
          ),
        ),
        body:
            isLoading
                ? const Center(child: CircularProgressIndicator())
                : errorMessage != null
                ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.cloud_off,
                          size: 52,
                          color: Colors.redAccent,
                        ),
                        const SizedBox(height: 12),
                        Text(errorMessage!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () {
                            setState(() => isLoading = true);
                            fetchRekap();
                          },
                          child: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                )
                : TabBarView(
                  children: [
                    // TAB 1: BELUM DISETOR
                    RefreshIndicator(
                      onRefresh: fetchRekap,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16.0),
                        children: [
                          if (_tanggalDari != null && _tanggalSampai != null)
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFFBFDBFE),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.filter_alt_outlined,
                                    size: 18,
                                    color: Color(0xFF2563EB),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Filter: ${_formatQueryDate(_tanggalDari!)} s/d ${_formatQueryDate(_tanggalSampai!)}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: Color(0xFF1E40AF),
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: _clearDateFilter,
                                    child: const Text('Reset'),
                                  ),
                                ],
                              ),
                            ),
                          if (hariSebelumnya > 0)
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFFDE68A),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.info_outline,
                                    color: Color(0xFFD97706),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Terdapat $hariSebelumnya transaksi tunai dari hari sebelumnya yang belum disetorkan dan sudah otomatis masuk ke rekap ini.',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: Color(0xFF92400E),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Card(
                            elevation: 3,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(22.0),
                              child: Column(
                                children: [
                                  const Text(
                                    'Total Kas Tunai Belum Disetorkan',
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: Colors.black54,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    AppFormatters.formatRupiah(
                                      rekapData['total_uang'] ?? 0,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF059669),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Chip(
                                    backgroundColor: Colors.green.shade50,
                                    label: Text(
                                      '$jumlahTransaksi Transaksi Tunai',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green.shade800,
                                      ),
                                    ),
                                  ),
                                  if (jumlahTransaksi > 0) ...[
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton(
                                        onPressed:
                                            isSubmitting
                                                ? null
                                                : _confirmAndSubmitSetoran,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(
                                            0xFF059669,
                                          ),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 14,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                        child:
                                            isSubmitting
                                                ? const SizedBox(
                                                  width: 20,
                                                  height: 20,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: Colors.white,
                                                      ),
                                                )
                                                : const Text(
                                                  'Submit Setoran ke Bendahara',
                                                  style: TextStyle(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            'Rincian Pembayaran Belum Disetor',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (rincian.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 28),
                              child: Center(
                                child: Text(
                                  'Semua penerimaan kas tunai sudah disetorkan.',
                                  style: TextStyle(color: Colors.grey),
                                ),
                              ),
                            )
                          else
                            ...rincian.map((item) {
                              final map = item as Map<String, dynamic>;
                              final waktu =
                                  map['waktu_bayar']?.toString() ?? '';
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xFFECFDF5),
                                    child: Icon(
                                      map['status_sync'] == true
                                          ? Icons.cloud_done_outlined
                                          : Icons.payments_outlined,
                                      color: const Color(0xFF059669),
                                      size: 20,
                                    ),
                                  ),
                                  title: Text(
                                    map['nama_warga']?.toString() ??
                                        map['nomor_pembayaran']?.toString() ??
                                        '-',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${map['nomor_tagihan'] ?? '-'} • ${waktu.length >= 16 ? waktu.substring(0, 16).replaceAll('T', ' ') : waktu}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: Text(
                                    AppFormatters.formatRupiah(
                                      map['nominal_bayar'] ?? 0,
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF059669),
                                    ),
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                    ),

                    // TAB 2: RIWAYAT SETORAN
                    RefreshIndicator(
                      onRefresh: fetchRekap,
                      child:
                          riwayat.isEmpty
                              ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(32),
                                children: const [
                                  SizedBox(height: 60),
                                  Icon(
                                    Icons.receipt_long_outlined,
                                    size: 54,
                                    color: Color(0xFF94A3B8),
                                  ),
                                  SizedBox(height: 12),
                                  Text(
                                    'Belum Ada Riwayat Setoran',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF334155),
                                    ),
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'Pengajuan setoran kas tunai ke Bendahara akan tercatat di sini beserta status verifikasinya.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              )
                              : ListView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(16),
                                itemCount: riwayat.length,
                                itemBuilder: (context, index) {
                                  final map =
                                      riwayat[index] as Map<String, dynamic>;
                                  final status =
                                      (map['status_setoran'] ?? '').toString();
                                  final color =
                                      status == 'diterima'
                                          ? const Color(0xFF059669)
                                          : status == 'ditolak'
                                          ? const Color(0xFFDC2626)
                                          : const Color(0xFFD97706);
                                  return Card(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  map['nomor_setoran']
                                                          ?.toString() ??
                                                      '-',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 14,
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 4,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: color.withValues(
                                                    alpha: 0.12,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  status.toUpperCase(),
                                                  style: TextStyle(
                                                    color: color,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '${map['tanggal_setor'] ?? '-'} • ${AppFormatters.formatRupiah(map['total_setoran'] ?? 0)}',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                          if (map['catatan'] != null &&
                                              map['catatan']
                                                  .toString()
                                                  .isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            Text(
                                              'Catatan Bendahara: ${map['catatan']}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: color,
                                              ),
                                            ),
                                          ],
                                          if (status == 'ditolak') ...[
                                            const SizedBox(height: 6),
                                            const Text(
                                              'Transaksi dari setoran ini telah dikembalikan ke tab Belum Disetor untuk diajukan ulang.',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: Color(0xFF64748B),
                                                fontStyle: FontStyle.italic,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                    ),
                  ],
                ),
      ),
    );
  }
}
