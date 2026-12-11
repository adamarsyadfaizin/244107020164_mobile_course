# Week 12: Testing & Quality Assurance (Offline Notes)

Fitur utama aplikasi Offline Notes (Week 5–11), yaitu **catatan: tambah, cari, edit, sinkronkan, hapus**, diuji berlapis dari logika sampai alur di perangkat. Tujuannya menemukan perilaku yang salah, bukan mengejar jumlah test. Suite ini menemukan **2 bug nyata** yang lolos dari 74 test sebelumnya, ditambah **1 masalah UX** (sinkron tanpa indikator, bisa terpicu ganda) yang ditemukan oleh test integrasi. Ketiganya dibuktikan dengan test merah lalu diperbaiki.

| | |
| --- | --- |
| Kode aktif | [`07-week-7-clean-architecture/`](../07-week-7-clean-architecture/) (proyek Flutter yang sama sejak Week 7) |
| Salinan test | [`test/`](test/): snapshot test baru/diubah untuk penilaian. Test yang dijalankan tetap di folder 07. |
| Bukti | [`docs/evidence/`](docs/evidence/): output analyze, test, integrasi, merah→hijau, uji mutasi, ringkasan coverage |
| Coverage | [`coverage/lcov.info`](coverage/lcov.info) |
| Issue | [#22](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/22) (suite + B1, B2), [#25](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/25) (indikator sinkron, B3) |
| Branch | `feature/22-testing` dan `fix/25-sync-indicator` → `develop` (squash) → rilis ke `main` |

## 1. Skenario perilaku

| # | Skenario | Jenis | Level test | File |
| --- | --- | --- | --- | --- |
| S1 | Judul kosong, hanya spasi, tab/baris baru, atau spasi tak terputus (U+00A0) ditolak; satu huruf atau emoji diterima | kasus tepi | unit | [`validate_note_test.dart`](../07-week-7-clean-architecture/test/validate_note_test.dart) |
| S2 | Catatan tersimpan di SQLite, terurut dari yang terakhir diubah, judul berisi `'; DROP TABLE` tersimpan apa adanya, `updated_at` rusak tetap terbaca | sukses + tepi | unit (SQLite in-memory) | [`note_repository_impl_test.dart`](../07-week-7-clean-architecture/test/note_repository_impl_test.dart) |
| S3 | Database gagal dibuka → setiap operasi mengembalikan pesan yang tepat, **bukan** daftar kosong diam-diam | kegagalan | unit | [`note_repository_impl_test.dart`](../07-week-7-clean-architecture/test/note_repository_impl_test.dart) |
| S4 | Sinkron: kirim semua yang dirty; mode offline menunda; tidak ada yang dirty → tidak upload; gagal di akhir → 0 + pesan; upload melempar exception → tidak ada yang ditandai terkirim | sukses + tepi + kegagalan | unit (fake) | [`sync_notes_test.dart`](../07-week-7-clean-architecture/test/sync_notes_test.dart) |
| S5 | **Catatan yang diedit selama upload tetap dirty** (bug B1) | regresi | unit (SQLite) | [`sync_notes_test.dart`](../07-week-7-clean-architecture/test/sync_notes_test.dart) |
| S6 | Halaman catatan: spinner lalu daftar; gagal muat → pesan + "Coba lagi" memulihkan; sinkron sukses/offline/gagal; chip tidak menjadi "0 dirty" saat sinkron gagal | tampilan + kegagalan | widget (fake) | [`notes_page_widget_test.dart`](../07-week-7-clean-architecture/test/notes_page_widget_test.dart) |
| S7 | **Hapus gagal: daftar tetap tampil dan pengguna diberi tahu** (bug B2) | regresi | widget (fake) | [`notes_page_widget_test.dart`](../07-week-7-clean-architecture/test/notes_page_widget_test.dart) |
| S8 | Alur utama: tambah (judul kosong ditolak) → cari → edit di detail → sinkronkan (spinner tampil) → hapus → isi SQLite perangkat diperiksa | alur end-to-end | **integrasi** (BlueStacks) | [`integration_test/app_test.dart`](../07-week-7-clean-architecture/integration_test/app_test.dart) |
| S9 | **Selama sinkron: tombol menampilkan spinner dan nonaktif; ketukan ganda hanya menjalankan 1 upload; tombol aktif lagi setelah gagal; menambah catatan di tengah sinkron tidak membuat spinner macet** (B3) | tampilan + tepi | widget (fake + `Completer`) | [`notes_page_widget_test.dart`](../07-week-7-clean-architecture/test/notes_page_widget_test.dart) |

Skenario dari minggu sebelumnya tetap dijalankan: validasi form tambah/edit, pencarian dan empty state, asisten AI, cache Bacaan, performa, dan leak test.

## 2. Susunan test suite

| Lapisan | Yang diuji | Dependensi diganti dengan | Test baru |
| --- | --- | --- | ---: |
| Unit: logika | `validateNoteTitle` (`group` + kasus tepi) | tidak ada (Dart murni) | 3 |
| Unit: data | `NoteRepositoryImpl` terhadap **SQLite sungguhan** in-memory (`sqflite_common_ffi`) dengan skema produksi `createNotesSchema` | file DB diganti DB di memori; DB rusak diganti `openDb` yang melempar | 14 |
| Unit: aturan bisnis | `SyncNotes` | `FakeNoteRepository` (sukses, `failCount`, `failMarkSynced`) dan `upload` yang bisa diganti | 7 |
| Widget | `NotesPage`: loading, data, error, sinkron (termasuk indikator dan ketukan ganda), hapus | `FakeNoteRepository` (`fail` bisa diubah di tengah test, `failDelete`) dan `SyncNotes(upload: ...)` yang instan atau ditahan `Completer` | 11 |
| Integrasi | Alur utama di perangkat: GoRouter + Riverpod + use case + SQLite asli | hanya DB (`it_notes.db` terpisah) dan preferensi | 1 |

Perubahan kecil agar kode **bisa diuji**, tanpa mengubah perilaku:
- `createNotesSchema` dipisah dari `openNotesDb`, sehingga test memakai skema yang sama persis dan tidak perlu menyalinnya.
- `SyncNotes(upload: ...)`: upload simulasi 1 detik menjadi dependensi yang bisa diganti.
- `Key` pada tombol tambah, field judul/isi, tombol simpan, dan tombol sinkron, serta tooltip "Hapus catatan" yang sekaligus menjadi label aksesibilitas.
- `FakeNoteRepository.markSyncedUpTo` kini benar-benar membersihkan flag dirty. Fake lama selalu mengembalikan `null` tanpa mengubah apa pun, sehingga tidak realistis.
- `FakeNoteRepository.addNote` kini memberi `updatedAt = DateTime.now()` seperti repository asli. Tanggal tetap 27-09-2026 membuat catatan yang ditambah *selama* sinkron dianggap lebih tua dari cutoff, sehingga fake ikut menandainya terkirim. Ini ditemukan oleh test S9.

## 3. Bug yang ditemukan

| # | Bug | Dampak bagi pengguna | Bukti merah | Perbaikan | Bukti hijau |
| --- | --- | --- | --- | --- | --- |
| **B1** | Sinkronisasi menandai **semua** catatan dirty sebagai terkirim di akhir, termasuk yang diedit **selama** upload | Editan itu tidak pernah terkirim ke server dan **hilang tanpa tanda** (*lost update*) | [`red-sync.txt`](docs/evidence/red-sync.txt): `Expected: <1> Actual: <0>` | `markAllSynced()` → `markSyncedUpTo(cutoff)`. Hanya catatan dengan `updated_at ≤` waktu sinkron dimulai yang ditandai terkirim. | [`green-sync.txt`](docs/evidence/green-sync.txt) |
| **B2** | Hapus yang gagal (misalnya DB terkunci) memasang `AsyncError` di provider daftar | **Seluruh daftar hilang** dan berganti layar error, padahal hanya satu catatan yang gagal dihapus | [`red-page.txt`](docs/evidence/red-page.txt): `Found 0 widgets with text "Catatan 1"` | `delete()` mengembalikan `Failure` seperti `add`/`updateNote`; halaman menampilkan snackbar | [`green-page.txt`](docs/evidence/green-page.txt) |
| **B3** | Selama sinkron (upload ~1 detik) **tidak ada indikator** dan tombol tetap aktif. Ditemukan oleh test integrasi (temuan U1 sebelumnya). | Pengguna tidak tahu sinkron sedang berjalan. **Ketukan ganda menjalankan 2 upload.** | [`red-indicator.txt`](docs/evidence/red-indicator.txt): spinner `Found 0`; upload `Expected: <1> Actual: <2>`; notifier tidak menolak sinkron kedua | Status di `notesSyncingProvider`: tombol menampilkan spinner, tooltip "Menyinkronkan…", dan nonaktif; notifier menolak sinkron kedua ("Sinkronisasi sedang berjalan."); status di-reset di `finally` | [`green-indicator.txt`](docs/evidence/green-indicator.txt) |

**Dugaan yang ditolak oleh test:** saya menduga chip "N dirty" akan menjadi "0 dirty" setelah sinkron gagal, karena `state = AsyncError(...)` tanpa nilai sebelumnya. Test-nya ternyata langsung hijau: Riverpod 3 mempertahankan nilai lama pada `AsyncError`. Test itu tetap dipertahankan sebagai penjaga regresi, dan uji mutasi membuktikan test tersebut memang mampu gagal.

## 4. Hasil pemeriksaan

Dijalankan di `07-week-7-clean-architecture/` dengan Flutter 3.47.1.

```
$ dart format --output=none --set-exit-if-changed lib test integration_test test_driver
Formatted 77 files (0 changed)

$ flutter analyze
No issues found!

$ flutter test
note_repository_impl_test.dart: 14/14   (baru)
sync_notes_test.dart: 7/7               (baru)
notes_page_widget_test.dart: 11/11      (baru)
validate_note_test.dart: 9/9            (+3 kasus tepi)
… (test Week 5–11 tetap hijau)
00:10 +109: All tests passed!

$ flutter test integration_test/app_test.dart -d 127.0.0.1:5555   (BlueStacks 5, Android 9)
√ Built build\app\outputs\flutter-apk\app-debug.apk
00:00 +0: pengguna menambah, mencari, mengedit, menyinkronkan, lalu menghapus catatan
00:13 +1: All tests passed!
```

Output lengkap: [`analyze.txt`](docs/evidence/analyze.txt), [`test.txt`](docs/evidence/test.txt), [`integration-test.txt`](docs/evidence/integration-test.txt). CI di GitHub menjalankan format + analyze + `flutter test` di setiap PR.

### Screenshot test integrasi (diambil oleh test itu sendiri)

Diambil dengan `binding.takeScreenshot` lewat `flutter drive --dart-define=SCREENSHOTS=true`, pada titik pemeriksaan di alur S8. Khusus mode screenshot, upload diperpanjang menjadi 3 detik agar spinner sempat difoto; run `flutter test` biasa memakai upload asli 1 detik.

| | |
| --- | --- |
| ![01](screenshots/01-judul-kosong-ditolak.png) **01** Judul hanya spasi ditolak, dialog tetap terbuka | ![02](screenshots/02-dua-catatan-dirty.png) **02** Dua catatan tersimpan, "2 dirty", label "Belum tersinkron" |
| ![03](screenshots/03-sedang-sinkron.png) **03** Sedang sinkron: spinner di tombol sinkron (kanan atas), tombol nonaktif (B3) | ![04](screenshots/04-tersinkron.png) **04** Setelah sinkron: "0 dirty", tombol aktif lagi. Catatan yang diedit ("Belanja bulanan") naik ke atas. |
| ![05](screenshots/05-setelah-hapus.png) **05** "Rapat tim" dihapus | |

## 5. Coverage sebagai petunjuk

`flutter test --coverage` (tanpa golden), diringkas dengan [`docs/cov.py`](docs/cov.py):

| | Sebelum Week 12 | Sesudah |
| --- | ---: | ---: |
| Seluruh aplikasi | 77,3 % (750/970) | **85,5 % (846/989)** |
| Fitur catatan | 75,6 % (254/336) | **96,9 % (344/355)** |
| `note_repository_impl.dart` | 0 % | **100 %** |
| `sync_notes.dart` | 0 % | 77,8 % |
| `notes_page.dart` | 65,5 % | 96,7 % |

Baris fitur catatan yang **sengaja** dibiarkan tidak tercakup oleh test unit/widget:

| Baris | Alasan |
| --- | --- |
| `openNotesDb`, `noteRepositoryProvider` / `syncNotesProvider` default, `simulatedUpload` | Wiring produksi yang memakai file DB dan jeda nyata. Dijalankan oleh **test integrasi** di perangkat, tetapi `--coverage` hanya mengukur test unit/widget. |
| `refresh()` gagal setelah tulis, `countDirty` gagal setelah sinkron, error saat memuat halaman detail, pull-to-refresh | Cabang error yang jarang. Dicatat sebagai celah di bagian 6, bukan ditambal dengan test tanpa pemeriksaan hanya demi persentase. |

**Coverage tidak membuktikan test memeriksa sesuatu**, jadi saya jalankan juga **uji mutasi**: 12 bug disisipkan satu per satu ke `lib/`, lalu test terkait dijalankan ([`docs/mutate.py`](docs/mutate.py)). Hasilnya **12/12 tertangkap** ([`mutation.txt`](docs/evidence/mutation.txt)):
- urutan daftar dibalik
- `countDirty` menghitung yang salah
- error DB ditelan menjadi daftar kosong
- bug B1 dikembalikan
- mode offline diabaikan
- validasi tanpa `trim()`
- chip menjadi 0 saat sinkron gagal
- snackbar hapus gagal dihapus
- chip tidak di-refresh setelah sinkron
- notifier tidak menolak sinkron ganda
- tombol sinkron tidak dinonaktifkan
- status sinkron tidak di-reset setelah gagal

## 6. Temuan yang belum terselesaikan

| # | Temuan | Status |
| --- | --- | --- |
| U1 | ~~Tidak ada indikator selama sinkronisasi, dan ketukan ganda kemungkinan memicu dua sinkron~~ | **Selesai** sebagai B3 ([#25](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/25)). Ketukan ganda terbukti menjalankan 2 upload sebelum diperbaiki. |
| U2 | Perbaikan B1 bergantung pada **jam perangkat**: `updated_at` disimpan sebagai waktu lokal tanpa zona. Jika jam mundur atau zona waktu berubah di tengah sinkron, perbandingan bisa salah. Solusi yang lebih kuat adalah kolom nomor revisi, tetapi itu butuh migrasi skema DB. | Didokumentasikan |
| U3 | Cabang error yang jarang di fitur catatan (bagian 5) belum punya test. | Didokumentasikan |
| U4 | Di luar fitur utama, cakupan masih rendah: Pengaturan 22,8 %, Bacaan 50 %, `prefs_repository_impl` dan `secure_api_key_repository` 0 %. | Di luar lingkup minggu ini |
| U5 | Test integrasi hanya dijalankan di BlueStacks (Android 9, x86_64), belum di perangkat fisik atau iOS. Golden test dikecualikan di CI karena render font berbeda antar-OS. | Batasan lingkungan |

## Cara menjalankan

```powershell
cd 07-week-7-clean-architecture
flutter pub get
flutter analyze
flutter test
flutter test --coverage
flutter test integration_test/app_test.dart -d <device_id>
```

Dengan screenshot, hasilnya ada di `build/screenshots/`:

```powershell
flutter drive -d <device_id> --driver=test_driver/integration_test.dart --target=integration_test/app_test.dart --dart-define=SCREENSHOTS=true
```

Test integrasi memakai database terpisah `it_notes.db` yang dihapus di awal test, sehingga catatan asli di perangkat (`offline_notes.db`) tidak tersentuh.

## Refleksi

**1. Bug apa yang paling mungkin terlewat tanpa pengujian yang Anda tulis?**
**B1 (lost update saat sinkron).** Bug ini tidak pernah terlihat saat mencoba aplikasi secara manual. Kemunculannya butuh waktu yang pas (mengedit tepat selama upload 1 detik), tidak ada error, dan tidak ada crash. Chip berkata "0 dirty", jadi pengguna merasa aman, padahal editan terakhirnya tidak pernah terkirim. Bug seperti ini baru ketahuan berminggu-minggu kemudian, saat data di server ternyata versi lama. Test-nya bisa menangkap karena `upload` bisa diganti, sehingga "pengguna mengedit di tengah upload" bisa disimulasikan secara pasti. B2 juga tipe yang mudah terlewat: hanya muncul saat DB gagal, kondisi yang hampir tidak pernah terjadi saat demo.

**2. Bagian mana yang perlu fake, dan bagaimana fake itu membuat pengujian lebih konsisten?**
- **Sumber data** (`NoteRepository`) di test widget dan aturan sinkron. Dengan `FakeNoteRepository`, kegagalan bisa dipicu sesuka hati (`fail`, `failDelete`, `failCount`, `failMarkSynced`). DB yang terkunci tidak bisa dibuat secara konsisten di perangkat.
- **Upload jaringan** (`SyncNotes.upload`). Test tidak menunggu 1 detik dan bisa menyisipkan kejadian tepat di tengah upload.
- **Preferensi** di test integrasi, supaya tema dan waktu buka milik pengguna tidak berubah.

Yang **tidak** saya palsukan adalah SQL. `NoteRepositoryImpl` diuji terhadap SQLite sungguhan in-memory, karena bug di query (urutan, `WHERE dirty = 1`, cutoff waktu) tidak akan ketahuan oleh fake. Pelajaran lain: fake juga bisa salah. `markAllSynced` di fake lama tidak membersihkan flag dirty, sehingga test yang memakainya tidak mencerminkan perilaku asli. Fake harus mengikuti kontrak repository yang sebenarnya, dan semua test memakai fake yang sama supaya konsisten.

**3. Apa perbedaan nilai yang diberikan pengujian widget dan pengujian integrasi pada fitur Anda?**
**Test widget** cepat (11 test dalam ~2 detik), pasti, dan bisa menguji keadaan yang sulit dibuat di perangkat: DB gagal, sinkron gagal, hapus gagal. Di sinilah B2 ditemukan. **Test integrasi** membuktikan semua bagian asli benar-benar tersambung: GoRouter ke halaman detail, Riverpod, use case, dan SQLite di perangkat, termasuk data yang benar-benar tersimpan di disk. Test integrasi juga menunjukkan hal yang tidak terlihat di test widget. Di test widget, `pumpAndSettle` memajukan **waktu palsu**, sehingga upload 1 detik selesai seketika. Di perangkat, waktunya **nyata**, jadi test integrasi pertama gagal di langkah sinkron. Kegagalan itu memperlihatkan bahwa selama sinkron tidak ada indikator apa pun di layar (temuan U1). Setelah dibuktikan dengan test widget (ketukan ganda menjalankan 2 upload), masalah itu diperbaiki sebagai B3, dan test integrasi kini memeriksa spinner di perangkat. Perbaikannya menunggu berdasarkan kondisi (`_pumpUntilFound` dengan batas waktu), bukan `Future.delayed`. Kekurangan test integrasi: lambat (~1 menit termasuk build APK), butuh emulator, dan tidak bisa menguji kegagalan DB dengan mudah. Karena itu sebagian besar perilaku diuji di level unit/widget, dan integrasi cukup satu alur utama.
