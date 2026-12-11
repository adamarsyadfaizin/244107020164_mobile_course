import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/features/assistant/data/gemini/gemini_api.dart';
import 'package:week5_offline_notes/features/assistant/data/repositories/gemini_ai_repository.dart';
import 'package:week5_offline_notes/features/assistant/data/repositories/prefs_assistant_usage_repository.dart';
import 'package:week5_offline_notes/features/assistant/domain/entities/ai_prompt.dart';
import 'package:week5_offline_notes/features/assistant/domain/entities/chat_message.dart';

import 'fakes/fake_assistant.dart';

String _sse(String text, {String? finish}) =>
    'data: ${jsonEncode({
      'candidates': [
        {
          'content': {
            'role': 'model',
            'parts': [
              {'text': text},
            ],
          },
          'finishReason': ?finish,
        },
      ],
    })}\r\n\r\n';

/// Adapter HTTP palsu: mencatat request dan membalas dengan [status]/[body].
class _Adapter implements HttpClientAdapter {
  _Adapter({
    this.status = 200,
    this.body = const [],
    this.error,
    this.hang = false,
  });

  final bool hang;
  bool cancelled = false;

  final int status;
  final List<String> body;
  final DioExceptionType? error;
  RequestOptions? request;
  Object? sentBody;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    sentBody = options.data;
    if (error != null) {
      throw DioException(requestOptions: options, type: error!);
    }
    if (hang) {
      await cancelFuture;
      cancelled = true;
      throw DioException.requestCancelled(
        requestOptions: options,
        reason: 'batal',
      );
    }
    return ResponseBody(
      Stream.fromIterable(body.map((s) => Uint8List.fromList(utf8.encode(s)))),
      status,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _prompt = AiPrompt(
  system: 'SYS',
  messages: [
    ChatMessage(role: ChatRole.user, text: 'hai'),
    ChatMessage(role: ChatRole.model, text: 'halo'),
    ChatMessage(role: ChatRole.user, text: 'ringkas'),
  ],
);

GeminiAiRepository _repo(_Adapter adapter, {String? key = 'test-key-123'}) =>
    GeminiAiRepository(
      FakeApiKeyRepository(key),
      dio: Dio(BaseOptions(baseUrl: geminiBaseUrl))
        ..httpClientAdapter = adapter,
    );

void main() {
  group('parseGeminiSse', () {
    test('menggabungkan teks dari tiap baris data dan melewati baris lain', () {
      final lines = Stream.fromIterable([
        ': komentar',
        'data: ${jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'Halo '},
                  {'text': 'dunia'},
                ],
              },
            },
          ],
        })}',
        '',
        'data: {"candidates":[{"content":{"parts":[{"text":"!"}]},'
            '"finishReason":"STOP"}]}',
      ]);
      expect(
        parseGeminiSse(lines),
        emitsInOrder(['Halo dunia', '!', emitsDone]),
      );
    });

    test(
      'promptFeedback.blockReason dan finishReason SAFETY jadi AiFailure',
      () {
        expect(
          parseGeminiSse(
            Stream.value('data: {"promptFeedback":{"blockReason":"SAFETY"}}'),
          ),
          emitsError(isA<AiFailure>()),
        );
        expect(
          parseGeminiSse(
            Stream.value(_sse('sebagian', finish: 'SAFETY').trim()),
          ),
          emitsInOrder(['sebagian', emitsError(isA<AiFailure>())]),
        );
      },
    );

    test('JSON rusak jadi AiFailure, bukan crash', () {
      expect(
        parseGeminiSse(Stream.value('data: {bukan json')),
        emitsError(isA<AiFailure>()),
      );
    });
  });

  group('GeminiAiRepository', () {
    test('streaming SSE; key lewat header, bukan query; body benar', () async {
      final adapter = _Adapter(body: [_sse('Ringkasan: '), _sse('3 catatan.')]);

      final chunks = await _repo(adapter).streamReply(_prompt).toList();

      expect(chunks, ['Ringkasan: ', '3 catatan.']);
      final uri = adapter.request!.uri;
      expect(uri.path, '/v1beta/models/$geminiModel:streamGenerateContent');
      expect(uri.queryParameters, {'alt': 'sse'});
      expect(uri.toString(), isNot(contains('test-key-123')));
      expect(adapter.request!.headers['x-goog-api-key'], 'test-key-123');
      final body = adapter.sentBody! as Map<String, Object?>;
      expect(body['systemInstruction'], {
        'parts': [
          {'text': 'SYS'},
        ],
      });
      expect((body['contents']! as List).map((c) => (c as Map)['role']), [
        'user',
        'model',
        'user',
      ]);
      expect(body['generationConfig'], {
        'maxOutputTokens': geminiMaxOutputTokens,
      });
    });

    test('tanpa key: MissingApiKeyFailure tanpa request jaringan', () async {
      final adapter = _Adapter();
      await expectLater(
        _repo(adapter, key: '  ').streamReply(_prompt),
        emitsError(isA<MissingApiKeyFailure>()),
      );
      expect(adapter.request, isNull);
    });

    test('status HTTP dipetakan ke Failure yang ramah', () async {
      Future<Failure> failureFor(int status) async {
        try {
          await _repo(_Adapter(status: status)).streamReply(_prompt).toList();
        } on Failure catch (f) {
          return f;
        }
        fail('seharusnya gagal');
      }

      expect(await failureFor(429), isA<QuotaFailure>());
      expect((await failureFor(400)).message, contains('API key'));
      expect((await failureFor(404)).message, contains('Model'));
      expect((await failureFor(503)).message, contains('sibuk'));
    });

    test('membatalkan langganan memutus request HTTP (CancelToken)', () async {
      final adapter = _Adapter(hang: true);
      final errors = <Object>[];
      final sub = _repo(adapter)
          .streamReply(_prompt)
          .listen(null, onError: errors.add);
      await pumpEventQueue();
      expect(adapter.request, isNotNull);

      await sub.cancel();
      await pumpEventQueue();
      expect(adapter.cancelled, isTrue);
      expect(errors, isEmpty);
    });

    test('tanpa koneksi: NetworkFailure', () {
      expect(
        _repo(_Adapter(error: DioExceptionType.connectionError))
            .streamReply(_prompt),
        emitsError(isA<NetworkFailure>()),
      );
    });
  });

  group('PrefsAssistantUsageRepository', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('hitungan harian kembali ke 0 di hari berikutnya', () async {
      var now = DateTime(2026, 12, 10, 23, 59);
      final repo = PrefsAssistantUsageRepository(now: () => now);
      await repo.recordRequest();
      await repo.recordRequest();
      expect(await repo.countToday(), 2);
      now = DateTime(2026, 12, 11, 0, 1);
      expect(await repo.countToday(), 0);
      await repo.recordRequest();
      expect(await repo.countToday(), 1);
    });

    test('cache jawaban dibatasi dan entri tertua dibuang', () async {
      final repo = PrefsAssistantUsageRepository();
      for (var i = 0; i <= PrefsAssistantUsageRepository.maxCacheEntries; i++) {
        await repo.cacheAnswer('k$i', 'jawaban $i');
      }
      expect(await repo.cachedAnswer('k0'), isNull);
      expect(await repo.cachedAnswer('k1'), 'jawaban 1');
    });

    // Week 15, SEC-003: retensi cache jawaban AI.
    test('cache jawaban hari kemarin tidak dipakai dan dihapus', () async {
      var now = DateTime(2026, 12, 10, 23, 59);
      final repo = PrefsAssistantUsageRepository(now: () => now);
      await repo.cacheAnswer('k', 'jawaban kemarin');
      expect(await repo.cachedAnswer('k'), 'jawaban kemarin');

      now = DateTime(2026, 12, 11, 0, 1);
      expect(await repo.cachedAnswer('k'), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ai_answer_cache'), isNull);
    });

    test('format cache lama tanpa tanggal dibuang (migrasi aman)', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.ai_answer_cache': '{"k":"jawaban versi lama"}',
      });
      final repo = PrefsAssistantUsageRepository();
      expect(await repo.cachedAnswer('k'), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ai_answer_cache'), isNull);
    });

    test('cache rusak tidak membuat crash dan dihapus', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.ai_answer_cache': 'bukan json',
      });
      final repo = PrefsAssistantUsageRepository();
      expect(await repo.cachedAnswer('k'), isNull);
      await repo.cacheAnswer('k', 'baru');
      expect(await repo.cachedAnswer('k'), 'baru');
    });

    test('clearCache menghapus jawaban tetapi tidak hitungan', () async {
      final repo = PrefsAssistantUsageRepository();
      await repo.recordRequest();
      await repo.cacheAnswer('k', 'jawaban');
      await repo.clearCache();
      expect(await repo.cachedAnswer('k'), isNull);
      expect(await repo.countToday(), 1);
    });
  });
}
