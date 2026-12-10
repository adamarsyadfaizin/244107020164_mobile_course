import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/domain/usecases/add_note.dart';
import 'package:week5_offline_notes/features/notes/domain/usecases/update_note.dart';
import 'package:week5_offline_notes/features/notes/domain/validators/note_title.dart';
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
  });

  group('UpdateNote', () {
    final original = Note(id: 1, title: 'Lama', updatedAt: DateTime(2026, 9));

    test('judul kosong ditolak sebelum repository disentuh', () async {
      final repo = FakeNoteRepository(items: [original]);
      final failure = await UpdateNote(repo)(
        Note(id: 1, title: '  ', updatedAt: original.updatedAt),
      );
      expect(failure, isA<ValidationFailure>());
      expect(repo.writeCalls, 0);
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

  group('NotesNotifier', () {
    test('tulis gagal: Failure dikembalikan, daftar tetap tampil', () async {
      final repo = FakeNoteRepository(
        items: [Note(id: 1, title: 'A', updatedAt: DateTime(2026, 9))],
        failWrites: true,
      );
      final container = ProviderContainer(
        overrides: [noteRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      await container.read(notesProvider.future);

      final notifier = container.read(notesProvider.notifier);
      expect(await notifier.add(title: 'B'), isA<LocalFailure>());
      expect(
        await notifier.updateNote(
          Note(id: 1, title: 'C', updatedAt: DateTime(2026, 9)),
        ),
        isA<LocalFailure>(),
      );
      expect(container.read(notesProvider).value?.single.title, 'A');
    });
  });
}
