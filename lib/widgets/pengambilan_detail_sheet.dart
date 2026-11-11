import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class PengambilanDetailSheet extends StatelessWidget {
  final Map<String, dynamic> statusSiklus;
  final List<dynamic> riwayat;

  const PengambilanDetailSheet({
    super.key,
    required this.statusSiklus,
    this.riwayat = const [],
  });

  static void show(
    BuildContext context, {
    required Map<String, dynamic> statusSiklus,
    List<dynamic> riwayat = const [],
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PengambilanDetailSheet(
        statusSiklus: statusSiklus,
        riwayat: riwayat,
      ),
    );
  }

  String? _resolveImageUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    final base = ApiClient.baseUrl.replaceAll('/api', '');
    final cleanPath = raw.startsWith('/') ? raw.substring(1) : raw;
    return '$base/storage/$cleanPath';
  }

  @override
  Widget build(BuildContext context) {
    final status = statusSiklus['status']?.toString() ?? 'menunggu';
    final label = statusSiklus['label']?.toString() ?? 'Status Pengangkutan';
    final pesan = statusSiklus['pesan']?.toString() ?? '';
    final terakhirDiambilTeks = statusSiklus['terakhir_diambil_teks']?.toString();
    final jadwalBerikutnyaTeks = statusSiklus['jadwal_berikutnya_teks']?.toString();
    final sisaHari = (statusSiklus['sisa_hari'] ?? 0) as int;
    final sisaMenit = (statusSiklus['sisa_menit'] ?? 0) as int;
    final progres = ((statusSiklus['progres_persen'] ?? 0) as num).toDouble();

    final Map<String, dynamic>? pengambilanTerakhir =
        statusSiklus['pengambilan_terakhir'] as Map<String, dynamic>?;

    final String? fotoBuktiPath = pengambilanTerakhir?['foto_bukti']?.toString();
    final String? fotoUrl = _resolveImageUrl(fotoBuktiPath);
    final String namaPetugas =
        pengambilanTerakhir?['nama_petugas']?.toString() ?? 'Petugas PKPLH Kudus';
    final String? volumeSampah = pengambilanTerakhir?['volume_sampah']?.toString();
    final String? catatan = pengambilanTerakhir?['catatan']?.toString();
    final String? metodeVerifikasi =
        pengambilanTerakhir?['metode_verifikasi']?.toString();

    Color primaryColor = const Color(0xFF059669);
    Color bgColor = const Color(0xFFECFDF5);
    Color borderColor = const Color(0xFFA7F3D0);
    IconData statusIcon = Icons.check_circle_rounded;

    if (status == 'terlambat') {
      primaryColor = const Color(0xFFDC2626);
      bgColor = const Color(0xFFFEF2F2);
      borderColor = const Color(0xFFFECACA);
      statusIcon = Icons.warning_amber_rounded;
    } else if (status == 'menunggu') {
      primaryColor = const Color(0xFFD97706);
      bgColor = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFFDE68A);
      statusIcon = Icons.schedule_rounded;
    }

    final sisaWaktuTeks = sisaHari > 0 ? '$sisaHari hari lagi' : '$sisaMenit menit lagi';

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Header Title
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.local_shipping_outlined, color: Color(0xFF0F766E), size: 24),
                    SizedBox(width: 8),
                    Text(
                      'Detail Pengangkutan Sampah',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),
          const Divider(color: Color(0xFFF1F5F9), height: 24),

          // Scrollable Body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Status Banner Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderColor, width: 1.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: primaryColor,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(statusIcon, color: Colors.white, size: 18),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: primaryColor,
                                    ),
                                  ),
                                  if (terakhirDiambilTeks != null)
                                    Text(
                                      'Diambil: $terakhirDiambilTeks',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: primaryColor.withValues(alpha: 0.85),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          pesan,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: primaryColor.withValues(alpha: 0.9),
                            height: 1.4,
                          ),
                        ),
                        if (status == 'sudah_diambil') ...[
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: (progres / 100).clamp(0.0, 1.0),
                              minHeight: 7,
                              backgroundColor: primaryColor.withValues(alpha: 0.15),
                              valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Jadwal berikutnya: ${jadwalBerikutnyaTeks ?? '-'}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: primaryColor.withValues(alpha: 0.85),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                sisaWaktuTeks,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: primaryColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Detail Informasi Pengambilan
                  const Text(
                    'Informasi Pengambilan',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 10),

                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      children: [
                        _buildInfoRow(
                          icon: Icons.person_rounded,
                          label: 'Petugas Lapangan',
                          value: namaPetugas,
                        ),
                        const Divider(height: 18, color: Color(0xFFE2E8F0)),
                        _buildInfoRow(
                          icon: Icons.access_time_rounded,
                          label: 'Waktu Pengambilan',
                          value: terakhirDiambilTeks ?? 'Belum ada data',
                        ),
                        if (volumeSampah != null && volumeSampah.isNotEmpty) ...[
                          const Divider(height: 18, color: Color(0xFFE2E8F0)),
                          _buildInfoRow(
                            icon: Icons.delete_outline_rounded,
                            label: 'Volume Sampah',
                            value: volumeSampah,
                          ),
                        ],
                        if (metodeVerifikasi != null && metodeVerifikasi.isNotEmpty) ...[
                          const Divider(height: 18, color: Color(0xFFE2E8F0)),
                          _buildInfoRow(
                            icon: Icons.verified_outlined,
                            label: 'Metode Verifikasi',
                            value: metodeVerifikasi.toUpperCase() == 'QR_SCAN'
                                ? 'Scan QR Stiker Rumah'
                                : 'Pencatatan Rute Petugas',
                          ),
                        ],
                        if (catatan != null && catatan.isNotEmpty) ...[
                          const Divider(height: 18, color: Color(0xFFE2E8F0)),
                          _buildInfoRow(
                            icon: Icons.notes_rounded,
                            label: 'Catatan Petugas',
                            value: catatan,
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Foto Bukti Pengambilan
                  const Text(
                    'Foto Bukti Lapangan',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 10),

                  if (fotoUrl != null)
                    GestureDetector(
                      onTap: () => _showFullImageModal(context, fotoUrl),
                      child: Container(
                        height: 190,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.network(
                                fotoUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (ctx, err, stack) => Container(
                                  color: const Color(0xFFF1F5F9),
                                  child: const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.broken_image_rounded, size: 40, color: Color(0xFF94A3B8)),
                                      SizedBox(height: 8),
                                      Text(
                                        'Gagal memuat foto bukti',
                                        style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                      ),
                                    ],
                                  ),
                                ),
                                loadingBuilder: (ctx, child, progress) {
                                  if (progress == null) return child;
                                  return const Center(
                                    child: CircularProgressIndicator(color: Color(0xFF059669)),
                                  );
                                },
                              ),
                              Positioned(
                                right: 12,
                                bottom: 12,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.7),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.zoom_in_rounded, color: Colors.white, size: 16),
                                      SizedBox(width: 4),
                                      Text(
                                        'Perbesar',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.photo_camera_outlined, size: 36, color: Color(0xFF94A3B8)),
                          SizedBox(height: 8),
                          Text(
                            'Foto bukti pengambilan belum tersedia',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Pengambilan tercatat melalui verifikasi sistem rute berkala.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                          ),
                        ],
                      ),
                    ),

                  // Mini Timeline Riwayat jika ada
                  if (riwayat.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text(
                      'Riwayat Pengambilan Sebelumnya',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: riwayat.length > 5 ? 5 : riwayat.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final item = riwayat[idx];
                        final tgl = item['tanggal_ambil'] ?? '-';
                        final jam = item['jam_ambil'] ?? '';
                        final petugas = item['nama_petugas'] ?? 'Petugas Lapangan';
                        final vol = item['volume_sampah'] ?? '';

                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFECFDF5),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  color: Color(0xFF059669),
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$tgl ${jam.isNotEmpty ? '• $jam WIB' : ''}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    Text(
                                      'Petugas: $petugas ${vol.isNotEmpty ? '($vol)' : ''}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: const Color(0xFF0F766E)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showFullImageModal(BuildContext context, String imageUrl) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: InteractiveViewer(
                child: Image.network(imageUrl, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: CircleAvatar(
                backgroundColor: Colors.black.withValues(alpha: 0.6),
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
