import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:retribusikudusapp/utils/rute_helper.dart';

void main() {
  group('RuteHelper — Status & Priority Parsing', () {
    test('extractWargaStatus parses top-level 4-level status and legacy nested fallback', () {
      expect(RuteHelper.extractWargaStatus({'status': 'terlambat'}), 'terlambat');
      expect(RuteHelper.extractWargaStatus({'status': 'belum_pernah'}), 'belum_pernah');
      expect(RuteHelper.extractWargaStatus({'status': 'menunggu'}), 'menunggu');
      expect(RuteHelper.extractWargaStatus({'status': 'sudah_diambil'}), 'sudah_diambil');

      // Backward compatibility with nested status_pengambilan
      expect(
        RuteHelper.extractWargaStatus({
          'status_pengambilan': {'status': 'waktunya_ambil'},
        }),
        'menunggu',
      );
      expect(
        RuteHelper.extractWargaStatus({
          'status_pengambilan': {'status': 'belum_diambil'},
        }),
        'belum_pernah',
      );
      expect(
        RuteHelper.extractWargaStatus({'sudah_diambil_hari_ini': true}),
        'sudah_diambil',
      );
    });

    test('sortWargaByPriority orders terlambat -> belum_pernah -> menunggu -> sudah_diambil', () {
      final unsorted = <Map<String, dynamic>>[
        {'id': 1, 'nama_lengkap': 'Dian', 'status': 'sudah_diambil'},
        {'id': 2, 'nama_lengkap': 'Citra', 'status': 'menunggu'},
        {'id': 3, 'nama_lengkap': 'Budi', 'status': 'belum_pernah'},
        {'id': 4, 'nama_lengkap': 'Andi', 'status': 'terlambat'},
      ];

      final sorted = RuteHelper.sortWargaByPriority(unsorted);
      expect(
        sorted.map((e) => e['status']).toList(),
        ['terlambat', 'belum_pernah', 'menunggu', 'sudah_diambil'],
      );
    });

    test('sortTpsZones prioritizes TPS with pending & late citizens first', () {
      final zones = <Map<String, dynamic>>[
        {'nama_tps': 'TPS A', 'total_warga': 5, 'warga_selesai': 5, 'warga_belum': 0, 'warga_terlambat': 0},
        {'nama_tps': 'TPS B', 'total_warga': 5, 'warga_selesai': 3, 'warga_belum': 2, 'warga_terlambat': 0},
        {'nama_tps': 'TPS C', 'total_warga': 5, 'warga_selesai': 2, 'warga_belum': 3, 'warga_terlambat': 2},
      ];

      final sorted = RuteHelper.sortTpsZones(zones);
      expect(sorted.map((e) => e['nama_tps']).toList(), ['TPS C', 'TPS B', 'TPS A']);
      expect(RuteHelper.isTpsZoneCompleted(zones[0]), isTrue);
      expect(RuteHelper.hasPendingWarga(zones[2]), isTrue);
    });
  });

  group('RuteHelper — Coordinates & Multi-Stop Google Maps Chunking', () {
    test('extractLatLng handles valid, legacy, zero, and missing coordinates safely', () {
      expect(RuteHelper.extractLatLng({'latitude': -6.785, 'longitude': 110.858}), const LatLng(-6.785, 110.858));
      expect(RuteHelper.extractLatLng({'lat': '-6.785', 'lokasi_long': '110.858'}), const LatLng(-6.785, 110.858));
      expect(RuteHelper.extractLatLng({'latitude': 0, 'longitude': 0}), isNull);
      expect(RuteHelper.extractLatLng({'latitude': null, 'longitude': 110.8}), isNull);
    });

    test('buildMultiStopChunks splits 20 stops into 3 chained batches without dropping any stop', () {
      final tpsOrigin = const LatLng(-6.7850, 110.8580);
      final stops = List.generate(
        20,
        (i) => LatLng(-6.7860 - (i * 0.001), 110.8590 + (i * 0.001)),
      );

      final chunks = RuteHelper.buildMultiStopChunks(stops, origin: tpsOrigin);
      expect(chunks.length, 3);

      // Batch 1: 1..9 (origin = TPS)
      expect(chunks[0].startIndex, 1);
      expect(chunks[0].endIndex, 9);
      expect(chunks[0].stops.length, 9);
      expect(chunks[0].origin, tpsOrigin);

      // Batch 2: 10..18 (origin = last stop of batch 1)
      expect(chunks[1].startIndex, 10);
      expect(chunks[1].endIndex, 18);
      expect(chunks[1].stops.length, 9);
      expect(chunks[1].origin, stops[8]);

      // Batch 3: 19..20 (origin = last stop of batch 2)
      expect(chunks[2].startIndex, 19);
      expect(chunks[2].endIndex, 20);
      expect(chunks[2].stops.length, 2);
      expect(chunks[2].origin, stops[17]);

      // Total stops across all chunks == 20 (zero dropped!)
      final totalCovered = chunks.fold<int>(0, (sum, c) => sum + c.stops.length);
      expect(totalCovered, 20);
      expect(chunks[0].googleMapsUri.toString(), contains('waypoints='));
      expect(chunks[0].googleMapsUri.toString(), contains('origin=-6.785,110.858'));
    });
  });

  group('RuteHelper — Manual Warga Search Selector', () {
    test('filterManualWarga filters by name, code, address, desa, and QR code', () {
      final list = <Map<String, dynamic>>[
        {'nama_lengkap': 'Budi Santoso', 'kode': 'WR-001', 'alamat': 'Jl. Muria', 'desa': 'Dersalam', 'qr_code': 'WRQR-001'},
        {'nama_lengkap': 'Siti Aminah', 'kode': 'WR-002', 'alamat': 'Jl. Lingkar', 'desa': 'Karangbener', 'qr_code': 'WRQR-002'},
      ];

      expect(RuteHelper.filterManualWarga(list, '').length, 2);
      expect(RuteHelper.filterManualWarga(list, 'karangbener').single['kode'], 'WR-002');
      expect(RuteHelper.filterManualWarga(list, 'WR-001').single['nama_lengkap'], 'Budi Santoso');
      expect(RuteHelper.filterManualWarga(list, 'tidak-ada'), isEmpty);
    });
  });
}
