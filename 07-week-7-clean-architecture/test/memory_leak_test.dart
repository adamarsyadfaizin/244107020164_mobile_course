// Memory profiling otomatis (Week 11 langkah 5): buka detail lalu kembali
// 5 kali, lalu leak_tracker memeriksa objek yang tidak di-dispose
// (TextEditingController, ScrollController, listener, dll.).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/features/assistant/presentation/providers/assistant_providers.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';
import 'package:week5_offline_notes/features/notes/presentation/widgets/note_tile.dart';
import 'package:week5_offline_notes/features/settings/domain/repositories/prefs_repository.dart';
import 'package:week5_offline_notes/features/settings/presentation/providers/settings_providers.dart';
import 'package:week5_offline_notes/main.dart';

import 'fakes/fake_assistant.dart';
import 'fakes/fake_note_repository.dart';

class _Prefs implements PrefsRepository {
  @override
  Future<({bool value, Failure? failure})> getDarkMode() async =>
      (value: false, failure: null);
  @override
  Future<({String? value, Failure? failure})> getLastOpened() async =>
      (value: null, failure: null);
  @override
  Future<Failure?> markOpenedNow() async => null;
  @override
  Future<Failure?> setDarkMode(bool value) async => null;
}

Widget _app() => ProviderScope(
  overrides: [
    noteRepositoryProvider.overrideWithValue(
      FakeNoteRepository(
        items: [
          for (var i = 1; i <= 20; i++)
            Note(
              id: i,
              title: 'Catatan $i',
              body: 'Isi $i',
              updatedAt: DateTime(2026, 12, 1),
            ),
        ],
      ),
    ),
    prefsRepositoryProvider.overrideWithValue(_Prefs()),
    apiKeyRepositoryProvider.overrideWithValue(FakeApiKeyRepository()),
    assistantUsageRepositoryProvider.overrideWithValue(FakeUsageRepository()),
  ],
  child: const MyApp(),
);

void main() {
  // Tanpa ini parameter experimentalLeakTesting diam-diam tidak aktif
  // (terbukti: kontrol negatif tanpa dispose() tetap lulus).
  LeakTesting.enable();

  testWidgets(
    'buka detail lalu kembali 5x tidak meninggalkan objek yang lupa di-dispose',
    // GoRouter global di lib/router.dart hidup sepanjang umur aplikasi
    // (singleton), jadi memang tidak pernah di-dispose; bukan kebocoran per
    // navigasi. Semua kelas lain dilacak.
    experimentalLeakTesting: LeakTesting.settings.withTrackedAll().withIgnored(
      classes: ['GoRouterDelegate', 'GoRouteInformationProvider'],
    ),
    (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byType(NoteTile).at(i));
        await tester.pumpAndSettle();
        expect(find.text('Simpan perubahan'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(find.text('Simpan perubahan'), findsNothing);
    },
  );

  testWidgets('provider detail dilepas setelah halaman detail ditutup', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(NoteTile).first),
    );

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byType(NoteTile).at(i));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    // Ditemukan lewat diff heap DevTools: tanpa autoDispose setiap catatan
    // yang pernah dibuka tetap tersimpan sampai aplikasi ditutup.
    for (var id = 1; id <= 3; id++) {
      expect(
        container.exists(noteDetailProvider(id)),
        isFalse,
        reason: 'id $id',
      );
    }
  });
}
