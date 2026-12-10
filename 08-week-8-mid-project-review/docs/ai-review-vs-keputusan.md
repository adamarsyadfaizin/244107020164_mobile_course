# AI review vs keputusan final — PR #5

AI Prompt Challenge Week 8. Saran AI **tidak diterapkan mentah**: setiap temuan dibuktikan dulu dengan test yang gagal atau grep, lalu diputuskan oleh author.

- **AI reviewer:** Claude Sonnet (subagent read-only). Model ini dipilih sengaja lebih rendah dari asisten utama, agar review tidak sekadar membenarkan kode yang ditulis asisten utama.
- **Objek review:** diff PR #5 pada commit `dd1a786` (sebelum perbaikan).
- **Output mentah:** [`ai-review-output-awal.md`](ai-review-output-awal.md)
- **Bukti test:** [`evidence-red-before-fix.txt`](evidence-red-before-fix.txt) (merah, sebelum perbaikan) dan [`evidence-green-after-fix.txt`](evidence-green-after-fix.txt) (hijau, sesudah perbaikan)

## Prompt

```text
Review PR Flutter ini sebagai senior Flutter dev.
Konteks: feature-first Clean Architecture (presentation -> domain <- data),
Riverpod, GoRouter, SQLite + Dio.
Fokus: kebenaran, arsitektur, dan test. Abaikan style.
Berikan 5 temuan teratas + level (blocker/saran)
+ alasan + usulan potongan kode perbaikan.
```

## Tabel usulan AI vs keputusan final

| # | Temuan AI (level) | Terbukti? Bukti | Langgar dependency rule? | Nitpick style? | Keputusan final & alasan |
| --- | --- | --- | --- | --- | --- |
| 1 | Invalidasi `notesSyncProvider` terlewat bila dialog ditutup saat menyimpan (**blocker**) | ✅ **Ya.** Test `dialog ditutup saat menyimpan: badge dirty tetap diperbarui` **gagal** di `dd1a786`: `Found 0 widgets with text "1 dirty"`. Grep: `if (!mounted) return;` (baris 82) berada sebelum `ref.invalidate` (baris 84) | Tidak | Tidak | **Diterima.** Invalidasi dipindah ke `NotesNotifier.add/updateNote`, karena efek data bukan urusan widget. `PopScope`/`barrierDismissible:false` yang diusulkan opsional **tidak** dipakai: setelah invalidasi pindah, menutup dialog lebih awal sudah aman, dan memblokir tombol back justru memperburuk UX. |
| 2 | `ValidationFailure` perlu field `NoteField` agar UI tahu field mana (saran) | ⚠️ Benar secara teori, tetapi **belum menjadi masalah**: hanya ada satu aturan (judul). `UpdateNote` dengan `id == null` sudah ditangani repository (`note_repository_impl.dart:81` → `LocalFailure('Catatan tidak ditemukan.')`) | **Ya.** Usulan menaruh `enum NoteField` di `features/notes/domain/` sementara `ValidationFailure` ada di `lib/core/`. Akibatnya `core` (lapisan bersama) mengimpor domain fitur. Grep `^import` di `lib/core` saat ini: **0 import**, dan harus tetap begitu | Tidak | **Ditolak.** Melanggar arah dependensi (`core` tidak boleh bergantung pada fitur) dan YAGNI untuk satu aturan. Bila aturan kedua muncul, field ditambahkan sebagai `String? field` di `core` atau subclass `NoteValidationFailure` di domain notes. |
| 3 | `delete` dan `refresh` masih mengganti state daftar menjadi `AsyncError`/`AsyncLoading` (saran) | ✅ **Ya.** Grep `notes_providers.dart`: `state = AsyncError(failure, …)` pada `delete` (baris 66) dan `state = const AsyncLoading()` pada `refresh` (baris 73) | Tidak | Tidak | **Ditunda → issue #6.** Benar, tetapi perilaku lama di luar scope issue #2. Menggabungkannya membuat PR > 300 baris dan sulit direview < 15 menit. |
| 4 | Halaman detail tanpa guard simpan ganda dan tanpa test (saran) | ✅ **Ya.** Test `ketukan ganda hanya menyimpan sekali` **gagal** di `dd1a786`: `Expected: <1> Actual: <2>`. Grep: `FilledButton(onPressed: _save, …)` tanpa `_saving` | Tidak | Tidak | **Diterima.** `_saving` ditambahkan dan di-reset di setiap jalur keluar. Ditambah 3 widget test halaman detail (validasi, gagal update → snackbar, ketukan ganda). |
| 5 | Fake repository tidak bisa menyimulasikan gagal tulis (saran) | ✅ **Ya.** Grep fake di `dd1a786`: `fail` hanya dipakai di `fetchNotes` (baris 14) | Tidak | Tidak | **Diterima, disederhanakan.** AI mengusulkan logika gagal per method. Yang dibuat adalah satu helper `_beginWrite()` yang dipakai `addNote`/`updateNote`, ditambah `failWrites`, `writeGate` (simulasi DB lambat, dipakai test temuan 1 dan 4), dan `writeCalls`. |

**Ringkasan:** 3 temuan terbukti dengan **test merah → hijau** (1, 4, plus jalur gagal tulis di 5) dan 1 dengan grep (3). Temuan 2 ditolak karena usulannya melanggar dependency rule. Tidak ada temuan yang sekadar nitpick style; style sudah ditangani `dart format` dan CI (PR #4).

## Checklist verifikasi AI

- [x] Temuan benar-benar ada? Dibuktikan dengan test gagal (1, 4) dan grep (3, 5).
- [x] Usulan melanggar dependency rule? Temuan 2 ya, maka **ditolak**. Grep domain/core untuk `package:flutter|dio|sqflite|firebase` = **0 temuan** setelah perbaikan.
- [x] Hanya nitpick style? Tidak ada. Prompt sudah meminta AI mengabaikan style.
- [x] Minimal 2 temuan terbukti benar dengan bukti: 1, 3, 4, 5.
- [x] Minimal 1 temuan ditolak dengan alasan tertulis: 2.
- [x] Keputusan final boleh berbeda dari saran AI: 1 (tanpa `PopScope`), 3 (ditunda), 5 (disederhanakan).

## Bukti analyze / format / test (setelah perbaikan, commit `8c70256`)

```text
$ dart format --output=none --set-exit-if-changed lib test
Formatted 41 files (0 changed)
$ flutter analyze
No issues found!
$ flutter test
00:03 +27: All tests passed!
```

CI GitHub Actions `flutter-ci` pada PR #5 juga hijau (format + analyze + test tanpa golden).
