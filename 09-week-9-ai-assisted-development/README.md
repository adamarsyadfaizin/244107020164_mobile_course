# Week 9: AI-Assisted Development (Vibe Coding yang Diverifikasi)

Satu fitur kecil ditambahkan dengan bantuan AI: **cari catatan berdasarkan judul + empty state**. Fitur ini ditambahkan ke aplikasi Offline Notes hasil Week 5–8, tanpa membuat proyek baru.

Pembagian peran:
- **Claude Sonnet** berperan sebagai *AI coding assistant*: generate kode lalu mereview kode.
- **Claude Opus 5.5** berperan sebagai developer yang memutuskan: verifikasi, debug, refactor, test, dan terima/tolak.

Alurnya mengikuti siklus jobsheet: *prompt → generate → verify → test → refactor → explain*.

| | |
| --- | --- |
| Kode | [`07-week-7-clean-architecture/`](../07-week-7-clean-architecture/) (proyek Flutter yang sama sejak Week 7) |
| Issue | [#13](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/13) |
| PR | [#14](https://github.com/adamarsyadfaizin/244107020164_mobile_course/pull/14) `feature/13-notes-search` → `develop` (squash) |
| Log AI lengkap | [`docs/ai-log.md`](docs/ai-log.md) |

## Fitur

- Kolom **Cari judul catatan** di atas daftar Catatan.
- Pencarian tidak peka huruf besar/kecil (`BELANJA` = `belanja`) dan mengabaikan spasi di awal/akhir query.
- Query kosong atau hanya spasi menampilkan semua catatan.
- Dua empty state yang berbeda:
  - `Belum ada catatan.` muncul jika database memang kosong.
  - `Tidak ada hasil untuk "…".` muncul jika ada catatan tetapi tidak ada yang cocok.
- Query bertahan saat pindah tab, dan kolom cari selalu sama dengan filter yang aktif.

**Letak kode per layer:**

```
presentation  NotesPage ─ NoteSearchField (UI) ─ _NotesBody/_NotesList (render)
              notesQueryProvider (state query) → visibleNotesProvider ({notes, total, query})
domain        filterNotesByTitle(notes, query)   ← aturan search murni, tanpa Flutter
data          NoteRepositoryImpl (sqflite)        ← tidak berubah
```

## Prompt inti

Formula 5 slot (prompt lengkap dan konteks yang ditempel ada di [`docs/prompt-generate.md`](docs/prompt-generate.md)):

```
Peran: senior Flutter dev.
Konteks: Offline Notes, feature-first Clean Architecture (presentation -> domain <- data),
  Riverpod 3, GoRouter, sqflite + Dio. Domain tidak boleh impor Flutter/sqflite/dio.
  [+ pohon folder, versi package, entity Note, kontrak repository, GetNotes, notes_providers, notes_page]
Tugas: tambah pencarian catatan berdasarkan judul di NotesPage, tidak peka huruf besar/kecil,
  query kosong = semua, plus empty state "tidak ada hasil" ≠ "Belum ada catatan.".
Batas: jangan ubah arsitektur/entity/kontrak repository/data/. Jangan panggil SQLite dari widget.
  Maks 80 baris kode produksi.
Output: kode lengkap per file, 3 test case (FakeNoteRepository), cara uji manual.
```

Prompt review (AI Challenge) disalin persis dari jobsheet, lalu ditambah versi package dan kode akhir: [`docs/prompt-review.md`](docs/prompt-review.md).

## Hasil verifikasi singkat

| Tahap | Hasil |
| --- | --- |
| Kode AI diterapkan apa adanya | analyze bersih dan 3 test AI hijau, tetapi `dart format` **gagal** (H1), seluruh suite **29/30** (H3), 81 baris > batas 80 dan `build()` 91 baris (H2) |
| Test desync ditulis lebih dulu | **merah** pada kode AI (B1) |
| Setelah refactor | filter pindah ke provider, `build()` 91 → 30 baris, desync **hijau** |
| Review AI (3 temuan, semua saran) | 1 terbukti lewat test merah lalu diperbaiki, 2 saran test diterima, 5 ditolak dengan alasan |
| Akhir | format 0 changed · analyze bersih · **39/39 test** · uji manual BlueStacks lulus |

Rincian tiap temuan beserta bukti grep/test ada di [`docs/ai-log.md`](docs/ai-log.md). Bukti merah dan hijau tersimpan di `docs/evidence-*.txt`.

## Bukti mesin hijau

Dijalankan di `07-week-7-clean-architecture/`, commit akhir branch `feature/13-notes-search`:

```
$ dart format --output=none --set-exit-if-changed lib test
Formatted 45 files (0 changed) in 0.13 seconds.

$ flutter analyze
No issues found! (ran in 4.4s)

$ flutter test test/search_filter_test.dart
00:00 +0: filterNotesByTitle filter abaikan huruf besar/kecil
00:00 +1: filterNotesByTitle spasi di awal/akhir query diabaikan
00:00 +2: filterNotesByTitle query kosong atau hanya spasi mengembalikan semua
00:00 +3: filterNotesByTitle daftar kosong dan judul non-ASCII
00:00 +4: filterNotesByTitle query tak cocok mengembalikan kosong
00:00 +5: visibleNotesProvider memisahkan total catatan dan hasil filter
00:00 +6: All tests passed!

$ flutter test
TOTAL: 39/39 pass   (6 unit search + 6 widget search + 27 test lama, termasuk 3 golden)
```

Output lengkap per test ada di [`docs/evidence-analyze-test.txt`](docs/evidence-analyze-test.txt). CI GitHub Actions (`flutter-ci`, dari Week 8) menjalankan format, analyze, dan test yang sama pada PR.

## Screenshot (BlueStacks, APK debug, SQLite asli)

| Query kosong → semua | `BELANJA` → cocok tanpa peduli huruf besar/kecil |
| --- | --- |
| ![](screenshots/01-query-kosong.png) | ![](screenshots/02-query-cocok-huruf-besar.png) |
| **`zzz` → empty state hasil pencarian** | **`rapat`, hapus satu-satunya hasil → tidak crash, 3 → 2 dirty** |
| ![](screenshots/03-query-tak-cocok-empty-state.png) | ![](screenshots/04-hapus-hasil-filter-terakhir.png) |

Golden test layar ponsel (390 × 844) yang diperbarui karena ada kolom cari: [`screenshots/05-golden-notes-dengan-kolom-cari.png`](screenshots/05-golden-notes-dengan-kolom-cari.png).

## Stack

Flutter 3.47.1 · Dart ^3.13.1 · flutter_riverpod 3 (terkunci 3.4.3) · go_router 18 · sqflite · dio · shared_preferences · flutter_lints 6 · flutter_test (widget + golden) · GitHub Actions. AI: Claude Sonnet (generator/reviewer) dan Claude Opus 5.5 (developer).

## Cara menjalankan

```powershell
cd 07-week-7-clean-architecture
flutter pub get
flutter run                      # pilih emulator/perangkat, mis. BlueStacks lewat adb connect 127.0.0.1:5555
```

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test test/search_filter_test.dart
flutter test
```

Uji manual: tab **Catatan** → tambah beberapa catatan → ketik query kosong, query yang cocok (coba huruf besar), dan query yang tidak cocok.

## Struktur folder

```
09-week-9-ai-assisted-development/
├── README.md
├── docs/
│   ├── ai-log.md                    # prompt, output, verifikasi, debug, tabel terima/tolak, keputusan per file
│   ├── prompt-generate.md           # prompt 5 slot + konteks yang ditempel
│   ├── ai-output-generate.md        # output awal AI (apa adanya)
│   ├── ai-applied-mentah.diff       # diff kode AI sebelum diubah
│   ├── prompt-review.md             # prompt AI Challenge
│   ├── ai-output-review.md          # output review AI (apa adanya)
│   ├── evidence-merah-kode-ai.txt   # format gagal, golden merah, ukuran, test desync merah
│   ├── evidence-temuan-review.txt   # temuan review #1: merah → hijau
│   └── evidence-analyze-test.txt    # bukti akhir: format, analyze, grep, 39/39 test
└── screenshots/                     # 4 screenshot BlueStacks + 1 golden
```

## Refleksi

**1. Satu halusinasi AI apa yang ditemukan dan bagaimana membuktikannya?**
AI menulis test dengan gaya format Dart lama, padahal proyek memakai Dart ^3.13. AI juga yakin semua perintah verifikasi "harus lolos", tanpa pernah menjalankannya. Buktinya `dart format --set-exit-if-changed` keluar dengan kode 1 pada file test AI, dan CI akan menolak PR. Klaim lain yang meleset: "sekitar 40 baris" ternyata 81 baris disisipkan, dan golden test Week 7 ikut merah tanpa disebut. Karena 3 test buatan AI sendiri hijau, kesalahan ini baru terlihat setelah **seluruh** suite dijalankan.

**2. Prompt mana yang paling membantu dan apa yang diubah?**
Yang paling membantu adalah slot **Batas** dan **Konteks**: menyebut versi Riverpod 3, menempel kontrak repository, dan melarang memanggil SQLite dari widget. Hasilnya, AI langsung memakai `NotifierProvider` (bukan `StateProvider` legacy) dan tidak menyentuh `data/`. Yang akan diubah lain kali: menempel `analysis_options.yaml` dan menulis "kode harus lolos `dart format` Dart 3.13". Selain itu, batas "maks 80 baris" perlu disertai "dan tidak ada fungsi di atas 40 baris", karena AI menepati angka totalnya hampir pas tetapi tetap menghasilkan `build()` 91 baris.

**3. Satu refactor apa yang dilakukan pada kode AI?**
Filter dipindah dari `build()` widget ke `visibleNotesProvider`, yang mengembalikan `({notes, total, query})`. Widget jadi hanya menampilkan data, dan tidak lagi memutuskan isi daftar. `build()` dipecah dari 91 menjadi 30 baris. Kolom cari dijadikan `NoteSearchField` terkontrol, sehingga tidak lagi berbeda dengan filter aktif (B1).

**4. Keputusan terima/tolak mana yang paling sulit?**
*(Dijawab Claude)* Temuan review #2b: Sonnet bilang `ref` dipakai setelah `await` pada widget yang sudah di-dispose, dan itu akan error. Alasannya masuk akal, dan pola itu memang terlihat seperti bug klasik Riverpod. Menolaknya terasa berisiko. Keputusan baru bisa diambil setelah dibuktikan dua kali: widget test yang menghapus hasil filter terakhir ternyata hijau tanpa exception, dan di BlueStacks logcat bersih. Alasan teknisnya: `ref.invalidate` berjalan di microtask yang sama, sebelum frame berikutnya membuang widget. Test itu tetap disimpan sebagai pengaman, supaya kalau suatu saat urutannya berubah, kesalahannya langsung ketahuan. Pelajarannya: reviewer AI juga bisa salah, jadi temuannya diperlakukan sama seperti kode AI, yaitu sebagai hipotesis yang harus diuji.
