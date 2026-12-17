import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:retribusikudusapp/core/api_client.dart';
import 'package:retribusikudusapp/screens/auth/register_screen.dart';
import 'package:retribusikudusapp/screens/warga/pengajuan_screen.dart';
import 'package:retribusikudusapp/utils/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ApiClient URL & Error Classification Tests', () {
    test(
      'resolveStorageUrl builds clean /storage/ URL without /mobile prefix',
      () {
        final resolved = ApiClient.resolveStorageUrl(
          'pengambilan_bukti/foto1.jpg',
        );
        expect(resolved, isNotNull);
        expect(resolved, isNot(contains('/mobile/storage')));
        expect(resolved, endsWith('/storage/pengambilan_bukti/foto1.jpg'));

        final alreadyFull = ApiClient.resolveStorageUrl(
          'https://example.com/a.jpg',
        );
        expect(alreadyFull, 'https://example.com/a.jpg');

        expect(ApiClient.resolveStorageUrl(null), isNull);
        expect(ApiClient.resolveStorageUrl('   '), isNull);
      },
    );

    test(
      'isNetworkException distinguishes network errors from logic/server errors',
      () {
        expect(
          ApiClient.isNetworkException(const SocketException('No route')),
          isTrue,
        );
        expect(
          ApiClient.isNetworkException(TimeoutException('timeout')),
          isTrue,
        );
        expect(
          ApiClient.isNetworkException(http.ClientException('reset')),
          isTrue,
        );

        expect(
          ApiClient.isNetworkException(const FormatException('bad json')),
          isFalse,
        );
        expect(ApiClient.isNetworkException(StateError('invalid')), isFalse);
      },
    );
  });

  group('Offline Sync Exponential Backoff Tests', () {
    test('computeNextRetry applies exponential backoff capped at 1 hour', () {
      final base = DateTime(2026, 9, 1, 10, 0, 0);
      expect(
        DatabaseHelper.computeNextRetry(1, now: base),
        base.add(const Duration(seconds: 60)),
      );
      expect(
        DatabaseHelper.computeNextRetry(2, now: base),
        base.add(const Duration(seconds: 120)),
      );
      expect(
        DatabaseHelper.computeNextRetry(3, now: base),
        base.add(const Duration(seconds: 240)),
      );
      expect(
        DatabaseHelper.computeNextRetry(10, now: base),
        base.add(const Duration(seconds: 3600)),
      );
    });
  });

  group('Form Alignment Widget Tests', () {
    testWidgets('RegisterScreen marks no_hp as required', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: RegisterScreen()));
      expect(find.text('Nomor WhatsApp / HP'), findsOneWidget);
      // Verify required asterisk is rendered for all 5 fields (Nama, Username, Email, Password, No HP)
      expect(find.text(' *'), findsNWidgets(5));
    });

    testWidgets('PengajuanScreen does not render removed NPWP or NIB fields', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'nama': 'Budi'});
      await tester.pumpWidget(const MaterialApp(home: PengajuanScreen()));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.textContaining('NPWP'), findsNothing);
      expect(find.textContaining('NIB'), findsNothing);
    });
  });
}
