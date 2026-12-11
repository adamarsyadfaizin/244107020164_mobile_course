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
/// - Build release: data hanya dikirim bila pengguna menyetujui di Pengaturan
///   (Week 15, SEC-004). Tanpa persetujuan, handler error tetap memakai
///   perilaku bawaan Flutter dan laporan yang tertunda di perangkat dihapus.
Future<Telemetry> initTelemetry() async {
  try {
    await Firebase.initializeApp();
  } catch (error) {
    _debugLog('Telemetri nonaktif: Firebase tidak terkonfigurasi ($error)');
    return const NoopTelemetry();
  }

  final crashlytics = FirebaseCrashlytics.instance;
  final analytics = FirebaseAnalytics.instance;
  if (!kReleaseMode) {
    await crashlytics.setCrashlyticsCollectionEnabled(false);
    await analytics.setAnalyticsCollectionEnabled(false);
    return const NoopTelemetry();
  }

  // Hanya metadata build. Tidak ada setUserIdentifier: laporan tidak boleh
  // bisa dikaitkan ke orang tertentu.
  await crashlytics.setCustomKey('git_sha', kGitSha);
  await crashlytics.setCustomKey('channel', kBetaBuild ? 'beta' : 'release');

  final telemetry = FirebaseTelemetry(analytics, crashlytics);
  await telemetry.setCollectionEnabled(await readTelemetryConsent());

  final defaultOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    if (telemetry.enabled) {
      crashlytics.recordFlutterFatalError(details);
    } else {
      defaultOnError?.call(details);
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    if (!telemetry.enabled) return false;
    crashlytics.recordError(error, stack, fatal: true);
    return true;
  };
  return telemetry;
}

/// `debugPrint` tetap mencetak ke logcat di build release; pesan error
/// Firebase cukup terlihat saat pengembangan (Week 15, SEC-006).
void _debugLog(String message) {
  if (kDebugMode) debugPrint(message);
}

class FirebaseTelemetry implements Telemetry {
  FirebaseTelemetry(this._analytics, this._crashlytics);

  final FirebaseAnalytics _analytics;
  final FirebaseCrashlytics _crashlytics;

  /// Mengikuti persetujuan pengguna; `false` sampai [setCollectionEnabled].
  bool enabled = false;

  @override
  Future<void> setCollectionEnabled(bool value) async {
    enabled = value;
    try {
      await _crashlytics.setCrashlyticsCollectionEnabled(value);
      await _analytics.setAnalyticsCollectionEnabled(value);
      if (!value) {
        // Laporan yang tertahan di perangkat dibuang, bukan dikirim nanti.
        await _crashlytics.deleteUnsentReports();
      }
    } catch (error) {
      _debugLog('Gagal mengubah pengumpulan telemetri: $error');
    }
  }

  @override
  Future<void> logNotesSync(NotesSyncEvent event) async {
    if (!enabled) return;
    try {
      await _analytics.logEvent(
        name: NotesSyncEvent.name,
        parameters: event.parameters,
      );
    } catch (error) {
      _debugLog('Gagal mencatat event: $error');
    }
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace stack, {
    required String reason,
  }) async {
    if (!enabled) return;
    try {
      await _crashlytics.recordError(error, stack, reason: reason);
    } catch (e) {
      _debugLog('Gagal mengirim error ke Crashlytics: $e');
    }
  }

  @override
  void crashForTest() => _crashlytics.crash();
}
