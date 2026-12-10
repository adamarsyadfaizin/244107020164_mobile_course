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
