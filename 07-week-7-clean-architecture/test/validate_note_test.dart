import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/domain/usecases/add_note.dart';
import 'package:week5_offline_notes/features/notes/domain/usecases/update_note.dart';
import 'package:week5_offline_notes/features/notes/domain/validators/note_title.dart';
import 'package:week5_offline_notes/features/notes/presentation/pages/notes_page.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';

import 'fakes/fake_note_repository.dart';

void main() {
  group('validateNoteTitle', () {
    test('menolak judul kosong dan hanya spasi', () {
      expect(validateNoteTitle(''), isA<ValidationFailure>());
      expect(validateNoteTitle('   \n'), isA<ValidationFailure>());
    });

    test('menerima judul berisi teks', () {
      expect(validateNoteTitle('  Belanja '), isNull);
    });
  });

  group('AddNote', () {
    test('menyimpan judul dan isi yang sudah di-trim', () async {
      final repo = FakeNoteRepository();
      final result = await AddNote(repo)(title: '  Belanja ', body: ' susu ');
      expect(result.failure, isNull);
      expect(repo.items.single.title, 'Belanja');
      expect(repo.items.single.body, 'susu');
    });

    test('judul kosong menghasilkan ValidationFailure', () async {
      final result = await AddNote(FakeNoteRepository())(title: ' ');
      expect(result.failure, isA<ValidationFailure>());
      expect(result.note, isNull);
    });
  });

  group('UpdateNote', () {
    final original = Note(id: 1, title: 'Lama', updatedAt: DateTime(2026, 9));

    test('judul kosong ditolak sebelum repository disentuh', () async {
      final repo = FakeNoteRepository(items: [original]);
      final failure = await UpdateNote(repo)(
        Note(id: 1, title: '  ', updatedAt: original.updatedAt),
      );
      expect(failure, isA<ValidationFailure>());
      expect(repo.items.single.title, 'Lama');
    });

    test('judul valid di-trim dan ditandai dirty', () async {
      final repo = FakeNoteRepository(items: [original]);
      final failure = await UpdateNote(repo)(
        Note(id: 1, title: ' Baru ', updatedAt: original.updatedAt),
      );
      expect(failure, isNull);
      expect(repo.items.single.title, 'Baru');
      expect(repo.items.single.dirty, isTrue);
    });
  });

  group('dialog catatan baru', () {
    Future<FakeNoteRepository> openDialog(WidgetTester tester) async {
      final repo = FakeNoteRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [noteRepositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(home: NotesPage()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      return repo;
    }

    testWidgets('judul kosong menampilkan error dan dialog tetap terbuka', (
      tester,
    ) async {
      final repo = await openDialog(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Isi'), 'tanpa');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Judul catatan harus diisi.'), findsOneWidget);
      expect(find.text('Catatan baru'), findsOneWidget);
      expect(repo.items, isEmpty);
    });

    testWidgets('error hilang saat judul diketik lalu catatan tersimpan', (
      tester,
    ) async {
      final repo = await openDialog(tester);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Judul'), 'Tugas');
      await tester.pump();
      expect(find.text('Judul catatan harus diisi.'), findsNothing);

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan baru'), findsNothing);
      expect(repo.items.single.title, 'Tugas');
      expect(find.text('Tugas'), findsOneWidget);
    });
  });
}
