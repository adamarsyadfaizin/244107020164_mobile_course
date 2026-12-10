import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/domain/usecases/search_notes.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';

import 'fakes/fake_note_repository.dart';

Note _note(int id, String title) =>
    Note(id: id, title: title, updatedAt: DateTime(2026, 1, 1));

final _list = [
  _note(1, 'Belanja Mingguan'),
  _note(2, 'Rapat Tim'),
  _note(3, 'belanja bulanan'),
];

void main() {
  group('filterNotesByTitle', () {
    test('filter abaikan huruf besar/kecil', () {
      expect(filterNotesByTitle(_list, 'BELANJA').map((n) => n.id), [1, 3]);
    });

    test('spasi di awal/akhir query diabaikan', () {
      expect(filterNotesByTitle(_list, '  rapat ').map((n) => n.id), [2]);
    });

    test('query kosong atau hanya spasi mengembalikan semua', () {
      expect(filterNotesByTitle(_list, ''), hasLength(3));
      expect(filterNotesByTitle(_list, '   '), hasLength(3));
    });

    test('daftar kosong dan judul non-ASCII', () {
      expect(filterNotesByTitle(const [], 'apa saja'), isEmpty);
      final cafe = [_note(9, 'ÉCOLE Café')];
      expect(filterNotesByTitle(cafe, 'école café'), hasLength(1));
    });

    test('query tak cocok mengembalikan kosong', () {
      expect(filterNotesByTitle(_list, 'zzz-tak-ada'), isEmpty);
    });
  });

  test(
    'visibleNotesProvider memisahkan total catatan dan hasil filter',
    () async {
      final container = ProviderContainer(
        overrides: [
          noteRepositoryProvider.overrideWithValue(
            FakeNoteRepository(items: _list),
          ),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(visibleNotesProvider, (_, _) {});
      addTearDown(sub.close);
      await container.read(notesProvider.future);

      container.read(notesQueryProvider.notifier).set('belanja');
      expect(sub.read().value?.notes.map((n) => n.id), [1, 3]);

      container.read(notesQueryProvider.notifier).set('zzz');
      expect(sub.read().value?.notes, isEmpty);
      expect(sub.read().value?.total, 3);
    },
  );
}
