Review kode search Flutter ini sebagai senior dev.
Konteks: feature-first (presentation->domain<-data),
Riverpod, SQLite + Dio.
Fokus: kebenaran, arsitektur, test. Abaikan style.
Beri 3 temuan + level blocker/saran + alasan.

Versi: Flutter 3.47.1, Dart ^3.13.1, flutter_riverpod ^3.0.0 (terkunci 3.4.3). `notesProvider` adalah AsyncNotifierProvider<NotesNotifier, List<Note>> dengan method refresh()/delete(); `FakeNoteRepository` ada di test/fakes.

`lib/features/notes/domain/usecases/search_notes.dart`:
```dart
import '../entities/note.dart';

/// Menyaring catatan berdasarkan judul, tidak peka huruf besar/kecil.
/// Query kosong (atau hanya spasi) mengembalikan semua catatan.
List<Note> filterNotesByTitle(List<Note> notes, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return notes;
  return notes.where((n) => n.title.toLowerCase().contains(q)).toList();
}
```

`lib/features/notes/presentation/providers/notes_providers.dart (bagian search)`:
```dart
class NotesQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) => state = value;
}

final notesQueryProvider = NotifierProvider<NotesQueryNotifier, String>(
  NotesQueryNotifier.new,
);

/// Catatan yang tampil setelah difilter query, plus jumlah total catatan
/// agar UI bisa membedakan "belum ada catatan" dan "tidak ada hasil".
typedef VisibleNotes = ({List<Note> notes, int total, String query});

final visibleNotesProvider = Provider<AsyncValue<VisibleNotes>>((ref) {
  final query = ref.watch(notesQueryProvider);
  return ref
      .watch(notesProvider)
      .whenData(
        (all) => (
          notes: filterNotesByTitle(all, query),
          total: all.length,
          query: query.trim(),
        ),
      );
});
```

`lib/features/notes/presentation/widgets/note_search_field.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/notes_providers.dart';

/// Kolom cari judul. Teks awalnya diambil dari [notesQueryProvider] agar
/// kolom dan daftar tidak pernah berbeda saat halaman dibangun ulang.
class NoteSearchField extends ConsumerStatefulWidget {
  const NoteSearchField({super.key});

  @override
  ConsumerState<NoteSearchField> createState() => _NoteSearchFieldState();
}

class _NoteSearchFieldState extends ConsumerState<NoteSearchField> {
  late final _controller = TextEditingController(
    text: ref.read(notesQueryProvider),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    child: TextField(
      controller: _controller,
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.search),
        hintText: 'Cari judul catatan',
        border: OutlineInputBorder(),
      ),
      onChanged: ref.read(notesQueryProvider.notifier).set,
    ),
  );
}
```

`lib/features/notes/presentation/pages/notes_page.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_providers.dart';
import '../../../../core/failures.dart';
import '../../domain/entities/note.dart';
import '../providers/notes_providers.dart';
import '../widgets/add_note_dialog.dart';
import '../widgets/note_search_field.dart';
import '../widgets/note_tile.dart';

class NotesPage extends ConsumerWidget {
  const NotesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dirtyCount = ref.watch(notesSyncProvider).value ?? 0;
    final forceOffline = ref.watch(forceOfflineProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline Notes'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Chip(label: Text('$dirtyCount dirty')),
          ),
          IconButton(
            tooltip: 'Sinkronkan',
            icon: const Icon(Icons.sync),
            onPressed: () => _synchronize(context, ref, forceOffline),
          ),
        ],
      ),
      body: const Column(
        children: [
          NoteSearchField(),
          Expanded(child: _NotesBody()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddDialog(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _showAddDialog(BuildContext context) =>
      showDialog<void>(context: context, builder: (_) => const AddNoteDialog());

  Future<void> _synchronize(
    BuildContext context,
    WidgetRef ref,
    bool forceOffline,
  ) async {
    if (forceOffline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mode offline aktif. Sinkronisasi ditunda.'),
        ),
      );
      return;
    }
    int count;
    try {
      count = await ref.read(notesSyncProvider.notifier).synchronize();
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failureMessage(error))));
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$count catatan berhasil disinkronkan.')),
    );
  }
}

class _NotesBody extends ConsumerWidget {
  const _NotesBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(visibleNotesProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(failureMessage(error)),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref.invalidate(notesProvider),
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
          data: (view) {
            if (view.total == 0) {
              return const Center(child: Text('Belum ada catatan.'));
            }
            if (view.notes.isEmpty) {
              return Center(
                child: Text('Tidak ada hasil untuk "${view.query}".'),
              );
            }
            return _NotesList(notes: view.notes);
          },
        );
  }
}

class _NotesList extends ConsumerWidget {
  const _NotesList({required this.notes});

  final List<Note> notes;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
    onRefresh: () => ref.read(notesProvider.notifier).refresh(),
    child: ListView.builder(
      itemCount: notes.length,
      itemBuilder: (context, index) {
        final note = notes[index];
        return NoteTile(
          note: note,
          onDelete: note.id == null
              ? () {}
              : () async {
                  await ref.read(notesProvider.notifier).delete(note.id!);
                  ref.invalidate(notesSyncProvider);
                },
        );
      },
    ),
  );
}
```

`test/search_filter_test.dart`:
```dart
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
```

`test/notes_search_widget_test.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/presentation/pages/notes_page.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';

import 'fakes/fake_note_repository.dart';

Note _note(int id, String title) =>
    Note(id: id, title: title, updatedAt: DateTime(2026, 1, 1));

Widget _app(FakeNoteRepository repo, {Widget home = const NotesPage()}) =>
    ProviderScope(
      overrides: [noteRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(home: home),
    );

Future<void> _pump(WidgetTester tester, List<Note> items) async {
  await tester.pumpWidget(_app(FakeNoteRepository(items: items)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('mengetik menyaring daftar lalu pulih saat dikosongkan', (
    tester,
  ) async {
    await _pump(tester, [_note(1, 'Belanja Mingguan'), _note(2, 'Rapat Tim')]);

    await tester.enterText(find.byType(TextField), 'RAPAT');
    await tester.pump();
    expect(find.text('Rapat Tim'), findsOneWidget);
    expect(find.text('Belanja Mingguan'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.text('Belanja Mingguan'), findsOneWidget);
    expect(find.text('Rapat Tim'), findsOneWidget);
  });

  testWidgets('query tak cocok menampilkan empty state hasil pencarian', (
    tester,
  ) async {
    await _pump(tester, [_note(1, 'Belanja Mingguan')]);

    await tester.enterText(find.byType(TextField), '  zzz ');
    await tester.pump();

    expect(find.text('Tidak ada hasil untuk "zzz".'), findsOneWidget);
    expect(find.text('Belum ada catatan.'), findsNothing);
  });

  testWidgets('tanpa catatan sama sekali tetap tampil Belum ada catatan', (
    tester,
  ) async {
    await _pump(tester, const []);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();

    expect(find.text('Belum ada catatan.'), findsOneWidget);
    expect(find.textContaining('Tidak ada hasil'), findsNothing);
  });

  testWidgets('kolom cari tetap sinkron dengan query saat halaman dibangun '
      'ulang', (tester) async {
    final repo = FakeNoteRepository(
      items: [_note(1, 'Rapat Tim'), _note(2, 'Belanja Mingguan')],
    );
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'rapat');
    await tester.pump();

    // NotesPage dilepas lalu dipasang lagi; ProviderScope (query) tetap.
    await tester.pumpWidget(_app(repo, home: const SizedBox()));
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    // Daftar masih tersaring "rapat", jadi kolom cari harus menampilkannya.
    expect(find.text('Belanja Mingguan'), findsNothing);
    expect(find.widgetWithText(TextField, 'rapat'), findsOneWidget);
  });
}
```
