import 'dart:convert';

import '../../../../core/failures.dart';
import '../../domain/entities/ai_prompt.dart';
import '../../domain/entities/chat_message.dart';

/// Model stabil tercepat & termurah per dokumentasi Gemini (Des 2026).
/// `gemini-pro` di contoh jobsheet sudah tidak tersedia.
const geminiModel = 'gemini-3.5-flash-lite';
const geminiBaseUrl = 'https://generativelanguage.googleapis.com';
const geminiMaxOutputTokens = 400;

Map<String, Object?> geminiRequestBody(AiPrompt prompt) => {
  'systemInstruction': {
    'parts': [
      {'text': prompt.system},
    ],
  },
  'contents': [
    for (final m in prompt.messages)
      {
        'role': m.role == ChatRole.user ? 'user' : 'model',
        'parts': [
          {'text': m.text},
        ],
      },
  ],
  'generationConfig': {'maxOutputTokens': geminiMaxOutputTokens},
};

const _blockedReasons = {
  'SAFETY',
  'PROHIBITED_CONTENT',
  'BLOCKLIST',
  'SPII',
  'RECITATION',
};

/// Mengubah baris SSE `streamGenerateContent?alt=sse` menjadi potongan teks.
/// Setiap baris `data:` berisi satu `GenerateContentResponse` JSON.
Stream<String> parseGeminiSse(Stream<String> lines) async* {
  await for (final line in lines) {
    if (!line.startsWith('data:')) continue;
    final payload = line.substring(5).trim();
    if (payload.isEmpty || payload == '[DONE]') continue;
    final Object? json;
    try {
      json = jsonDecode(payload);
    } on FormatException {
      throw const AiFailure('Respons AI tidak dikenali.');
    }
    if (json is! Map<String, dynamic>) continue;
    final blockReason = (json['promptFeedback'] as Map?)?['blockReason'];
    if (blockReason != null) {
      throw const AiFailure('Pertanyaan ditolak oleh filter keamanan AI.');
    }
    final candidates = json['candidates'];
    if (candidates is! List || candidates.isEmpty) continue;
    final candidate = candidates.first as Map<String, dynamic>;
    final parts = (candidate['content'] as Map?)?['parts'];
    if (parts is List) {
      final text = parts
          .whereType<Map>()
          .where((p) => p['thought'] != true)
          .map((p) => p['text'])
          .whereType<String>()
          .join();
      if (text.isNotEmpty) yield text;
    }
    if (_blockedReasons.contains(candidate['finishReason'])) {
      throw const AiFailure('Jawaban dihentikan oleh filter keamanan AI.');
    }
  }
}

/// Status HTTP Gemini → pesan yang ramah untuk pengguna.
Failure geminiStatusFailure(int? status) => switch (status) {
  400 || 401 || 403 => const AiFailure(
    'API key Gemini ditolak. Periksa kembali key di Pengaturan.',
  ),
  404 => const AiFailure('Model AI tidak ditemukan. Perbarui aplikasi.'),
  429 => const QuotaFailure(
    'Kuota Gemini sedang habis. Coba lagi beberapa saat lagi.',
  ),
  _ => const AiFailure('Layanan AI sedang sibuk. Coba lagi nanti.'),
};
