/// Penyimpanan lokal untuk pengendalian biaya: hitungan permintaan harian dan
/// cache jawaban.
abstract interface class AssistantUsageRepository {
  Future<int> countToday();
  Future<void> recordRequest();
  Future<String?> cachedAnswer(String key);
  Future<void> cacheAnswer(String key, String answer);

  /// Menghapus semua jawaban tersimpan (dipanggil saat API key dihapus).
  Future<void> clearCache();
}
