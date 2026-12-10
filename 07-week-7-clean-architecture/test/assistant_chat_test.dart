import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week5_offline_notes/app_providers.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/features/assistant/domain/usecases/ask_assistant.dart';
import 'package:week5_offline_notes/features/assistant/presentation/pages/assistant_page.dart';
import 'package:week5_offline_notes/features/assistant/presentation/providers/assistant_providers.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';

import 'fakes/fake_assistant.dart';
import 'fakes/fake_note_repository.dart';

final _notes = [
  Note(
    id: 1,
    title: 'Belanja mingguan',
    body: 'Beras, susu. Kurir: 081234567890',
    updatedAt: DateTime(2026, 12, 9),
  ),
];

class _Offline extends ForceOfflineNotifier {
  @override
  bool build() => true;
}

Future<void> _pump(
  WidgetTester tester, {
  required FakeAiRepository ai,
  FakeUsageRepository? usage,
  String? key = 'k',
  bool offline = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        noteRepositoryProvider.overrideWithValue(
          FakeNoteRepository(items: _notes),
        ),
        aiRepositoryProvider.overrideWithValue(ai),
        assistantUsageRepositoryProvider.overrideWithValue(
          usage ?? FakeUsageRepository(),
        ),
        apiKeyRepositoryProvider.overrideWithValue(FakeApiKeyRepository(key)),
        if (offline) forceOfflineProvider.overrideWith(_Offline.new),
      ],
      child: const MaterialApp(home: AssistantPage()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _ask(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.byTooltip('Kirim'));
  await tester.pump();
}

void main() {
  group('AskAssistant', () {
    test('pertanyaan kosong ditolak sebelum memanggil AI', () async {
      final ai = FakeAiRepository();
      final ask = AskAssistant(ai, FakeUsageRepository());
      await expectLater(
        ask(question: '  ', history: const [], notes: const []),
        emitsError(isA<ValidationFailure>()),
      );
      expect(ai.prompts, isEmpty);
    });

    test('data pribadi di pertanyaan & catatan tidak ikut terkirim', () async {
      final ai = FakeAiRepository();
      await AskAssistant(ai, FakeUsageRepository())(
        question: 'Telepon kurir 081234567890 ya',
        history: const [],
        notes: _notes,
      ).drain<void>();
      final sent = ai.prompts.single;
      final everything = [sent.system, ...sent.messages.map((m) => m.text)];
      expect(everything.join(), isNot(contains('081234567890')));
      expect(sent.messages.single.text, 'Telepon kurir [TELEPON] ya');
    });

    test('jawaban identik diambil dari cache tanpa panggilan kedua', () async {
      final ai = FakeAiRepository(chunks: ['Beli ', 'beras.']);
      final usage = FakeUsageRepository();
      final ask = AskAssistant(ai, usage);
      Future<List<AssistantChunk>> run() =>
          ask(question: 'Beli apa?', history: const [], notes: _notes).toList();

      expect((await run()).map((c) => c.fromCache), [false, false]);
      final second = await run();
      expect(second.single, (text: 'Beli beras.', fromCache: true));
      expect(ai.prompts, hasLength(1));
      expect(usage.count, 1);
    });

    test('batas harian: QuotaFailure tanpa memanggil AI', () async {
      final ai = FakeAiRepository();
      final ask = AskAssistant(
        ai,
        FakeUsageRepository(count: dailyRequestLimit),
      );
      await expectLater(
        ask(question: 'halo', history: const [], notes: const []),
        emitsError(isA<QuotaFailure>()),
      );
      expect(ai.prompts, isEmpty);
    });

    test(
      'request yang gagal (tanpa key / error) tidak memakai kuota',
      () async {
        for (final failure in const <Failure>[
          MissingApiKeyFailure(),
          AiFailure('sibuk'),
        ]) {
          final usage = FakeUsageRepository();
          await expectLater(
            AskAssistant(FakeAiRepository(failure: failure), usage)(
              question: 'halo',
              history: const [],
              notes: const [],
            ),
            emitsError(failure),
          );
          expect(usage.count, 0, reason: failure.runtimeType.toString());
        }
      },
    );

    test('jawaban kosong dari AI jadi AiFailure dan tidak di-cache', () async {
      final usage = FakeUsageRepository();
      await expectLater(
        AskAssistant(FakeAiRepository(chunks: ['  ']), usage)(
          question: 'halo',
          history: const [],
          notes: const [],
        ),
        emitsThrough(emitsError(isA<AiFailure>())),
      );
      expect(usage.cache, isEmpty);
    });
  });

  group('AssistantPage', () {
    testWidgets('jawaban mengalir: indikator mengetik lalu teks utuh', (
      tester,
    ) async {
      final gate = Completer<void>();
      final ai = FakeAiRepository(
        chunks: ['Anda perlu ', 'membeli beras.'],
        gate: gate,
      );
      await _pump(tester, ai: ai);

      await _ask(tester, 'Apa yang harus dibeli? 081234567890');
      expect(find.text('Asisten mengetik…'), findsOneWidget);
      expect(find.byTooltip('Hentikan'), findsOneWidget);
      expect(
        find.text('1 data pribadi disamarkan sebelum dikirim'),
        findsOneWidget,
      );

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Anda perlu membeli beras.'), findsOneWidget);
      expect(find.text('Asisten mengetik…'), findsNothing);
      expect(find.byTooltip('Kirim'), findsOneWidget);
    });

    testWidgets('layanan AI error: banner + jawaban lokal, lalu coba lagi', (
      tester,
    ) async {
      final ai = FakeAiRepository(
        failure: const AiFailure('Layanan AI sedang sibuk. Coba lagi nanti.'),
      );
      await _pump(tester, ai: ai);

      await _ask(tester, 'Apa isi catatan belanja?');
      await tester.pumpAndSettle();
      expect(
        find.text('Layanan AI sedang sibuk. Coba lagi nanti.'),
        findsOneWidget,
      );
      expect(find.textContaining('"Belanja mingguan"'), findsOneWidget);
      expect(find.text('jawaban lokal (tanpa AI)'), findsOneWidget);

      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(ai.prompts, hasLength(2));
      expect(find.text('Apa isi catatan belanja?'), findsOneWidget);
    });

    testWidgets('tanpa API key: arahan ke Pengaturan, tanpa tombol coba lagi', (
      tester,
    ) async {
      final ai = FakeAiRepository(failure: const MissingApiKeyFailure());
      await _pump(tester, ai: ai, key: null);
      expect(find.text('API key belum diatur'), findsOneWidget);

      await _ask(tester, 'halo');
      await tester.pumpAndSettle();
      expect(find.textContaining('Pengaturan > Asisten AI'), findsOneWidget);
      expect(find.text('Coba lagi'), findsNothing);
    });

    testWidgets('mode offline: tidak memanggil AI, langsung jawaban lokal', (
      tester,
    ) async {
      final ai = FakeAiRepository();
      await _pump(tester, ai: ai, offline: true);

      await _ask(tester, 'beras');
      await tester.pumpAndSettle();
      expect(ai.prompts, isEmpty);
      expect(find.text('Mode offline aktif.'), findsOneWidget);
      expect(find.textContaining('"Belanja mingguan"'), findsOneWidget);
    });

    testWidgets('tombol hentikan menutup stream dan kolom aktif lagi', (
      tester,
    ) async {
      final ai = FakeAiRepository(gate: Completer<void>());
      await _pump(tester, ai: ai);

      await _ask(tester, 'ringkas');
      await tester.tap(find.byTooltip('Hentikan'));
      await tester.pumpAndSettle();
      expect(find.text('(dihentikan)'), findsOneWidget);
      expect(find.byTooltip('Kirim'), findsOneWidget);
    });
  });
}
