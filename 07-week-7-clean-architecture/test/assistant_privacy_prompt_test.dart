import 'package:flutter_test/flutter_test.dart';
import 'package:week5_offline_notes/features/assistant/domain/entities/chat_message.dart';
import 'package:week5_offline_notes/features/assistant/domain/privacy/pii_redactor.dart';
import 'package:week5_offline_notes/features/assistant/domain/usecases/assistant_prompt.dart';
import 'package:week5_offline_notes/features/assistant/domain/usecases/local_fallback.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';

Note _note(int id, String title, [String body = '', int day = 1]) =>
    Note(id: id, title: title, body: body, updatedAt: DateTime(2026, 1, day));

void main() {
  group('redactPii', () {
    test('menyamarkan NIK, nomor ponsel, dan email', () {
      final r = redactPii(
        'NIK 3507123456789012, WA 0812-3456-7890 / +6281234567890, '
        'email budi.s@kampus.ac.id',
      );
      expect(r.text, 'NIK [NIK], WA [TELEPON] / [TELEPON], email [EMAIL]');
      expect(r.count, 4);
    });

    test('tidak menyamarkan angka biasa (tanggal, harga, NIM pendek)', () {
      const text = 'Rapat 10/12/2026 jam 08.30, harga 150000, NIM 2441070201';
      expect(redactPii(text), (text: text, count: 0));
    });
  });

  group('buildAssistantPrompt', () {
    test('konteks catatan disamarkan, terbaru dulu, dan dipotong', () {
      final prompt = buildAssistantPrompt(
        question: 'Nomor Budi berapa? 081234567890',
        history: const [],
        notes: [
          _note(1, 'Lama', 'isi lama', 1),
          _note(2, 'Kontak Budi', 'HP 081298765432', 5),
          _note(3, 'Panjang', 'x' * 500, 3),
        ],
      );
      expect(prompt.system, startsWith(assistantSystemPrompt));
      expect(assistantSystemPrompt, contains('[TELEPON], [NIK], dan [EMAIL]'));
      expect(prompt.system, contains('- Kontak Budi: HP [TELEPON]'));
      expect(prompt.system, isNot(contains('081298765432')));
      expect(
        prompt.system.indexOf('Kontak Budi'),
        lessThan(prompt.system.indexOf('Lama')),
      );
      expect(prompt.system, contains('${'x' * maxNoteChars}…'));
      expect(prompt.messages.single.text, 'Nomor Budi berapa? [TELEPON]');
    });

    test('hanya $maxContextNotes catatan dan $maxHistoryMessages pesan '
        'riwayat terakhir yang dikirim', () {
      final history = [
        for (var i = 0; i < 10; i++)
          ChatMessage(
            role: i.isEven ? ChatRole.user : ChatRole.model,
            text: 'pesan $i',
          ),
      ];
      final prompt = buildAssistantPrompt(
        question: 'lanjut',
        history: history,
        notes: [for (var i = 0; i < 30; i++) _note(i, 'Catatan $i')],
      );
      expect(prompt.system, contains('CATATAN ($maxContextNotes terbaru)'));
      expect(prompt.messages, hasLength(maxHistoryMessages + 1));
      expect(prompt.messages.first.text, 'pesan 4');
      expect(prompt.messages.last.text, 'lanjut');
    });

    test('kunci cache stabil dan berubah bila catatan berubah', () {
      String key(List<Note> notes) => promptCacheKey(
        buildAssistantPrompt(question: 'q', history: const [], notes: notes),
      );
      expect(key([_note(1, 'A')]), key([_note(1, 'A')]));
      expect(key([_note(1, 'A')]), isNot(key([_note(1, 'B')])));
      expect(key([_note(1, 'A')]), matches(RegExp(r'^[0-9a-f]{8}$')));
    });
  });

  group('localFallbackAnswer', () {
    final notes = [
      _note(1, 'Belanja mingguan', 'beras dan susu'),
      _note(2, 'Rapat tim'),
    ];

    test('menyebut catatan yang memuat kata dari pertanyaan', () {
      expect(
        localFallbackAnswer('Apa yang harus saya BELI? susu?', notes),
        contains('"Belanja mingguan"'),
      );
    });

    test('kata dasar mirip ikut cocok, kata umum diabaikan', () {
      expect(
        localFallbackAnswer('Apa saja yang perlu saya beli?', notes),
        contains('"Belanja mingguan"'),
      );
      final umum = [_note(3, 'Saya yang menulis ini saja')];
      expect(
        localFallbackAnswer('Apa saja yang perlu saya beli?', umum),
        contains('tidak ada catatan yang cocok'),
      );
    });

    test('memberi tahu bila tidak ada catatan yang cocok', () {
      expect(
        localFallbackAnswer('cuaca besok', notes),
        contains('tidak ada catatan yang cocok'),
      );
    });
  });
}
