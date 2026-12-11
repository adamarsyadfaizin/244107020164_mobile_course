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
