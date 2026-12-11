// Week 15: apakah kebijakan cleartext Android berlaku untuk traffic Dart?
//
// Android (targetSdk ≥ 28) menolak HTTP cleartext secara default, dan
// network security config bisa memperketatnya. Kebijakan itu dibaca oleh
// stack HTTP platform (HttpURLConnection/OkHttp, dipakai SDK Firebase).
// Dio di aplikasi ini memakai `dart:io HttpClient` yang punya stack TLS
// sendiri, jadi perlu dibuktikan di perangkat, bukan diasumsikan.
//
// Jalankan: flutter test integration_test/network_policy_test.dart -d <device>
// (butuh internet; hanya menghubungi example.com, tanpa data pengguna).
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:week5_offline_notes/core/network/https_only.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test(
    'dart:io: HTTP cleartext ke domain publik (perilaku platform)',
    () async {
      final client = HttpClient();
      addTearDown(client.close);
      Object? outcome;
      try {
        final request = await client.getUrl(Uri.parse('http://example.com/'));
        final response = await request.close();
        await response.drain<void>();
        outcome = response.statusCode;
      } on Object catch (e) {
        outcome = e;
      }
      // Dicetak supaya hasil di perangkat tercatat di laporan apa adanya.
      // ignore: avoid_print
      print('CLEARTEXT_DART_IO: $outcome');
      // Tidak ada expect: test ini mengukur perilaku, bukan menetapkannya.
    },
  );

  test('Dio aplikasi menolak URL http:// sebelum koneksi dibuat', () async {
    final dio = Dio()..interceptors.add(const HttpsOnlyInterceptor());
    await expectLater(
      dio.get<void>('http://example.com/'),
      throwsA(
        isA<DioException>().having(
          (e) => e.error,
          'error',
          isA<InsecureSchemeException>(),
        ),
      ),
    );
  });

  test('Dio aplikasi tetap bisa memakai https://', () async {
    final dio = Dio()..interceptors.add(const HttpsOnlyInterceptor());
    final response = await dio.get<String>('https://example.com/');
    expect(response.statusCode, 200);
  });
}
