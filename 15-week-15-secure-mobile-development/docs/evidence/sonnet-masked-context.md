# Potongan kode (disamarkan) - aplikasi Flutter catatan offline + asisten AI

## lib/features/assistant/data/repositories/secure_api_key_repository.dart
```
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/repositories/api_key_repository.dart';

/// API key disimpan terenkripsi (Android Keystore / iOS Keychain), tidak
/// pernah di source code atau SharedPreferences.
class SecureApiKeyRepository implements ApiKeyRepository {
  SecureApiKeyRepository([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'gemini_api_key';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> save(String key) => _storage.write(key: _key, value: key.trim());

  @override
  Future<void> delete() => _storage.delete(key: _key);
}
```

## lib/features/assistant/data/repositories/gemini_ai_repository.dart
```
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/failures.dart';
import '../../domain/entities/ai_prompt.dart';
import '../../domain/repositories/ai_repository.dart';
import '../../domain/repositories/api_key_repository.dart';
import '../gemini/gemini_api.dart';

class GeminiAiRepository implements AiRepository {
  GeminiAiRepository(this._keys, {Dio? dio, this.model = geminiModel})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: geminiBaseUrl,
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 30),
            ),
          );

  final ApiKeyRepository _keys;
  final Dio _dio;
  final String model;

  /// Membatalkan langganan stream (tombol Hentikan) langsung memutus request
  /// HTTP lewat [CancelToken], sehingga token tidak terus ditagih.
  @override
  Stream<String> streamReply(AiPrompt prompt) {
    final cancel = CancelToken();
    late final StreamController<String> controller;
    controller = StreamController<String>(
      onListen: () async {
        try {
          await for (final text in _request(prompt, cancel)) {
            controller.add(text);
          }
        } on Object catch (error) {
          if (!cancel.isCancelled) controller.addError(error);
        } finally {
          await controller.close();
        }
      },
      onCancel: () => cancel.cancel('Dihentikan pengguna'),
    );
    return controller.stream;
  }

  Stream<String> _request(AiPrompt prompt, CancelToken cancel) async* {
    final key = (await _keys.read())?.trim();
    if (key == null || key.isEmpty) throw const MissingApiKeyFailure();
    try {
      final response = await _dio.post<ResponseBody>(
        '/v1beta/models/$model:streamGenerateContent',
        queryParameters: {'alt': 'sse'},
        data: geminiRequestBody(prompt),
        cancelToken: cancel,
        options: Options(
          responseType: ResponseType.stream,
          // Key lewat header, bukan `?key=` (URL mudah tercatat di log).
          headers: {'x-goog-api-key': key},
        ),
      );
      final lines = response.data!.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      yield* parseGeminiSse(lines);
    } on DioException catch (e) {
      throw switch (e.type) {
        DioExceptionType.connectionError ||
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout => const NetworkFailure(
          'Tidak ada koneksi ke layanan AI. Periksa internet Anda.',
        ),
        _ => geminiStatusFailure(e.response?.statusCode),
      };
    }
  }
}
```

## lib/features/assistant/data/repositories/prefs_assistant_usage_repository.dart
```
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/repositories/assistant_usage_repository.dart';

/// Hitungan harian dan cache jawaban (maks [maxCacheEntries], FIFO) di
/// SharedPreferences. Hanya jawaban yang di-cache, bukan prompt/catatan.
class PrefsAssistantUsageRepository implements AssistantUsageRepository {
  PrefsAssistantUsageRepository({DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const maxCacheEntries = 30;
  static const _dateKey = 'ai_usage_date';
  static const _countKey = 'ai_usage_count';
  static const _cacheKey = 'ai_answer_cache';
  final DateTime Function() _now;

  String get _today => _now().toIso8601String().substring(0, 10);

  @override
  Future<int> countToday() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_dateKey) != _today) return 0;
    return prefs.getInt(_countKey) ?? 0;
  }

  @override
  Future<void> recordRequest() async {
    final prefs = await SharedPreferences.getInstance();
    final count = await countToday();
    await prefs.setString(_dateKey, _today);
    await prefs.setInt(_countKey, count + 1);
  }

  Future<Map<String, dynamic>> _cache(SharedPreferences prefs) async {
    final raw = prefs.getString(_cacheKey);
    if (raw == null) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } on Object {
      return {};
    }
  }

  @override
  Future<String?> cachedAnswer(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final value = (await _cache(prefs))[key];
    return value is String ? value : null;
  }

  @override
  Future<void> cacheAnswer(String key, String answer) async {
    final prefs = await SharedPreferences.getInstance();
    final cache = await _cache(prefs)
      ..remove(key)
      ..[key] = answer;
    while (cache.length > maxCacheEntries) {
      cache.remove(cache.keys.first);
    }
    await prefs.setString(_cacheKey, jsonEncode(cache));
  }
}
```

## lib/core/telemetry/firebase_telemetry.dart
```
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import 'telemetry.dart';

/// Menyiapkan Firebase dan mengembalikan [Telemetry] yang dipakai aplikasi.
///
/// - Tanpa `google-services.json` (plugin Gradle tidak diterapkan) inisialisasi
///   gagal, lalu aplikasi berjalan dengan [NoopTelemetry].
/// - Build debug/profile: pengumpulan data dimatikan dan handler error bawaan
///   Flutter dibiarkan, sehingga perangkat pengembang tidak mengirim data.
/// - Build release: Crashlytics + Analytics menyala, error Flutter dan error
///   asinkron dikirim sebagai fatal.
Future<Telemetry> initTelemetry() async {
  try {
    await Firebase.initializeApp();
  } catch (error) {
    debugPrint('Telemetri nonaktif: Firebase tidak terkonfigurasi ($error)');
    return const NoopTelemetry();
  }

  final crashlytics = FirebaseCrashlytics.instance;
  final analytics = FirebaseAnalytics.instance;
  await crashlytics.setCrashlyticsCollectionEnabled(kReleaseMode);
  await analytics.setAnalyticsCollectionEnabled(kReleaseMode);
  if (!kReleaseMode) return const NoopTelemetry();

  // Hanya metadata build. Tidak ada setUserIdentifier: laporan tidak boleh
  // bisa dikaitkan ke orang tertentu.
  await crashlytics.setCustomKey('git_sha', kGitSha);
  await crashlytics.setCustomKey('channel', kBetaBuild ? 'beta' : 'release');

  FlutterError.onError = crashlytics.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    crashlytics.recordError(error, stack, fatal: true);
    return true;
  };
  return FirebaseTelemetry(analytics, crashlytics);
}

class FirebaseTelemetry implements Telemetry {
  FirebaseTelemetry(this._analytics, this._crashlytics);

  final FirebaseAnalytics _analytics;
  final FirebaseCrashlytics _crashlytics;

  @override
  Future<void> logNotesSync(NotesSyncEvent event) async {
    try {
      await _analytics.logEvent(
        name: NotesSyncEvent.name,
        parameters: event.parameters,
      );
    } catch (error) {
      debugPrint('Gagal mencatat event: $error');
    }
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace stack, {
    required String reason,
  }) async {
    try {
      await _crashlytics.recordError(error, stack, reason: reason);
    } catch (e) {
      debugPrint('Gagal mengirim error ke Crashlytics: $e');
    }
  }

  @override
  void crashForTest() => _crashlytics.crash();
}
```

## android/app/src/main/AndroidManifest.xml
```
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools">
    <!-- Release juga butuh jaringan: fitur Posts (REST) dan Asisten (Gemini).
         Template Flutter hanya menaruh INTERNET di manifest debug/profile,
         sehingga APK release tanpa baris ini tidak bisa mengakses jaringan. -->
    <uses-permission android:name="android.permission.INTERNET"/>
    <!-- Week 14: firebase_analytics menambahkan izin advertising ID dan
         ad services attribution lewat manifest merge. Aplikasi ini tidak
         memakai iklan, jadi pengenal perangkat itu tidak perlu dikirim. -->
    <uses-permission android:name="com.google.android.gms.permission.AD_ID" tools:node="remove"/>
    <uses-permission android:name="android.permission.ACCESS_ADSERVICES_ATTRIBUTION" tools:node="remove"/>
    <uses-permission android:name="android.permission.ACCESS_ADSERVICES_AD_ID" tools:node="remove"/>
    <application
        android:label="notes_app"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher">
        <!-- Week 14: telemetri mati secara default. lib/core/telemetry
             menyalakannya hanya pada build release (kReleaseMode), sehingga
             build debug/profile di perangkat pengembang tidak mengirim data. -->
        <meta-data
            android:name="firebase_crashlytics_collection_enabled"
            android:value="false" />
        <meta-data
            android:name="firebase_analytics_collection_enabled"
            android:value="false" />
        <!-- Tanpa advertising ID, tanpa Android ID (SSAID), tanpa sinyal
             personalisasi iklan. -->
        <meta-data
            android:name="google_analytics_adid_collection_enabled"
            android:value="false" />
        <meta-data
            android:name="google_analytics_ssaid_collection_enabled"
            android:value="false" />
        <meta-data
            android:name="google_analytics_default_allow_ad_personalization_signals"
            android:value="false" />
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:taskAffinity=""
            android:theme="@style/LaunchTheme"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
            android:hardwareAccelerated="true"
            android:windowSoftInputMode="adjustResize">
            <!-- Specifies an Android theme to apply to this Activity as soon as
                 the Android process has started. This theme is visible to the user
                 while the Flutter UI initializes. After that, this theme continues
                 to determine the Window background behind the Flutter UI. -->
            <meta-data
              android:name="io.flutter.embedding.android.NormalTheme"
              android:resource="@style/NormalTheme"
              />
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
        <!-- Don't delete the meta-data below.
             This is used by the Flutter tool to generate GeneratedPluginRegistrant.java -->
        <meta-data
            android:name="flutterEmbedding"
            android:value="2" />
    </application>
    <!-- Required to query activities that can process text, see:
         https://developer.android.com/training/package-visibility and
         https://developer.android.com/reference/android/content/Intent#ACTION_PROCESS_TEXT.

         In particular, this is used by the Flutter engine in io.flutter.plugin.text.ProcessTextPlugin. -->
    <queries>
        <intent>
            <action android:name="android.intent.action.PROCESS_TEXT"/>
            <data android:mimeType="text/plain"/>
        </intent>
    </queries>
</manifest>
```

## android/app/build.gradle.kts (bagian android {})
```
android {
    namespace = "com.example.notes_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.notes_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            // Kandidat beta (-Pbeta=true) dipasang sebagai aplikasi terpisah
            // (.beta) sehingga tidak menimpa aplikasi dan data catatan asli.
            if (project.hasProperty("beta")) {
                applicationIdSuffix = ".beta"
            }
        }
    }
}
```

## lib/features/assistant/presentation/widgets/assistant_settings_section.dart (dialog API key)
```
class _ApiKeyDialogState extends State<_ApiKeyDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('API key Gemini'),
    content: TextField(
      controller: _controller,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      decoration: const InputDecoration(
        labelText: 'Tempel key dari Google AI Studio',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('Simpan'),
      ),
    ],
  );
}
```
