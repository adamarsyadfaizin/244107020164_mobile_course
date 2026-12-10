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
