# Pencarian catatan berdasarkan judul

Saya hanya membaca file prompt dan tidak menjalankan apa pun, jadi kode di bawah belum dikompilasi atau diuji.

**Pendekatan**
- Logika filter berupa fungsi murni di domain. Fungsi ini tidak mengimpor Flutter, sqflite, atau dio.
- Teks pencarian disimpan di `NotifierProvider<String>`. Riverpod 3 tidak punya `StateProvider` di API utama.
- Filter dijalankan di memori pada hasil `notesProvider`. Tidak ada SQLite yang dipanggil dari widget, dan kontrak repository serta folder `data/` tidak berubah.
- `TextField` berada di luar `notesAsync.when` di dalam `Column`. Saat daftar berpindah ke loading setelah `refresh()`, field tidak dibangun ulang dan teks serta fokusnya tetap.
- Query kosong atau hanya spasi menampilkan semua catatan.
- "Belum ada catatan." tampil jika repository kosong. "Tidak ada hasil untuk ..." tampil jika catatan ada tetapi tidak ada yang cocok.

## Kode produksi

Perkiraan tambahan sekitar 40 baris, di bawah batas 80.

### 1. `lib/features/notes/domain/usecases/search_notes.dart` (baru)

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

### 2. `lib/features/notes/presentation/providers/notes_providers.dart` (tambahkan di bagian bawah file)

Tidak ada import baru dan bagian atas file tidak berubah.

```dart
class NotesQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) => state = value;
}

final notesQueryProvider = NotifierProvider<NotesQueryNotifier, String>(
  NotesQueryNotifier.new,
);
```

### 3. `lib/features/notes/presentation/pages/notes_page.dart` (isi lengkap)

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_providers.dart';
import '../../../../core/failures.dart';
import '../../domain/usecases/search_notes.dart';
import '../providers/notes_providers.dart';
import '../widgets/add_note_dialog.dart';
import '../widgets/note_tile.dart';

class NotesPage extends ConsumerWidget {
  const NotesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notesAsync = ref.watch(notesProvider);
    final query = ref.watch(notesQueryProvider);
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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Cari judul catatan',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) =>
                  ref.read(notesQueryProvider.notifier).set(value),
            ),
          ),
          Expanded(
            child: notesAsync.when(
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
              data: (notes) {
                if (notes.isEmpty) {
                  return const Center(child: Text('Belum ada catatan.'));
                }
                final shown = filterNotesByTitle(notes, query);
                if (shown.isEmpty) {
                  return Center(
                    child: Text('Tidak ada hasil untuk "${query.trim()}".'),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () => ref.read(notesProvider.notifier).refresh(),
                  child: ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (context, index) {
                      final note = shown[index];
                      return NoteTile(
                        note: note,
                        onDelete: note.id == null
                            ? () {}
                            : () async {
                                await ref
                                    .read(notesProvider.notifier)
                                    .delete(note.id!);
                                ref.invalidate(notesSyncProvider);
                              },
                      );
                    },
                  ),
                );
              },
            ),
          ),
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
```

## Test (3 test case)

Asumsi yang perlu Anda cek:
- `FakeNoteRepository(items: [...])` menerima `List<Note>`.
- `notesSyncProvider` dan `forceOfflineProvider` bisa dibangun hanya dengan override `noteRepositoryProvider`.
- Jika `app_providers.dart` memakai `SharedPreferences`, tambahkan override-nya atau panggil `SharedPreferences.setMockInitialValues({})`.
- Sesuaikan path import `fake_note_repository.dart` dengan nama package Anda.

### `test/features/notes/search_notes_test.dart`

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Ganti <nama_package> dengan nama di pubspec.yaml.
import 'package:<nama_package>/features/notes/domain/entities/note.dart';
import 'package:<nama_package>/features/notes/domain/usecases/search_notes.dart';
import 'package:<nama_package>/features/notes/presentation/pages/notes_page.dart';
import 'package:<nama_package>/features/notes/presentation/providers/notes_providers.dart';

import '../../fakes/fake_note_repository.dart';

Note _note(int id, String title) =>
    Note(id: id, title: title, updatedAt: DateTime(2026, 1, 1));

Future<void> _pump(WidgetTester tester, List<Note> items) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        noteRepositoryProvider.overrideWithValue(
          FakeNoteRepository(items: items),
        ),
      ],
      child: const MaterialApp(home: NotesPage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // Test 1 (unit): tidak peka huruf besar/kecil, query kosong = semua.
  test('filterNotesByTitle: case-insensitive dan query kosong tampilkan semua',
      () {
    final notes = [_note(1, 'Belanja Mingguan'), _note(2, 'Rapat Tim')];

    expect(filterNotesByTitle(notes, 'bELAnja').map((n) => n.id), [1]);
    expect(filterNotesByTitle(notes, ''), notes);
    expect(filterNotesByTitle(notes, '   '), notes);
    expect(filterNotesByTitle(notes, 'xyz'), isEmpty);
  });

  // Test 2 (widget): mengetik menyaring daftar, mengosongkan memulihkannya.
  testWidgets('mengetik di kolom cari menyaring daftar lalu pulih saat dikosongkan',
      (tester) async {
    await _pump(tester, [_note(1, 'Belanja Mingguan'), _note(2, 'Rapat Tim')]);
    expect(find.text('Belanja Mingguan'), findsOneWidget);
    expect(find.text('Rapat Tim'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'RAPAT');
    await tester.pump();
    expect(find.text('Rapat Tim'), findsOneWidget);
    expect(find.text('Belanja Mingguan'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.text('Belanja Mingguan'), findsOneWidget);
    expect(find.text('Rapat Tim'), findsOneWidget);
  });

  // Test 3 (widget): empty state "tidak ada hasil" berbeda dari "belum ada".
  testWidgets('empty state tidak ada hasil berbeda dari belum ada catatan',
      (tester) async {
    await _pump(tester, [_note(1, 'Belanja Mingguan')]);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.textContaining('Tidak ada hasil'), findsOneWidget);
    expect(find.text('Belum ada catatan.'), findsNothing);

    // Repository kosong tetap menampilkan pesan lama.
    await _pump(tester, const []);
    expect(find.text('Belum ada catatan.'), findsOneWidget);
    expect(find.textContaining('Tidak ada hasil'), findsNothing);
  });
}
```

Di Test 3, `_pump` kedua memasang `ProviderScope` baru dengan override lain. Itu bisa menyisakan state query dari pump pertama jika scope dipakai ulang. Jika tes gagal di bagian ini, pisahkan menjadi dua `testWidgets`.

## Cara uji manual

1. Jalankan `flutter test` lalu `flutter analyze` dan `dart format --set-exit-if-changed .`. Ketiganya harus lolos, sesuai CI.
2. Jalankan aplikasi dengan `flutter run`. Tambah beberapa catatan, misalnya "Belanja Mingguan", "Rapat Tim", dan "belanja bulanan".
3. Ketik `belanja`. Dua catatan "belanja" muncul dan "Rapat Tim" hilang. Ketik `BELANJA`, hasilnya harus sama.
4. Hapus semua teks di kolom cari, lalu ketik hanya spasi. Semua catatan harus kembali tampil.
5. Ketik `zzz`. Muncul teks `Tidak ada hasil untuk "zzz".` dan bukan "Belum ada catatan.".
6. Dengan query `rapat` aktif, tambah catatan baru dari tombol +. Setelah daftar memuat ulang, kolom cari harus tetap berisi "rapat" dan fokusnya tidak hilang. Daftar tetap tersaring.
7. Hapus semua catatan. Sekarang muncul "Belum ada catatan.", bukan pesan "tidak ada hasil".
8. Dengan filter aktif, hapus catatan dari hasil filter dan tarik untuk refresh. Perilakunya harus tetap normal.
