import 'package:latlong2/latlong.dart';

class RouteNavigationChunk {
  final int batchNumber;
  final int startIndex;
  final int endIndex;
  final LatLng? origin;
  final List<LatLng> stops;
  final Uri googleMapsUri;

  const RouteNavigationChunk({
    required this.batchNumber,
    required this.startIndex,
    required this.endIndex,
    required this.origin,
    required this.stops,
    required this.googleMapsUri,
  });
}

class RuteHelper {
  static const int maxGoogleMapsStopsPerUrl = 9;

  static double? parseCoord(dynamic val) {
    if (val == null) return null;
    final parsed = double.tryParse(val.toString().trim());
    if (parsed == null || parsed == 0.0) return null;
    return parsed;
  }

  static LatLng? extractLatLng(Map<String, dynamic>? item) {
    if (item == null) return null;
    final lat = parseCoord(item['latitude'] ?? item['lat']);
    final lng = parseCoord(item['longitude'] ?? item['lokasi_long']);
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  static int intVal(dynamic val) {
    if (val == null) return 0;
    if (val is int) return val;
    return int.tryParse(val.toString()) ?? 0;
  }

  /// Normalisasi status 4 tingkat (`terlambat`, `belum_pernah`, `menunggu`, `sudah_diambil`)
  /// dari top-level `status` maupun nested `status_pengambilan.status` (backward-compatible).
  static String extractWargaStatus(Map<String, dynamic> warga) {
    final top = warga['status']?.toString().trim().toLowerCase();
    if (top != null && top.isNotEmpty) {
      return _normalizeStatus(top);
    }

    final nested = warga['status_pengambilan'];
    if (nested is Map) {
      final nestedStatus = nested['status']?.toString().trim().toLowerCase();
      if (nestedStatus != null && nestedStatus.isNotEmpty) {
        return _normalizeStatus(nestedStatus);
      }
      if (nested['sudah_diambil'] == true ||
          nested['sudah_diambil_hari_ini'] == true) {
        return 'sudah_diambil';
      }
    }

    if (warga['sudah_diambil_hari_ini'] == true) {
      return 'sudah_diambil';
    }

    return 'belum_pernah';
  }

  static String _normalizeStatus(String raw) {
    switch (raw) {
      case 'terlambat':
        return 'terlambat';
      case 'belum_pernah':
      case 'belum_diambil':
        return 'belum_pernah';
      case 'menunggu':
      case 'waktunya_ambil':
        return 'menunggu';
      case 'sudah_diambil':
      case 'terjadwal':
        return 'sudah_diambil';
      default:
        return 'menunggu';
    }
  }

  static int priorityOfStatus(String status) {
    switch (status) {
      case 'terlambat':
        return 1;
      case 'belum_pernah':
        return 2;
      case 'menunggu':
        return 3;
      case 'sudah_diambil':
        return 4;
      default:
        return 3;
    }
  }

  static String statusLabel(String status) {
    switch (status) {
      case 'terlambat':
        return 'TERLAMBAT';
      case 'belum_pernah':
        return 'BELUM PERNAH';
      case 'menunggu':
        return 'MENUNGGU';
      case 'sudah_diambil':
        return 'SUDAH DIAMBIL';
      default:
        return 'MENUNGGU';
    }
  }

  static bool needsPickup(Map<String, dynamic> warga) {
    return extractWargaStatus(warga) != 'sudah_diambil';
  }

  /// Urutkan daftar warga berdasarkan prioritas siklus (`terlambat -> belum_pernah -> menunggu -> sudah_diambil`),
  /// kemudian `urutan_kunjungan` dari backend (jika ada), lalu jarak, lalu nama.
  static List<Map<String, dynamic>> sortWargaByPriority(
    List<Map<String, dynamic>> list,
  ) {
    final copy = List<Map<String, dynamic>>.from(list);
    copy.sort((a, b) {
      final aPrio = intVal(a['prioritas']) > 0
          ? intVal(a['prioritas'])
          : priorityOfStatus(extractWargaStatus(a));
      final bPrio = intVal(b['prioritas']) > 0
          ? intVal(b['prioritas'])
          : priorityOfStatus(extractWargaStatus(b));
      if (aPrio != bPrio) return aPrio.compareTo(bPrio);

      final aOrder = intVal(a['urutan_kunjungan']);
      final bOrder = intVal(b['urutan_kunjungan']);
      if (aOrder > 0 && bOrder > 0 && aOrder != bOrder) {
        return aOrder.compareTo(bOrder);
      }

      final aDist = double.tryParse((a['jarak_km'] ?? '').toString());
      final bDist = double.tryParse((b['jarak_km'] ?? '').toString());
      if (aDist != null && bDist != null && aDist != bDist) {
        return aDist.compareTo(bDist);
      }

      final aName = (a['nama_lengkap'] ?? '').toString().toLowerCase();
      final bName = (b['nama_lengkap'] ?? '').toString().toLowerCase();
      return aName.compareTo(bName);
    });
    return copy;
  }

  /// Urutkan zona TPS: TPS dengan warga belum diambil diprioritaskan di atas,
  /// lalu warga terlambat terbanyak, lalu alfabet nama TPS.
  static List<Map<String, dynamic>> sortTpsZones(
    List<Map<String, dynamic>> list,
  ) {
    final copy = List<Map<String, dynamic>>.from(list);
    copy.sort((a, b) {
      final aBelum = intVal(a['warga_belum']);
      final bBelum = intVal(b['warga_belum']);
      final aHasPending = aBelum > 0 ? 0 : 1;
      final bHasPending = bBelum > 0 ? 0 : 1;
      if (aHasPending != bHasPending) return aHasPending.compareTo(bHasPending);

      final aLate = intVal(a['warga_terlambat']);
      final bLate = intVal(b['warga_terlambat']);
      if (aLate != bLate) return bLate.compareTo(aLate);

      final aName = (a['nama_tps'] ?? '').toString().toLowerCase();
      final bName = (b['nama_tps'] ?? '').toString().toLowerCase();
      return aName.compareTo(bName);
    });
    return copy;
  }

  static bool isTpsZoneCompleted(Map<String, dynamic> tps) {
    final total = intVal(tps['total_warga'] ?? tps['jumlah_warga']);
    if (total > 0) {
      return tps['semua_warga_selesai'] == true || intVal(tps['warga_belum']) == 0;
    }
    return tps['tps_sudah_diambil_hari_ini'] == true ||
        tps['sudah_diambil_hari_ini'] == true;
  }

  static bool hasPendingWarga(Map<String, dynamic> tps) {
    final total = intVal(tps['total_warga'] ?? tps['jumlah_warga']);
    if (total > 0) {
      return intVal(tps['warga_belum']) > 0;
    }
    return !isTpsZoneCompleted(tps);
  }

  /// Membagi daftar titik kunjungan menjadi batch-batch maksimal 9 titik untuk URL Google Maps
  /// sehingga tidak ada warga yang dihilangkan saat jumlah titik > 9.
  static List<RouteNavigationChunk> buildMultiStopChunks(
    List<LatLng> orderedStops, {
    LatLng? origin,
    int maxStopsPerChunk = maxGoogleMapsStopsPerUrl,
  }) {
    if (orderedStops.isEmpty) return const [];
    final safeChunkSize = maxStopsPerChunk < 1 ? 1 : maxStopsPerChunk;
    final chunks = <RouteNavigationChunk>[];

    LatLng? currentOrigin = origin;
    int batchNo = 1;
    for (int i = 0; i < orderedStops.length; i += safeChunkSize) {
      final end = (i + safeChunkSize < orderedStops.length)
          ? i + safeChunkSize
          : orderedStops.length;
      final sub = orderedStops.sublist(i, end);
      final dest = sub.last;
      final originParam = currentOrigin != null
          ? '&origin=${currentOrigin.latitude},${currentOrigin.longitude}'
          : '';
      final waypointsParam = sub.length > 1
          ? '&waypoints=${Uri.encodeComponent(sub.sublist(0, sub.length - 1).map((p) => '${p.latitude},${p.longitude}').join('|'))}'
          : '';
      final uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1$originParam&destination=${dest.latitude},${dest.longitude}$waypointsParam&travelmode=driving',
      );

      chunks.add(
        RouteNavigationChunk(
          batchNumber: batchNo,
          startIndex: i + 1,
          endIndex: end,
          origin: currentOrigin,
          stops: sub,
          googleMapsUri: uri,
        ),
      );
      currentOrigin = dest;
      batchNo++;
    }

    return chunks;
  }

  static Uri buildSingleStopUri(LatLng point) {
    return Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${point.latitude},${point.longitude}&travelmode=driving',
    );
  }

  /// Filter pencarian untuk pemilihan warga manual (fallback jika QR rusak).
  static List<Map<String, dynamic>> filterManualWarga(
    List<Map<String, dynamic>> list,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return list;

    return list.where((item) {
      final nama = (item['nama_lengkap'] ?? '').toString().toLowerCase();
      final usaha = (item['nama_usaha'] ?? '').toString().toLowerCase();
      final kode = (item['kode'] ?? '').toString().toLowerCase();
      final alamat = (item['alamat'] ?? '').toString().toLowerCase();
      final desa = (item['desa'] ?? '').toString().toLowerCase();
      final qr = (item['qr_code'] ?? '').toString().toLowerCase();
      return nama.contains(q) ||
          usaha.contains(q) ||
          kode.contains(q) ||
          alamat.contains(q) ||
          desa.contains(q) ||
          qr.contains(q);
    }).toList();
  }
}
