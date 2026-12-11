import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_providers.dart';
import '../../../../core/failures.dart';
import '../../../notes/domain/entities/note.dart';
import '../../../notes/presentation/providers/notes_providers.dart';
import '../../data/repositories/gemini_ai_repository.dart';
import '../../data/repositories/prefs_assistant_usage_repository.dart';
import '../../data/repositories/secure_api_key_repository.dart';
import '../../domain/entities/chat_message.dart';
import '../../domain/privacy/pii_redactor.dart';
import '../../domain/repositories/ai_repository.dart';
import '../../domain/repositories/api_key_repository.dart';
import '../../domain/repositories/assistant_usage_repository.dart';
import '../../domain/usecases/ask_assistant.dart';
import '../../domain/usecases/local_fallback.dart';

final apiKeyRepositoryProvider = Provider<ApiKeyRepository>(
  (ref) => SecureApiKeyRepository(),
);

final aiRepositoryProvider = Provider<AiRepository>(
  (ref) => GeminiAiRepository(ref.watch(apiKeyRepositoryProvider)),
);

final assistantUsageRepositoryProvider = Provider<AssistantUsageRepository>(
  (ref) => PrefsAssistantUsageRepository(),
);

final askAssistantProvider = Provider<AskAssistant>(
  (ref) => AskAssistant(
    ref.watch(aiRepositoryProvider),
    ref.watch(assistantUsageRepositoryProvider),
  ),
);

/// `true` bila API key sudah tersimpan.
class ApiKeyStatusNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final key = await ref.watch(apiKeyRepositoryProvider).read();
    return key != null && key.trim().isNotEmpty;
  }

  Future<void> save(String key) async {
    await ref.read(apiKeyRepositoryProvider).save(key);
    ref.invalidateSelf();
  }

  /// Menghapus key sekaligus cache jawaban AI: pengguna yang mencabut key
  /// tidak mengharapkan jawaban lama (yang bisa memuat isi catatan) tertinggal.
  Future<void> delete() async {
    await ref.read(apiKeyRepositoryProvider).delete();
    await ref.read(assistantUsageRepositoryProvider).clearCache();
    ref.invalidateSelf();
  }
}

final apiKeyStatusProvider = AsyncNotifierProvider<ApiKeyStatusNotifier, bool>(
  ApiKeyStatusNotifier.new,
);

/// Jumlah permintaan AI hari ini (untuk ditampilkan di Pengaturan).
final usageTodayProvider = FutureProvider<int>(
  (ref) => ref.watch(assistantUsageRepositoryProvider).countToday(),
);

class ChatState {
  const ChatState({
    this.messages = const [],
    this.streaming = false,
    this.failure,
    this.lastQuestion,
  });

  final List<ChatMessage> messages;
  final bool streaming;

  /// Kegagalan terakhir; UI menampilkan banner dengan tombol "Coba lagi".
  final Failure? failure;
  final String? lastQuestion;
}

class ChatNotifier extends Notifier<ChatState> {
  StreamSubscription<AssistantChunk>? _subscription;
  Completer<void>? _done;

  /// Naik setiap kirim/hentikan/bersihkan; `send` yang tertinggal berhenti.
  var _turn = 0;

  @override
  ChatState build() {
    ref.onDispose(() => _subscription?.cancel());
    return const ChatState();
  }

  Future<void> send(String question) async {
    final q = question.trim();
    if (q.isEmpty || state.streaming) return;
    final history = _answeredTurns(state.messages);
    final user = ChatMessage(
      role: ChatRole.user,
      text: q,
      redacted: redactPii(q).count,
    );
    _emit([...state.messages, user, _reply('')], streaming: true, last: q);
    final turn = ++_turn;

    final notes = await _loadNotes();
    if (turn != _turn) return; // dihentikan sebelum request dimulai
    if (ref.read(forceOfflineProvider)) {
      _fallback(q, notes, const NetworkFailure('Mode offline aktif.'));
      return;
    }
    final done = _done = Completer<void>();
    var fromCache = false;
    _subscription = ref
        .read(askAssistantProvider)(question: q, history: history, notes: notes)
        .listen(
          (chunk) {
            fromCache = chunk.fromCache;
            _updateReply((r) => r.copyWith(text: r.text + chunk.text));
          },
          onError: (Object error) {
            _fallback(q, notes, error is Failure ? error : null);
            if (!done.isCompleted) done.complete();
          },
          onDone: () {
            if (fromCache) {
              _updateReply((r) => r.copyWith(source: ReplySource.cache));
            }
            _emit(state.messages, streaming: false, last: q);
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );
    await done.future;
    _subscription = null;
    _done = null;
    ref.invalidate(usageTodayProvider);
  }

  /// Menghentikan streaming; teks yang sudah diterima tetap tampil.
  void stop() {
    _turn++;
    // Tidak di-await: membatalkan async* yang sedang menunggu baru selesai
    // di `yield` berikutnya, sedangkan UI harus langsung berhenti.
    unawaited(_subscription?.cancel());
    _subscription = null;
    if (_done?.isCompleted == false) _done!.complete();
    final last = state.messages.lastOrNull;
    final messages = [...state.messages];
    if (last != null && last.role == ChatRole.model && last.text.isEmpty) {
      messages[messages.length - 1] = last.copyWith(text: '(dihentikan)');
    }
    _emit(messages, streaming: false, last: state.lastQuestion);
  }

  Future<void> retry() async {
    final q = state.lastQuestion;
    if (q == null || state.streaming) return;
    // Buang pertanyaan terakhir beserta balasannya (jika ada), lalu kirim ulang.
    final messages = [...state.messages];
    final lastUser = messages.lastIndexWhere((m) => m.role == ChatRole.user);
    if (lastUser >= 0) messages.removeRange(lastUser, messages.length);
    _emit(messages, streaming: false, last: q);
    await send(q);
  }

  void clear() {
    _turn++;
    _subscription?.cancel();
    _subscription = null;
    if (_done?.isCompleted == false) _done!.complete();
    state = const ChatState();
  }

  /// Hanya pasangan tanya-jawab yang dijawab AI (atau cache) yang dikirim
  /// sebagai riwayat, sehingga peran user/model tetap berselang-seling.
  static List<ChatMessage> _answeredTurns(List<ChatMessage> messages) => [
    for (var i = 0; i + 1 < messages.length; i++)
      if (messages[i].role == ChatRole.user &&
          messages[i + 1].role == ChatRole.model &&
          messages[i + 1].source != ReplySource.offline &&
          messages[i + 1].text.isNotEmpty) ...[
        messages[i],
        messages[i + 1],
      ],
  ];

  /// Tunggu catatan selesai dimuat (tab Asisten bisa dibuka lebih dulu);
  /// bila gagal dimuat, asisten tetap jalan tanpa konteks catatan.
  Future<List<Note>> _loadNotes() async {
    try {
      return await ref.read(notesProvider.future);
    } on Object {
      return const [];
    }
  }

  ChatMessage _reply(String text) =>
      ChatMessage(role: ChatRole.model, text: text);

  void _fallback(String q, List<Note> notes, Failure? failure) {
    final failureOrDefault =
        failure ?? const AiFailure('Layanan AI sedang sibuk. Coba lagi nanti.');
    final messages = [...state.messages];
    if (failureOrDefault is MissingApiKeyFailure) {
      messages.removeLast();
    } else {
      messages[messages.length - 1] = ChatMessage(
        role: ChatRole.model,
        text: localFallbackAnswer(q, notes),
        source: ReplySource.offline,
      );
    }
    _emit(messages, streaming: false, last: q, failure: failureOrDefault);
  }

  void _updateReply(ChatMessage Function(ChatMessage) update) {
    final messages = [...state.messages];
    messages[messages.length - 1] = update(messages.last);
    _emit(messages, streaming: true, last: state.lastQuestion);
  }

  void _emit(
    List<ChatMessage> messages, {
    required bool streaming,
    String? last,
    Failure? failure,
  }) => state = ChatState(
    messages: messages,
    streaming: streaming,
    lastQuestion: last,
    failure: failure,
  );
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(
  ChatNotifier.new,
);
