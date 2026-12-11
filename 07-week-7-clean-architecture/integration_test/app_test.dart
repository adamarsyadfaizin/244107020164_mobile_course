// Test integrasi alur utama Offline Notes di perangkat/emulator:
// tambah (termasuk input tidak valid) → cari → edit di halaman detail →
// sinkronkan → hapus, lalu memeriksa isi SQLite sungguhan.
//
// Semua bagian asli bekerja bersama: GoRouter, Riverpod, use case,
// NoteRepositoryImpl, dan SQLite di perangkat. Hanya dua hal yang diganti:
// - Database memakai file terpisah `it_notes.db` (dihapus di awal), sehingga
//   catatan asli pengguna di `offline_notes.db` tidak tersentuh.
// - Preferensi memakai fake supaya tema/waktu buka pengguna tidak berubah.
//
// Jalankan: flutter test integration_test/app_test.dart -d <device_id>
// Screenshot (opsional, lewat flutter drive):
//   flutter drive --driver=test_driver/integration_test.dart
//     --target=integration_test/app_test.dart --dart-define=SCREENSHOTS=true
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/data/local/db.dart';
import 'package:week5_offline_notes/features/notes/data/repositories/note_repository_impl.dart';
import 'package:week5_offline_notes/features/notes/domain/usecases/sync_notes.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';
import 'package:week5_offline_notes/features/settings/domain/repositories/prefs_repository.dart';
import 'package:week5_offline_notes/features/settings/presentation/providers/settings_providers.dart';
import 'package:week5_offline_notes/main.dart';

const _dbFile = 'it_notes.db';
const _screenshots = bool.fromEnvironment('SCREENSHOTS');

class _MemoryPrefs implements PrefsRepository {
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

/// Memompa frame sampai [finder] menemukan widget, atau gagal setelah
/// [timeout]. Menunggu kondisi, bukan jeda tetap: selesai secepat aplikasinya.
Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Tidak muncul dalam ${timeout.inSeconds} detik: $finder');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  var surfaceConverted = false;
  Future<void> shot(
    WidgetTester tester,
    String name, {
    bool settle = true,
  }) async {
    if (!_screenshots) return;
    // Android: permukaan cukup dikonversi sekali per test.
    if (!surfaceConverted) {
      await binding.convertFlutterSurfaceToImage();
      surfaceConverted = true;
    }
    // settle: false untuk memotret keadaan yang sedang beranimasi (spinner).
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // Binding integrasi hanya merender saat dipompa; beberapa frame
      // berturut-turut agar busur spinner sudah memanjang.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }
    await binding.takeScreenshot(name);
  }

  setUpAll(() async {
    await deleteDatabase(p.join(await getDatabasesPath(), _dbFile));
  });

  testWidgets('pengguna menambah, mencari, mengedit, menyinkronkan, lalu '
      'menghapus catatan', (tester) async {
    final repository = NoteRepositoryImpl(() => openNotesDb(fileName: _dbFile));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          noteRepositoryProvider.overrideWithValue(repository),
          prefsRepositoryProvider.overrideWithValue(_MemoryPrefs()),
          // Hanya saat memotret: upload diperpanjang agar spinner sempat
          // difoto. Run biasa (flutter test) memakai upload asli 1 detik.
          if (_screenshots)
            syncNotesProvider.overrideWithValue(
              SyncNotes(
                repository,
                upload: () => Future<void>.delayed(const Duration(seconds: 3)),
              ),
            ),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Tampilan awal: database kosong.
    expect(find.text('Belum ada catatan.'), findsOneWidget);
    expect(find.text('0 dirty'), findsOneWidget);

    // 2. Input tidak valid: judul hanya spasi ditolak, dialog tetap terbuka.
    await tester.tap(find.byKey(const Key('add-note-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('note-title-field')), '   ');
    await tester.tap(find.byKey(const Key('save-note-button')));
    await tester.pumpAndSettle();
    expect(find.text('Judul catatan harus diisi.'), findsOneWidget);
    expect(find.text('Catatan baru'), findsOneWidget);
    await shot(tester, '01-judul-kosong-ditolak');

    // 3. Tambah dua catatan yang valid.
    await tester.enterText(
      find.byKey(const Key('note-title-field')),
      'Belanja mingguan',
    );
    await tester.enterText(
      find.byKey(const Key('note-body-field')),
      'Telur, beras, minyak',
    );
    await tester.tap(find.byKey(const Key('save-note-button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('add-note-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('note-title-field')),
      'Rapat tim',
    );
    await tester.tap(find.byKey(const Key('save-note-button')));
    await tester.pumpAndSettle();

    expect(find.text('Belanja mingguan'), findsOneWidget);
    expect(find.text('Rapat tim'), findsOneWidget);
    expect(find.text('Belum tersinkron'), findsNWidgets(2));
    expect(find.text('2 dirty'), findsOneWidget);
    await shot(tester, '02-dua-catatan-dirty');

    // 4. Cari berdasarkan judul (tidak peka huruf besar/kecil).
    await tester.enterText(find.byType(TextField).first, 'RAPAT');
    await tester.pumpAndSettle();
    expect(find.text('Rapat tim'), findsOneWidget);
    expect(find.text('Belanja mingguan'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();

    // 5. Edit lewat halaman detail (GoRouter /note/:id).
    await tester.tap(find.text('Belanja mingguan'));
    await tester.pumpAndSettle();
    expect(find.text('Simpan perubahan'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Belanja bulanan');
    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();
    expect(find.text('Catatan diperbarui.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Belanja bulanan'), findsOneWidget);
    expect(find.text('Belanja mingguan'), findsNothing);

    // 6. Sinkronkan. Upload simulasi berjalan 1 detik WAKTU NYATA di
    //    perangkat. Selama itu tombol harus menampilkan spinner dan nonaktif
    //    (issue #25), lalu ditunggu sampai hasilnya terlihat, dengan batas
    //    waktu, bukan jeda tetap.
    final syncButton = find.byKey(const Key('sync-button'));
    await tester.tap(syncButton);
    await tester.pump();
    expect(
      find.descendant(
        of: syncButton,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(tester.widget<IconButton>(syncButton).onPressed, isNull);
    await shot(tester, '03-sedang-sinkron', settle: false);
    await _pumpUntilFound(
      tester,
      find.text('2 catatan berhasil disinkronkan.'),
    );
    expect(find.text('2 catatan berhasil disinkronkan.'), findsOneWidget);
    expect(find.text('0 dirty'), findsOneWidget);
    expect(find.text('Belum tersinkron'), findsNothing);
    await shot(tester, '04-tersinkron');

    // 7. Hapus "Rapat tim".
    final rapatTile = find.ancestor(
      of: find.text('Rapat tim'),
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(of: rapatTile, matching: find.byTooltip('Hapus catatan')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rapat tim'), findsNothing);
    expect(find.text('Belanja bulanan'), findsOneWidget);
    await shot(tester, '05-setelah-hapus');

    // 8. Data benar-benar tersimpan di SQLite perangkat, bukan hanya di UI.
    final stored = await repository.fetchNotes();
    expect(stored.failure, isNull);
    expect(stored.notes.map((n) => n.title), ['Belanja bulanan']);
    expect(stored.notes.single.body, 'Telur, beras, minyak');
    expect(stored.notes.single.dirty, isFalse);
  });
}
