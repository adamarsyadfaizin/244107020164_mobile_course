import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kandidat beta dibangun dengan `--dart-define=BETA=true`.
const bool kBetaBuild = bool.fromEnvironment('BETA');

/// Commit asal build (`--dart-define=GIT_SHA=...`), dicatat sebagai custom
/// key Crashlytics agar laporan crash bisa ditelusuri ke source.
const String kGitSha = String.fromEnvironment(
  'GIT_SHA',
  defaultValue: 'unknown',
);

/// Hasil sinkronisasi yang dicatat. Sengaja berupa enum, bukan pesan error:
/// pesan bisa memuat detail lingkungan, enum tidak.
enum NotesSyncResult { success, offline, error, busy }

/// Satu-satunya event Analytics aplikasi. Nama dan parameternya ditetapkan
/// di sini, bukan string bebas di UI, sehingga judul/isi catatan, email,
/// token, atau ID pengguna tidak mungkin ikut terkirim.
///
/// | parameter      | isi                                   |
/// | -------------- | ------------------------------------- |
/// | `result`       | `success`, `offline`, `error`, `busy` |
/// | `synced_count` | jumlah catatan yang dikirim (angka)   |
class NotesSyncEvent {
  const NotesSyncEvent(this.result, {this.syncedCount = 0});

  final NotesSyncResult result;
  final int syncedCount;

  static const name = 'notes_sync';

  Map<String, Object> get parameters => {
    'result': result.name,
    'synced_count': syncedCount,
  };
}

/// Port telemetri. Implementasi Firebase ada di `firebase_telemetry.dart`;
/// test dan build tanpa konfigurasi Firebase memakai [NoopTelemetry].
/// Implementasi tidak boleh melempar: telemetri tidak boleh mematahkan alur.
abstract interface class Telemetry {
  Future<void> logNotesSync(NotesSyncEvent event);

  /// Error non-fatal. [reason] berupa label tetap, bukan input pengguna.
  Future<void> recordError(
    Object error,
    StackTrace stack, {
    required String reason,
  });

  /// Crash native uji dari menu beta (instruksi uji resmi Crashlytics).
  void crashForTest();

  /// Menyalakan/mematikan pengiriman data sesuai persetujuan pengguna.
  /// Saat dimatikan, laporan yang belum terkirim dibuang.
  Future<void> setCollectionEnabled(bool enabled);
}

class NoopTelemetry implements Telemetry {
  const NoopTelemetry();

  @override
  Future<void> logNotesSync(NotesSyncEvent event) async {}

  @override
  Future<void> recordError(
    Object error,
    StackTrace stack, {
    required String reason,
  }) async {}

  @override
  void crashForTest() =>
      throw StateError('Telemetri nonaktif: crash uji tidak dikirim.');

  @override
  Future<void> setCollectionEnabled(bool enabled) async {}
}

/// Diganti di `main()` dengan implementasi Firebase bila tersedia.
final telemetryProvider = Provider<Telemetry>((ref) => const NoopTelemetry());

/// Menu uji beta hanya tampil di kandidat beta. Provider agar test bisa
/// menyalakannya tanpa `--dart-define`.
final betaToolsEnabledProvider = Provider<bool>((ref) => kBetaBuild);

/// Week 15 (OWASP M6, SEC-004): telemetri bersifat opt-in. Persetujuan
/// disimpan di SharedPreferences dan defaultnya `false`, sehingga build
/// release tidak mengirim apa pun sebelum pengguna menyalakannya.
const telemetryConsentKey = 'telemetry_consent';

Future<bool> readTelemetryConsent() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool(telemetryConsentKey) ?? false;
}

class TelemetryConsentNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() => readTelemetryConsent();

  /// Simpan pilihan dulu, baru terapkan ke SDK: bila aplikasi tertutup di
  /// tengah jalan, pilihan pengguna tetap yang berlaku di start berikutnya.
  Future<void> set(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(telemetryConsentKey, enabled);
    await ref.read(telemetryProvider).setCollectionEnabled(enabled);
    state = AsyncData(enabled);
  }
}

final telemetryConsentProvider =
    AsyncNotifierProvider<TelemetryConsentNotifier, bool>(
      TelemetryConsentNotifier.new,
    );
