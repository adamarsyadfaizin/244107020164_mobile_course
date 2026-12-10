# AI Log Week 9: fitur cari catatan berdasarkan judul

| | |
| --- | --- |
| Issue | [#13 feat(notes): cari catatan berdasarkan judul + empty state](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/13) |
| Branch | `feature/13-notes-search`, dari `develop` |
| Proyek | `07-week-7-clean-architecture/` (Offline Notes, hasil refactor Week 7 dan validasi Week 8) |
| AI generator dan reviewer | Claude **Sonnet**, dijalankan sebagai sub-agen terpisah. Agen hanya boleh membaca file prompt dan tidak boleh mengubah repo. |
| Developer dan pengambil keputusan | Claude **Opus 5.5** (verifikasi, debug, refactor, test, keputusan terima/tolak) |

Prinsip yang dipakai: **klaim AI adalah hipotesis sampai ada bukti**, berupa hasil grep, `flutter analyze` yang bersih, dan test hijau. Kode AI diterapkan **apa adanya** lebih dulu, supaya verifikasi menguji output AI yang asli, bukan versi yang sudah dirapikan.

---

## 1. Prompt generate (formula 5 slot)

Prompt lengkap beserta konteks yang ditempel ada di [`prompt-generate.md`](prompt-generate.md) (284 baris). Ringkasan isi tiap slot:

| Slot | Isi |
| --- | --- |
| **Peran** | senior Flutter dev |
| **Konteks** | feature-first Clean Architecture (`presentation -> domain <- data`), Riverpod 3, GoRouter, sqflite + Dio. Domain tidak boleh mengimpor Flutter/sqflite/dio. |
| **Tugas** | pencarian judul di `NotesPage` (kolom di atas daftar), tidak peka huruf besar/kecil, query kosong menampilkan semua, plus empty state "tidak ada hasil" yang berbeda dari "Belum ada catatan." |
| **Batas** | jangan ubah arsitektur, entity, kontrak repository, atau `data/`. Jangan memanggil SQLite dari widget. Maksimal **80 baris** kode produksi. |
| **Output** | kode lengkap per file, 3 test case (memakai `FakeNoteRepository`), dan cara uji manual |

**Konteks yang ditempel** (bukan seluruh repo):
- Pohon folder `lib/` fitur notes.
- Blok `dependencies` dari `pubspec.yaml` (versi package).
- `note.dart` (entity), `note_repository.dart` (kontrak), `get_notes.dart` (contoh use case).
- Bagian atas `notes_providers.dart` dan `notes_page.dart` lengkap.

**Yang sengaja tidak ditempel:** token, API key, password, `.env`, dan file `data/`. Dicek dengan `grep -ci "token\|api_key\|password" prompt-generate.md`, hasilnya `0`.

Contoh prompt **buruk** yang dihindari: *"buatkan search notes yang keren"*. Prompt seperti itu tidak menyebut layer, batas, atau test, sehingga hasilnya sulit diverifikasi.

## 2. Output awal AI

Disimpan apa adanya di [`ai-output-generate.md`](ai-output-generate.md). Diff setelah output itu diterapkan tanpa perubahan ada di [`ai-applied-mentah.diff`](ai-applied-mentah.diff). Ringkasan usulan AI:

1. `domain/usecases/search_notes.dart`: fungsi murni `filterNotesByTitle(notes, query)`.
2. `notesQueryProvider` (`NotifierProvider<…, String>`) di `notes_providers.dart`.
3. `notes_page.dart` ditulis ulang: `Column` berisi `TextField` dan `Expanded(notesAsync.when(...))`. Filter dipanggil di dalam `build()`.
4. Satu file test berisi 1 unit test dan 2 widget test.

Satu langkah mekanis ikut dilakukan: placeholder `<nama_package>` di import test diganti `week5_offline_notes`, sesuai instruksi AI sendiri.

## 3. Verifikasi 6 langkah (terhadap kode AI mentah)

| # | Langkah | Cara | Hasil |
| --- | --- | --- | --- |
| 1 | Baca tiap baris | Baca manual. Baris yang belum jelas ditandai: (a) `TextField` **tanpa controller**, sedangkan query disimpan di provider global; (b) klaim "≈40 baris". | Dua tanda ini diuji di langkah berikutnya. |
| 2 | Cek import domain | `grep -rn "^import" lib/features/notes/domain/ \| grep -E "flutter\|sqflite\|dio\|presentation\|data/"` | **Kosong.** `search_notes.dart` hanya mengimpor `../entities/note.dart`. ✔ |
| 3 | Cek API nyata | Klaim AI: *"Riverpod 3 tidak punya `StateProvider` di API utama"*. Dicek di paket terpasang `riverpod-3.4.3`: `grep -rn StateProvider lib/riverpod.dart lib/legacy.dart`. `Notifier`/`NotifierProvider` dicek lewat analyzer. | **Klaim benar:** `StateProvider` hanya diekspor dari `legacy.dart`. `NotifierProvider` ada. ✔ |
| 4 | `flutter analyze` | `flutter analyze` | `No issues found!` ✔. Tetapi `dart format --set-exit-if-changed` (aturan CI) **exit 1** ✘. Lihat H1. |
| 5 | Test sukses dan gagal | 3 test AI dijalankan, lalu **seluruh suite** | 3/3 test AI lulus, tetapi seluruh suite **29/30** ✘ (golden). Lihat H3. |
| 6 | Uji manual | BlueStacks dengan query kosong, cocok, dan tak cocok | Dilakukan pada kode akhir (bagian 8). |

### Bug dan halusinasi yang ditemukan (bukti wajib)

| ID | Pola | Temuan | Bukti |
| --- | --- | --- | --- |
| **H1** | *Versi kadaluarsa* | File test AI ditulis dengan **gaya format Dart lama** (sebelum 3.7, tanpa trailing comma gaya "tall"). Proyek memakai Dart ^3.13, sehingga `dart format --set-exit-if-changed` gagal dan **CI menolak PR**. Padahal di "Cara uji" AI menulis bahwa ketiga perintah "harus lolos", tanpa pernah menjalankannya. | `dart format` exit 1 dan cuplikan diff di [`evidence-merah-kode-ai.txt`](evidence-merah-kode-ai.txt) §1 |
| **H2** | *Yakin tapi salah* | AI menulis "perkiraan tambahan sekitar 40 baris, di bawah batas 80". Diff nyata menyisipkan **81 baris** kode produksi (batas 80 terlampaui), dan `NotesPage.build()` menjadi **91 baris**, padahal jobsheet mewajibkan fungsi di atas 40 baris dipecah. | `git diff --numstat -- lib` dan hitung baris `build()`, §3 file yang sama |
| **H3** | *Yakin tapi salah* | AI tidak menyebut bahwa mengubah `NotesPage` akan **merusak golden test Week 7** (`week7-after-notes.png`). Ketiga test buatan AI hijau, tetapi seluruh suite merah. | `flutter test`: 29/30, FAIL `week7_after_golden_test.dart`, §2 |
| **B1** | Bug logika | **Desync kolom cari dan daftar.** Query disimpan di provider global, sedangkan `TextField` tidak punya controller. Kalau `NotesPage` dilepas lalu dipasang lagi sementara `ProviderScope` tetap hidup, kolom tampak **kosong** tetapi daftar **masih tersaring** query lama. Pengguna melihat catatan "hilang" tanpa sebab. | Probe test P2 (`text="" belanja=0`), lalu test merah permanen di §4 |

Catatan kejujuran: `dart format` juga menandai `notes_providers.dart`. Penyebabnya akhir baris LF/CRLF yang bercampur karena cara developer menempel kode. Itu kesalahan developer, bukan AI, jadi tidak dihitung sebagai temuan AI.

Klaim AI lain yang **terbukti benar** dan diterima:
- *"TextField di luar `.when`, jadi teks dan fokus tetap saat daftar refresh"*. Dibuktikan dengan probe P1: setelah `refresh()`, hasilnya `text="rapat" focus=true`.
- Logika filter: `toLowerCase()` + `trim()`, dan query kosong mengembalikan semua catatan. Terbukti oleh 3 test AI dan 5 unit test tambahan.

## 4. Debug dengan test merah dan refactor (Praktikum 3)

| Langkah | Isi |
| --- | --- |
| **Reproduksi** | Ketik `rapat` di kolom cari, lepas `NotesPage` dari tree, lalu pasang lagi di `ProviderScope` yang sama. |
| **Isolasi** | Filter dipindah dari `build()` widget ke provider turunan. Status query dipisahkan dari status kolom. |
| **Test merah** | Test `kolom cari tetap sinkron dengan query saat halaman dibangun ulang`: **merah** di kode AI. *Expected: exactly one matching candidate, Actual: Found 0 widgets.* Lihat [`evidence-merah-kode-ai.txt`](evidence-merah-kode-ai.txt) §4. |
| **Perbaikan kecil** | `NoteSearchField` memakai `TextEditingController` yang diisi dari `notesQueryProvider` saat dibuat. |
| **Akar masalah** | **Dua sumber kebenaran**: teks di `EditableText` milik widget dan string di provider. AI hanya menyinkronkan satu arah (kolom → provider). |

Status reachability: di navigasi saat ini (`IndexedStack` + `context.push`), `NotesPage` tidak pernah di-dispose, jadi B1 belum terjangkau oleh pengguna. B1 tetap diperbaiki karena biayanya kecil (satu controller) dan mencegah bug begitu navigasi berubah.

**Refactor ke layer yang benar:**

```
widget   NotesPage (AppBar + FAB) -> NoteSearchField (UI saja) / _NotesBody (render AsyncValue) / _NotesList
notifier notesQueryProvider (state query) -> visibleNotesProvider (gabungkan notes + query)
domain   filterNotesByTitle(notes, query)  <- aturan search murni, tanpa Flutter
data     NoteRepositoryImpl (sqflite)       <- tidak berubah
```

| Sebelum (AI) | Sesudah |
| --- | --- |
| `filterNotesByTitle` dipanggil di `build()` widget | Dipanggil di `visibleNotesProvider`. Widget hanya menerima `({notes, total, query})`. |
| Widget membandingkan `notes.isEmpty` dari daftar mentah | `total == 0` → "Belum ada catatan.", `notes.isEmpty` → "Tidak ada hasil untuk "…"." |
| `NotesPage.build()` 91 baris | `build()` 30 baris, `_NotesBody.build()` 31, `_NotesList.build()` 18, `NoteSearchField.build()` di bawah 20 |
| `TextField` tanpa controller | `NoteSearchField` terkontrol, mengikuti provider |
| Test di `test/features/notes/` dengan format lama | `test/search_filter_test.dart` (6 test) + `test/notes_search_widget_test.dart` (6 test), diformat |
| Golden lama merah | Golden `week7-after-notes.png` diperbarui (perubahan visual disengaja: ada kolom cari) |

## 5. AI Challenge: review oleh AI

Prompt persis dari jobsheet, ditambah versi package dan kode akhir, ada di [`prompt-review.md`](prompt-review.md). Output Sonnet disimpan apa adanya di [`ai-output-review.md`](ai-output-review.md). Ringkasannya: **tidak ada blocker, 3 temuan level saran.**

### Tabel usulan AI vs keputusan

| # | Usulan AI (level) | Keputusan | Alasan teknis | Bukti |
| --- | --- | --- | --- | --- |
| 1a | Sinkronisasi kolom **satu arah**: query yang diubah dari luar tidak sampai ke kolom (saran) | ✅ **Terima dan perbaiki** | Benar. Provider adalah sumber kebenaran, jadi kolom harus mengikuti. Nama test #4 saya ("tetap sinkron") memang terlalu mengklaim karena hanya memeriksa nilai awal. | Test `query diubah dari luar kolom ikut tampil di kolom cari` **merah** sebelum fix, **hijau** setelah `ref.listen` ditambahkan. Lihat [`evidence-temuan-review.txt`](evidence-temuan-review.txt). |
| 1b | Tear-off `ref.read(...).set` berbahaya bila provider `autoDispose` (saran) | ❌ Tolak | Hipotetis. `notesQueryProvider` bukan `autoDispose` dan tidak ada rencana mengubahnya. | `grep -n autoDispose notes_providers.dart`: kosong |
| 1c | Tambah tombol clear, putuskan apakah query bertahan (saran) | ⏸ Clear ditunda, keputusan dicatat | Tombol clear di luar kriteria issue #13. Keputusan: query **sengaja bertahan** selama aplikasi hidup, karena tab memakai `IndexedStack` sehingga kolom dan daftar tetap sama. | BlueStacks: query `rapat`, pindah ke tab Bacaan lalu kembali, kolom tetap `rapat` (uiautomator dump) |
| 2a | Empty state tanpa pull-to-refresh (saran) | ❌ Tolak | Sumber data adalah SQLite lokal, dan setiap tulis di aplikasi sudah memuat ulang daftar (`add`/`updateNote`/`delete` memanggil `refresh()`, `synchronize` memanggil `ref.invalidate(notesProvider)`). Tidak ada perubahan dari luar yang perlu ditarik manual. "Belum ada catatan." tanpa pull-to-refresh juga sudah begitu sejak Week 5, di luar scope search. | `grep -n "refresh()\|invalidate(notesProvider)" notes_providers.dart`: baris 51, 60, 70, 116 |
| 2b | `ref` dipakai setelah `await delete` saat `_NotesList` sudah di-dispose, sehingga Riverpod melempar error (saran, "pastikan dengan tes") | ❌ **Tolak: tidak terbukti**, test dipertahankan | `ref.invalidate` berjalan di continuation microtask yang sama setelah `refresh()` mengisi `AsyncData`, sebelum frame berikutnya membuang `_NotesList`. | Widget test `hapus hasil filter terakhir…` **hijau** tanpa exception. Di BlueStacks: hapus hasil filter terakhir, badge 3 → 2 dirty, logcat tanpa error. |
| 3a | Tes interaksi filter dan hapus belum ada (saran) | ✅ Terima | Celah test nyata. | Test 2b di atas sekarang permanen |
| 3b | Unit test daftar kosong dan non-ASCII (saran) | ✅ Terima (disederhanakan) | Murah dan mengunci perilaku `toLowerCase` pada `É`. Cek "tidak memutasi input" tidak ditambahkan karena `where().toList()` jelas membuat list baru. | `filterNotesByTitle daftar kosong dan judul non-ASCII` hijau |
| 3c | Asersi `find.text('Rapat Tim')` lemah karena bisa cocok dengan isi kolom cari (saran) | ❌ Tolak untuk kode ini | Berlaku hanya bila query sama persis dengan judul. Tidak ada test yang mengetik judul lengkap (query yang dipakai: `RAPAT`, `rapat`, `belanja`, `zzz`). | `grep -n "enterText" test/notes_search_widget_test.dart` |
| 3d | Test `loading`/`error` lewat `whenData` (saran) | ❌ Tolak | Itu perilaku Riverpod sendiri, bukan logika proyek. Jalur error `notesProvider` sudah dites di `note_test.dart` ("provider menerima Failure…"). | `evidence-analyze-test.txt` |

Rekap: **1 temuan AI terbukti benar lewat test merah lalu diperbaiki (1a)**, 2 saran test diterima (3a, 3b), dan **5 ditolak dengan alasan tertulis** (1b, 2a, 2b, 3c, 3d). Temuan 2b menunjukkan bahwa reviewer AI pun bisa salah: klaimnya diuji, bukan dipercaya begitu saja.

## 6. Keputusan per file

| File | Keputusan |
| --- | --- |
| `lib/features/notes/domain/usecases/search_notes.dart` | **Terima** apa adanya: murni, 9 baris, tanpa import Flutter |
| `lib/features/notes/presentation/providers/notes_providers.dart` (`notesQueryProvider`) | **Terima + refactor**: ditambah `visibleNotesProvider` dan `VisibleNotes` |
| `lib/features/notes/presentation/pages/notes_page.dart` | **Terima + refactor**: filter keluar dari widget, `build()` dipecah 91 → 30 baris |
| `lib/features/notes/presentation/widgets/note_search_field.dart` | **Tolak dan tulis manual**: tidak ada di usulan AI. Dibuat untuk memperbaiki B1 dan temuan review 1a. |
| `test/features/notes/search_notes_test.dart` (AI) | **Terima + refactor**: dipindah ke `test/search_filter_test.dart` dan `test/notes_search_widget_test.dart`, test 3 AI dipecah dua (sesuai saran AI sendiri), lalu diformat |
| `test/goldens/week7-after-notes.png` | **Diperbarui manual**: perubahan visual disengaja |

## 7. Bukti mesin hijau (kode akhir)

Lengkapnya di [`evidence-analyze-test.txt`](evidence-analyze-test.txt):

```
$ dart format --output=none --set-exit-if-changed lib test   -> 0 changed, exit=0
$ flutter analyze                                             -> No issues found!
$ grep import lintas layer (domain/core)                      -> kosong
$ grep panggilan database dari widget                         -> kosong
$ flutter test test/search_filter_test.dart                   -> 6/6 pass
$ flutter test                                                -> 39/39 pass
```

## 8. Uji manual (BlueStacks, APK debug, SQLite asli)

| Query | Harapan | Hasil | Screenshot |
| --- | --- | --- | --- |
| *(kosong)* | 3 catatan tampil | ✔ | `../screenshots/01-query-kosong.png` |
| `BELANJA` (cocok, huruf besar) | "Belanja Mingguan" dan "belanja bulanan", tanpa "Rapat Tim" | ✔ | `../screenshots/02-query-cocok-huruf-besar.png` |
| `zzz` (tak cocok) | `Tidak ada hasil untuk "zzz".` | ✔ | `../screenshots/03-query-tak-cocok-empty-state.png` |
| `rapat` lalu hapus satu-satunya hasil | Tidak crash, badge 3 → 2 dirty, empty state | ✔ (logcat bersih) | `../screenshots/04-hapus-hasil-filter-terakhir.png` |
