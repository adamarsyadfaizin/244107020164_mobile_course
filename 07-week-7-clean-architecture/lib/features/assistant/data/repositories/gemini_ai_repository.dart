import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/failures.dart';
import '../../../../core/network/https_only.dart';
import '../../domain/entities/ai_prompt.dart';
import '../../domain/repositories/ai_repository.dart';
import '../../domain/repositories/api_key_repository.dart';
import '../gemini/gemini_api.dart';

class GeminiAiRepository implements AiRepository {
  GeminiAiRepository(this._keys, {Dio? dio, this.model = geminiModel})
    : _dio = withHttpsOnly(
        dio ??
            Dio(
              BaseOptions(
                baseUrl: geminiBaseUrl,
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 30),
              ),
            ),
      );

  final ApiKeyRepository _keys;
  final Dio _dio;
  final String model;

  /// Membatalkan langganan stream (tombol Hentikan) langsung memutus request
  /// HTTP lewat [CancelToken], sehingga token tidak terus ditagih.
  @override
  Stream<String> streamReply(AiPrompt prompt) {
    final cancel = CancelToken();
    late final StreamController<String> controller;
    controller = StreamController<String>(
      onListen: () async {
        try {
          await for (final text in _request(prompt, cancel)) {
            controller.add(text);
          }
        } on Object catch (error) {
          if (!cancel.isCancelled) controller.addError(error);
        } finally {
          await controller.close();
        }
      },
      onCancel: () => cancel.cancel('Dihentikan pengguna'),
    );
    return controller.stream;
  }

  Stream<String> _request(AiPrompt prompt, CancelToken cancel) async* {
    final key = (await _keys.read())?.trim();
    if (key == null || key.isEmpty) throw const MissingApiKeyFailure();
    try {
      final response = await _dio.post<ResponseBody>(
        '/v1beta/models/$model:streamGenerateContent',
        queryParameters: {'alt': 'sse'},
        data: geminiRequestBody(prompt),
        cancelToken: cancel,
        options: Options(
          responseType: ResponseType.stream,
          // Key lewat header, bukan `?key=` (URL mudah tercatat di log).
          headers: {'x-goog-api-key': key},
        ),
      );
      final lines = response.data!.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      yield* parseGeminiSse(lines);
    } on DioException catch (e) {
      throw switch (e.type) {
        DioExceptionType.connectionError ||
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout => const NetworkFailure(
          'Tidak ada koneksi ke layanan AI. Periksa internet Anda.',
        ),
        _ => geminiStatusFailure(e.response?.statusCode),
      };
    }
  }
}
