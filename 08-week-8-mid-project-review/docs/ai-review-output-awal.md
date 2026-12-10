# Output awal AI review (mentah, belum diverifikasi)

- **Model:** Claude Sonnet (subagent `general-purpose`, read-only), dijalankan 10 Desember 2026
- **Input:** diff PR #5 (`git diff develop...feature/2-notes-title-validation`) + akses baca ke `lib/` dan `test/`
- **Prompt:** lihat [`ai-review-vs-keputusan.md`](ai-review-vs-keputusan.md#prompt)

Teks di bawah disalin apa adanya dari jawaban AI. Verifikasi dan keputusan final ada di [`ai-review-vs-keputusan.md`](ai-review-vs-keputusan.md).

---

## Review PR: validasi judul kosong + test

**1. Invalidasi `notesSyncProvider` dilewati bila widget sudah ter-unmount (regresi)**
- **Level:** blocker
- **File:** `lib/features/notes/presentation/widgets/add_note_dialog.dart:82-84` dan `lib/features/notes/presentation/pages/note_detail_page.dart:93,104-105`
- **Alasan:**
  - Kode lama di `NotesPage` memakai `ref` milik halaman, yang tetap hidup. Sekarang `ref` milik dialog atau form detail, dan `if (!mounted) return;` berada sebelum `invalidate`.
  - `AlertDialog` bisa ditutup dengan tap di luar dialog (`barrierDismissible` default `true`). Tombol `Batal` memang dikunci saat `_saving`, tetapi barrier tidak.
  - Pengguna bisa menutup dialog saat simpan berjalan. Catatan tetap tersimpan lewat `notifier.add`, tetapi `notesSyncProvider` tidak di-invalidate. Badge jumlah catatan dirty/pending sync jadi basi.
  - Hal yang sama terjadi di halaman detail bila pengguna menekan back saat `updateNote` berjalan. `noteDetailProvider` juga tidak di-invalidate.
  - Invalidasi adalah efek samping data, bukan urusan UI, jadi seharusnya berada di notifier.
- **Usulan:**
```dart
// notes_providers.dart
Future<Failure?> add({required String title, String body = ''}) async {
  final result = await ref.read(addNoteProvider)(title: title, body: body);
  if (result.failure != null) return result.failure;
  ref.invalidate(notesSyncProvider);
  await refresh();
  return null;
}

Future<Failure?> updateNote(Note note) async {
  final failure = await ref.read(updateNoteProvider)(note);
  if (failure != null) return failure;
  ref
    ..invalidate(notesSyncProvider)
    ..invalidate(noteDetailProvider(note.id!));
  await refresh();
  return null;
}

// add_note_dialog.dart: cukup
if (!mounted) return;
if (failure == null) { Navigator.pop(context); return; }
// dan opsional: AlertDialog sebagai dialog yang tidak bisa di-dismiss saat menyimpan
// showDialog(barrierDismissible: false, ...) atau PopScope(canPop: !_saving, ...)
```

**2. Mapping `ValidationFailure` ke field judul bersifat implisit, dan `ValidationFailure` bocor dari `core` tanpa info field**
- **Level:** saran
- **File:** `lib/core/failures.dart:16`, `add_note_dialog.dart:90`, `note_detail_page.dart:94`
- **Alasan:**
  - UI memetakan setiap `ValidationFailure` ke `errorText` field **judul**. Hari ini hanya ada satu aturan, jadi benar.
  - Begitu domain menambah aturan lain (misalnya panjang isi, judul maksimum), pesannya akan salah tampil di bawah judul. Compiler tidak akan memperingatkan.
  - Kontrak "field mana" tidak dimodelkan di domain.
  - Untuk saat ini `UpdateNote` juga tidak memvalidasi `note.id == null`. Itu jatuh ke `LocalFailure` di repository impl, jadi kontraknya tidak seragam.
- **Usulan:**
```dart
enum NoteField { title, body }

class ValidationFailure extends Failure {
  const ValidationFailure(super.message, {required this.field});
  final NoteField field;
}

// validator
return const ValidationFailure('Judul catatan harus diisi.', field: NoteField.title);

// UI
if (failure is ValidationFailure && failure.field == NoteField.title) {
  _titleError = failure.message;
} else {
  _saveError = failure.message;
}
```
Taruh enum field di `domain/`, bukan `core/`, bila tidak dipakai fitur lain.

**3. Perlakuan kegagalan tulis tidak konsisten: `add` dan `updateNote` tidak lagi merusak state list, tetapi `delete` dan `refresh` masih begitu**
- **Level:** saran
- **File:** `lib/features/notes/presentation/providers/notes_providers.dart:58-65` dan `:67-72`
- **Alasan:**
  - Komentar PR menyatakan "daftar catatan yang sudah tampil tidak diganti menjadi error". Itu hanya berlaku untuk `add` dan `updateNote`.
  - `delete` yang gagal masih mengganti `state` menjadi `AsyncError`, sehingga seluruh daftar berubah jadi layar error.
  - `refresh()` selalu memasang `AsyncLoading` dulu. Setelah simpan sukses, daftar berkedip jadi spinner dan semua data lama hilang.
  - Kalau `refresh()` gagal setelah tulis sukses, `add` tetap mengembalikan `null` dan dialog menutup. Pengguna melihat layar error tanpa tahu catatan sebenarnya sudah tersimpan.
  - Pola yang dipakai bukan konvensi Riverpod. Gunakan `AsyncValue.guard` atau `copyWithPrevious`.
- **Usulan:**
```dart
Future<Failure?> delete(int id) async {
  final failure = await ref.read(noteRepositoryProvider).deleteNote(id);
  if (failure != null) return failure; // UI tampilkan SnackBar
  await refresh();
  return null;
}

Future<void> refresh() async {
  final result = await ref.read(getNotesProvider)();
  if (result.failure != null) {
    state = AsyncError<List<Note>>(result.failure!, StackTrace.current)
        .copyWithPrevious(state); // pertahankan data lama
    return;
  }
  state = AsyncData(result.notes);
}
```

**4. Halaman detail tidak punya guard double-submit dan tidak ada test untuk jalur error-nya**
- **Level:** saran
- **File:** `lib/features/notes/presentation/pages/note_detail_page.dart:81-107` dan `test/validate_note_test.dart` (tidak ada grup untuk halaman detail)
- **Alasan:**
  - Dialog punya `_saving`, tetapi `_save()` di halaman detail tidak. Tap ganda pada `Simpan perubahan` memicu dua kali `updateNote`, dua kali `refresh()` yang saling balapan, dan dua SnackBar.
  - Commit PR menyebut "dan halaman detail", tetapi test widget hanya mencakup dialog tambah. Perubahan di halaman detail tidak diuji: error judul kosong, error hilang saat mengetik, dan SnackBar untuk `LocalFailure`.
  - Jalur `_saveError` pada dialog (kegagalan non-validasi) juga tidak diuji.
- **Usulan:**
```dart
bool _saving = false;
...
FilledButton(
  onPressed: _saving ? null : _save,
  child: const Text('Simpan perubahan'),
),
...
Future<void> _save() async {
  setState(() => _saving = true);
  final failure = await ref.read(notesProvider.notifier).updateNote(/* ... */);
  if (!mounted) return;
  setState(() => _saving = false);
  ...
}
```
```dart
testWidgets('detail: judul dikosongkan menampilkan error, tidak menyimpan', (tester) async {
  final repo = FakeNoteRepository(items: [Note(id: 1, title: 'Lama', updatedAt: DateTime(2026, 9))]);
  await tester.pumpWidget(ProviderScope(
    overrides: [noteRepositoryProvider.overrideWithValue(repo)],
    child: const MaterialApp(home: NoteDetailPage(id: 1)),
  ));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextField, 'Judul'), '  ');
  await tester.tap(find.text('Simpan perubahan'));
  await tester.pumpAndSettle();
  expect(find.text('Judul catatan harus diisi.'), findsOneWidget);
  expect(repo.items.single.title, 'Lama');
});
```

**5. Fake repository tidak bisa menyimulasikan kegagalan tulis, sehingga kontrak "kegagalan dikembalikan, state tidak jadi error" tidak teruji**
- **Level:** saran
- **File:** `test/fakes/fake_note_repository.dart:30-55` dan `test/validate_note_test.dart:427-464`
- **Alasan:**
  - `fail` hanya memengaruhi `fetchNotes`. `addNote` dan `updateNote` selalu sukses, jadi tidak ada test untuk perubahan perilaku paling berisiko di PR ini, yaitu `NotesNotifier.add/updateNote` yang kini mengembalikan `Failure?` tanpa menyentuh `state`.
  - Test `UpdateNote` memakai `FakeNoteRepository` yang menyimpan objek apa adanya. Itu cukup untuk memeriksa trim dan `dirty`, tetapi tidak memeriksa bahwa repository tidak dipanggil. Test hanya memeriksa judul tidak berubah. Pemanggilan repository dengan nilai yang sama persis tidak terdeteksi.
  - Test notifier-level dengan `ProviderContainer` murah dibuat dan menjaga kontrak poin 1 dan 3.
- **Usulan:**
```dart
// fake
FakeNoteRepository({List<Note> items = const [], this.fail = false, this.failWrites = false})
...
final bool failWrites;
int writeCalls = 0;

@override
Future<Failure?> updateNote(Note note) async {
  writeCalls++;
  if (failWrites) return const LocalFailure('Gagal memperbarui catatan.');
  ...
}

// test
test('updateNote gagal: failure dikembalikan, list tetap AsyncData', () async {
  final repo = FakeNoteRepository(
    items: [Note(id: 1, title: 'A', updatedAt: DateTime(2026, 9))],
    failWrites: true,
  );
  final container = ProviderContainer(
    overrides: [noteRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(container.dispose);
  await container.read(notesProvider.future);

  final failure = await container.read(notesProvider.notifier)
      .updateNote(Note(id: 1, title: 'B', updatedAt: DateTime(2026, 9)));

  expect(failure, isA<LocalFailure>());
  expect(container.read(notesProvider).hasValue, isTrue);
});

test('judul kosong tidak menyentuh repository', () async {
  final repo = FakeNoteRepository();
  await UpdateNote(repo)(Note(id: 1, title: ' ', updatedAt: DateTime(2026, 9)));
  expect(repo.writeCalls, 0);
});
```
