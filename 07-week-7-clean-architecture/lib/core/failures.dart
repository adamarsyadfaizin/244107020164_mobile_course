sealed class Failure {
  const Failure(this.message);
  final String message;
}

class LocalFailure extends Failure {
  const LocalFailure(super.message);
}

class NetworkFailure extends Failure {
  const NetworkFailure(super.message);
}

/// Input pengguna melanggar aturan bisnis. UI menampilkannya di field terkait,
/// bukan sebagai layar error penuh.
class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}

/// Layanan AI menolak atau gagal menjawab (key salah, model tidak ada,
/// konten diblokir, server sibuk, respons tidak dikenali).
class AiFailure extends Failure {
  const AiFailure(super.message);
}

/// API key AI belum diatur. UI mengarahkan pengguna ke Pengaturan.
class MissingApiKeyFailure extends Failure {
  const MissingApiKeyFailure()
    : super('API key Gemini belum diatur. Buka Pengaturan > Asisten AI.');
}

/// Batas pemakaian (harian lokal atau kuota provider) tercapai.
class QuotaFailure extends Failure {
  const QuotaFailure(super.message);
}

String failureMessage(Object error) =>
    error is Failure ? error.message : 'Terjadi kesalahan.';
