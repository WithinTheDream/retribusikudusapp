import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retribusikudusapp/screens/profile/help_center_page.dart';
import 'package:retribusikudusapp/screens/warga/pengajuan_screen.dart';
import 'package:retribusikudusapp/services/fcm_service.dart';

void main() {
  group('HelpCenterConfig parsing (Dynamic Help Center)', () {
    test('parses configured server values without dummy fallback', () {
      final cfg = HelpCenterConfig.fromJson({
        'nama_instansi': 'Dinas PKPLH Kudus',
        'kontak_wa': '6281234567890',
        'kontak_email': 'resmi@kuduskab.go.id',
        'alamat_kantor': 'Jl. Sunan Muria No. 1',
        'jam_operasional': 'Senin - Jumat 08:00 - 15:30 WIB',
      });

      expect(cfg.loadedFromServer, isTrue);
      expect(cfg.namaInstansi, 'Dinas PKPLH Kudus');
      expect(cfg.kontakWa, '6281234567890');
      expect(cfg.kontakEmail, 'resmi@kuduskab.go.id');
    });

    test('keeps unconfigured kontak_wa and kontak_email as null (no dummy)', () {
      final cfg = HelpCenterConfig.fromJson({
        'nama_instansi': 'Dinas PKPLH Kudus',
        'kontak_wa': null,
        'kontak_email': '',
        'alamat_kantor': 'Jl. Sunan Muria No. 1',
        'jam_operasional': 'Senin - Jumat',
      });

      expect(cfg.kontakWa, isNull);
      expect(cfg.kontakEmail, isNull);
    });
  });

  group('FcmService deduplication', () {
    test('prevents duplicate foreground notification for same messageId', () {
      FcmService.clearProcessedMessages();

      expect(FcmService.markMessageProcessed('msg-001'), isTrue);
      expect(FcmService.markMessageProcessed('msg-001'), isFalse);
      expect(FcmService.markMessageProcessed('msg-002'), isTrue);
    });
  });

  group('PengajuanScreen resubmit mode', () {
    testWidgets('accepts existingPengajuan without NPWP/NIB fields', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PengajuanScreen(
            existingPengajuan: {
              'id': 99,
              'nik': '3319010101900001',
              'nama_lengkap': 'Warga Revisi',
              'no_hp': '081234567890',
              'alamat': 'Jl. Kudus No. 1',
              'rt': '001',
              'rw': '002',
              'catatan_admin': 'Foto KTP kurang jelas',
            },
          ),
        ),
      );

      expect(find.text('Perbaiki & Ajukan Ulang'), findsOneWidget);
      expect(find.textContaining('NPWP'), findsNothing);
      expect(find.textContaining('NIB'), findsNothing);
    });
  });
}
