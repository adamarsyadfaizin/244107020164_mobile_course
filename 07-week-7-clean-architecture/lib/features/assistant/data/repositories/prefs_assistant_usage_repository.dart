import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/repositories/assistant_usage_repository.dart';

/// Hitungan harian dan cache jawaban (maks [maxCacheEntries], FIFO) di
/// SharedPreferences. Hanya jawaban yang di-cache, bukan prompt/catatan;
/// kuncinya hash FNV-1a dari prompt yang sudah diredaksi.
///
/// Week 15 (OWASP M9/M6, SEC-003): jawaban AI bisa merangkum isi catatan dan
/// SharedPreferences tidak terenkripsi, jadi umurnya dibatasi:
/// - cache diberi tanggal dan hanya berlaku pada hari yang sama; cache hari
///   lain (atau format lama tanpa tanggal) dibuang saat dibaca/ditulis;
/// - [clearCache] dipanggil saat API key dihapus.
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

  /// Isi cache hari ini. Cache basi/rusak dihapus dari penyimpanan.
  Future<Map<String, dynamic>> _cache(SharedPreferences prefs) async {
    final raw = prefs.getString(_cacheKey);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map;
      if (decoded['date'] == _today && decoded['entries'] is Map) {
        return Map<String, dynamic>.from(decoded['entries'] as Map);
      }
    } on Object {
      // Format rusak diperlakukan sama dengan cache basi.
    }
    await prefs.remove(_cacheKey);
    return {};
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
    await prefs.setString(
      _cacheKey,
      jsonEncode({'date': _today, 'entries': cache}),
    );
  }

  @override
  Future<void> clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cacheKey);
  }
}
