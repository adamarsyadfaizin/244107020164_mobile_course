import '../../../../core/failures.dart';
import '../../../notes/domain/entities/note.dart';
import '../entities/chat_message.dart';
import '../repositories/ai_repository.dart';
import '../repositories/assistant_usage_repository.dart';
import 'assistant_prompt.dart';

/// Batas lokal agar biaya API tidak melonjak (di bawah kuota gratis Gemini).
const dailyRequestLimit = 20;

typedef AssistantChunk = ({String text, bool fromCache});

class AskAssistant {
  const AskAssistant(
    this._ai,
    this._usage, {
    this.dailyLimit = dailyRequestLimit,
  });

  final AiRepository _ai;
  final AssistantUsageRepository _usage;
  final int dailyLimit;

  Stream<AssistantChunk> call({
    required String question,
    required List<ChatMessage> history,
    required List<Note> notes,
  }) async* {
    final q = question.trim();
    if (q.isEmpty) {
      throw const ValidationFailure('Pertanyaan tidak boleh kosong.');
    }
    final prompt = buildAssistantPrompt(
      question: q,
      history: history,
      notes: notes,
    );
    final key = promptCacheKey(prompt);
    final cached = await _usage.cachedAnswer(key);
    if (cached != null) {
      yield (text: cached, fromCache: true);
      return;
    }
    if (await _usage.countToday() >= dailyLimit) {
      throw QuotaFailure(
        'Batas $dailyLimit pertanyaan hari ini tercapai. Coba lagi besok.',
      );
    }
    // Kuota dihitung saat AI benar-benar menjawab: request yang gagal
    // (tanpa key, key salah, jaringan putus) tidak memakan jatah harian.
    var recorded = false;
    Future<void> record() async {
      if (recorded) return;
      recorded = true;
      await _usage.recordRequest();
    }

    final answer = StringBuffer();
    await for (final chunk in _ai.streamReply(prompt)) {
      await record();
      answer.write(chunk);
      yield (text: chunk, fromCache: false);
    }
    await record();
    final text = answer.toString().trim();
    if (text.isEmpty) throw const AiFailure('AI tidak memberi jawaban.');
    await _usage.cacheAnswer(key, text);
  }
}
