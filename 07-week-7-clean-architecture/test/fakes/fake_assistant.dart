import 'dart:async';

import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/features/assistant/domain/entities/ai_prompt.dart';
import 'package:week5_offline_notes/features/assistant/domain/repositories/ai_repository.dart';
import 'package:week5_offline_notes/features/assistant/domain/repositories/api_key_repository.dart';
import 'package:week5_offline_notes/features/assistant/domain/repositories/assistant_usage_repository.dart';

/// AI palsu: menjawab dengan [chunks] atau melempar [failure]. Setiap prompt
/// yang diterima dicatat di [prompts] untuk memeriksa apa yang "dikirim".
class FakeAiRepository implements AiRepository {
  FakeAiRepository({this.chunks = const ['Halo'], this.failure, this.gate});

  final List<String> chunks;
  final Failure? failure;

  /// Bila diisi, potongan pertama baru dikirim setelah completer selesai.
  final Completer<void>? gate;
  final prompts = <AiPrompt>[];

  @override
  Stream<String> streamReply(AiPrompt prompt) async* {
    prompts.add(prompt);
    if (gate != null) await gate!.future;
    if (failure != null) throw failure!;
    for (final chunk in chunks) {
      yield chunk;
    }
  }
}

class FakeUsageRepository implements AssistantUsageRepository {
  FakeUsageRepository({this.count = 0});

  int count;
  final cache = <String, String>{};

  @override
  Future<int> countToday() async => count;

  @override
  Future<void> recordRequest() async => count++;

  @override
  Future<String?> cachedAnswer(String key) async => cache[key];

  @override
  Future<void> cacheAnswer(String key, String answer) async =>
      cache[key] = answer;

  @override
  Future<void> clearCache() async => cache.clear();
}

class FakeApiKeyRepository implements ApiKeyRepository {
  FakeApiKeyRepository([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> save(String key) async => value = key;

  @override
  Future<void> delete() async => value = null;
}
