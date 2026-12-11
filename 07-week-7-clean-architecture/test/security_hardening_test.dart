// Week 15: test untuk hardening keamanan (lihat
// 15-week-15-secure-mobile-development/docs/security-review.md).
//
// - SEC-001/002: konfigurasi Android (backup, ekstraksi data, network
//   security config) diperiksa sebagai teks, supaya regresi di manifest
//   langsung gagal di CI tanpa perlu emulator.
// - SEC-002: Dio menolak http:// sebelum adapter (jaringan) dipanggil.
// - SEC-003: menghapus API key juga menghapus cache jawaban AI.
// - SEC-004: telemetri opt-in, default mati.
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:week5_offline_notes/core/network/https_only.dart';
import 'package:week5_offline_notes/core/telemetry/telemetry.dart';
import 'package:week5_offline_notes/features/assistant/data/repositories/gemini_ai_repository.dart';
import 'package:week5_offline_notes/features/assistant/domain/entities/ai_prompt.dart';
import 'package:week5_offline_notes/features/assistant/presentation/providers/assistant_providers.dart';
import 'package:week5_offline_notes/features/settings/presentation/pages/settings_page.dart';

import 'fakes/fake_assistant.dart';

/// Adapter yang mencatat apakah request benar-benar sampai ke "jaringan".
class _RecordingAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString('ok', 200);
  }

  @override
  void close({bool force = false}) {}
}

class _ConsentTelemetry implements Telemetry {
  final collection = <bool>[];

  @override
  Future<void> setCollectionEnabled(bool enabled) async =>
      collection.add(enabled);

  @override
  Future<void> logNotesSync(NotesSyncEvent event) async {}

  @override
  Future<void> recordError(
    Object error,
    StackTrace stack, {
    required String reason,
  }) async {}

  @override
  void crashForTest() {}
}

String _read(String path) => File(path).readAsStringSync();

void main() {
  group('SEC-001/002: konfigurasi Android', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');

    test('backup dan ekstraksi data dimatikan', () {
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, contains('android:fullBackupContent="false"'));
      expect(
        manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );
      final rules = _read(
        'android/app/src/main/res/xml/data_extraction_rules.xml',
      );
      for (final section in ['cloud-backup', 'device-transfer']) {
        final body = RegExp(
          '<$section>(.*?)</$section>',
          dotAll: true,
        ).firstMatch(rules)!.group(1)!;
        for (final domain in ['root', 'file', 'database', 'sharedpref']) {
          expect(
            body,
            contains('<exclude domain="$domain" />'),
            reason: '$section harus mengecualikan $domain',
          );
        }
        expect(body, isNot(contains('<include')));
      }
    });

    test('hanya HTTPS dan hanya CA sistem', () {
      expect(
        manifest,
        contains(
          'android:networkSecurityConfig="@xml/network_security_config"',
        ),
      );
      expect(manifest, isNot(contains('usesCleartextTraffic="true"')));
      final config = _read(
        'android/app/src/main/res/xml/network_security_config.xml',
      );
      expect(config, contains('cleartextTrafficPermitted="false"'));
      expect(config, isNot(contains('cleartextTrafficPermitted="true"')));
      expect(config, isNot(contains('src="user"')));
    });

    test('manifest release tidak menyalakan debuggable', () {
      expect(manifest, isNot(contains('android:debuggable')));
    });
  });

  group('SEC-002: Dio hanya HTTPS', () {
    test('http:// ditolak sebelum menyentuh jaringan', () async {
      final adapter = _RecordingAdapter();
      final dio = withHttpsOnly(Dio()..httpClientAdapter = adapter);
      await expectLater(
        dio.get<void>('http://example.com/data?q=rahasia'),
        throwsA(
          isA<DioException>()
              .having((e) => e.error, 'error', isA<InsecureSchemeException>())
              .having((e) => e.message, 'message', isNot(contains('rahasia'))),
        ),
      );
      expect(adapter.requests, isEmpty);
    });

    test('https:// tetap jalan (regresi)', () async {
      final adapter = _RecordingAdapter();
      final dio = withHttpsOnly(Dio()..httpClientAdapter = adapter);
      final response = await dio.get<String>('https://example.com/');
      expect(response.statusCode, 200);
      expect(adapter.requests, hasLength(1));
    });

    test('withHttpsOnly hanya memasang satu interceptor', () {
      final dio = withHttpsOnly(withHttpsOnly(Dio()));
      expect(dio.interceptors.whereType<HttpsOnlyInterceptor>(), hasLength(1));
    });

    test('Gemini: base URL http tidak mengirim API key ke jaringan', () async {
      final adapter = _RecordingAdapter();
      final repo = GeminiAiRepository(
        FakeApiKeyRepository('TESTKEY-palsu-0000'),
        dio: Dio(BaseOptions(baseUrl: 'http://example.com'))
          ..httpClientAdapter = adapter,
      );
      await expectLater(
        repo.streamReply(const AiPrompt(system: 's', messages: [])),
        emitsError(anything),
      );
      expect(adapter.requests, isEmpty);
    });
  });

  group('SEC-003: hapus API key menghapus cache jawaban', () {
    test('delete() mengosongkan key dan cache', () async {
      final keys = FakeApiKeyRepository('TESTKEY-palsu-0000');
      final usage = FakeUsageRepository()..cache['k'] = 'jawaban lama';
      final container = ProviderContainer(
        overrides: [
          apiKeyRepositoryProvider.overrideWithValue(keys),
          assistantUsageRepositoryProvider.overrideWithValue(usage),
        ],
      );
      addTearDown(container.dispose);

      expect(await container.read(apiKeyStatusProvider.future), isTrue);
      await container.read(apiKeyStatusProvider.notifier).delete();

      expect(keys.value, isNull);
      expect(usage.cache, isEmpty);
      expect(await container.read(apiKeyStatusProvider.future), isFalse);
    });

    test('menyimpan key baru tidak menghapus cache (regresi)', () async {
      final usage = FakeUsageRepository()..cache['k'] = 'jawaban';
      final container = ProviderContainer(
        overrides: [
          apiKeyRepositoryProvider.overrideWithValue(FakeApiKeyRepository()),
          assistantUsageRepositoryProvider.overrideWithValue(usage),
        ],
      );
      addTearDown(container.dispose);

      await container.read(apiKeyStatusProvider.notifier).save('baru');
      expect(usage.cache, {'k': 'jawaban'});
    });
  });

  group('SEC-004: telemetri opt-in', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('default: tidak ada persetujuan', () async {
      expect(await readTelemetryConsent(), isFalse);
    });

    test('nyalakan lalu matikan: disimpan dan diteruskan ke SDK', () async {
      final telemetry = _ConsentTelemetry();
      final container = ProviderContainer(
        overrides: [telemetryProvider.overrideWithValue(telemetry)],
      );
      addTearDown(container.dispose);

      expect(await container.read(telemetryConsentProvider.future), isFalse);
      await container.read(telemetryConsentProvider.notifier).set(true);
      expect(await readTelemetryConsent(), isTrue);
      await container.read(telemetryConsentProvider.notifier).set(false);
      expect(await readTelemetryConsent(), isFalse);
      expect(telemetry.collection, [true, false]);
    });

    testWidgets('Pengaturan: switch mati secara default, tap = setuju', (
      tester,
    ) async {
      final telemetry = _ConsentTelemetry();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [telemetryProvider.overrideWithValue(telemetry)],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      final tile = find.byKey(const Key('telemetry-consent'));
      expect(tester.widget<SwitchListTile>(tile).value, isFalse);
      expect(telemetry.collection, isEmpty);

      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(tile).value, isTrue);
      expect(telemetry.collection, [true]);
    });
  });
}
