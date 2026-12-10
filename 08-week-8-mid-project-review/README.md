# Week 8 — Mid Project Review & Code Review

Minggu ini tidak membuat project baru. Yang dilakukan adalah mereview dan merapikan project **Offline Notes** (Week 5 → refactor Clean Architecture Week 7, folder [`07-week-7-clean-architecture/`](../07-week-7-clean-architecture/)) dengan alur kolaborasi Git Flow: issue → branch → commit kecil → PR → review → perbaikan → re-review → squash merge.

## Status paruh semester

| Week | Materi | Status |
| ---: | --- | :---: |
| 1–2 | Flutter refresh, UI deklaratif & responsif | ✅ |
| 3 | Navigasi (GoRouter) & state (Riverpod) | ✅ |
| 4 | Networking (Dio) & repository | ✅ |
| 5 | Local storage & offline-first (SQLite, SharedPreferences) | ✅ |
| 6 | Auth, secure storage, FCM | ✅ |
| 7 | Clean Architecture feature-first | ✅ |
| 8 | Mid project review & code review | ✅ |

Kondisi project setelah review:

- **Bisa direproduksi.** `pubspec.yaml`, `pubspec.lock`, dan `analysis_options.yaml` kini di-track; sebelumnya hasil clone tidak bisa di-`flutter test`.
- **Dijaga mesin.** Setiap PR ke `develop`/`main` wajib lolos `dart format`, `flutter analyze`, dan `flutter test` (GitHub Actions `flutter-ci`).
- **Satu bug UX diperbaiki dengan test.** Judul kosong sebelumnya diabaikan diam-diam; kini ada pesan error dari use case.
- **Hutang teknis tercatat**, tidak disembunyikan: issue #6.

## Git Flow yang diterapkan

```text
main      ← hanya lewat PR rilis dari develop (tidak ada commit langsung)
develop   ← dibuat sekali dari main; target default semua PR
chore/ci-format-analyze          → PR #4 (squash)  Closes #1
feature/2-notes-title-validation → PR #5 (squash)  Closes #2
docs/3-review-evidence           → PR #7 (squash)  Refs #3
docs/3-week8-readme              → PR #8 (squash)  Closes #3
docs/10-emulator-screenshots     → PR #11 (squash) Closes #10
```

Branch dihapus setelah merge agar daftar branch tetap pendek. Audit riwayat lama dan tulis ulang pesan commit ada di [`docs/review-checklist.md`](docs/review-checklist.md).

> **Catatan:** `Closes #N` di PR yang target-nya `develop` **tidak** langsung menutup issue, karena GitHub hanya menutup otomatis saat commit masuk ke *default branch* (`main`). Issue #1–#3 tertutup ketika PR rilis `develop → main` di-merge.

## Peta issue & PR

| Issue | Isi | PR | Review | Hasil |
| --- | --- | --- | --- | --- |
| [#1](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/1) | CI belum ada; pubspec tidak di-track | [#4](https://github.com/adamarsyadfaizin/244107020164_mobile_course/pull/4) `ci: wajibkan format, analyze, dan test pada PR` | CI hijau | squash-merged ke `develop` |
| [#2](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/2) | Judul kosong diabaikan tanpa pesan error | [#5](https://github.com/adamarsyadfaizin/244107020164_mobile_course/pull/5) `feat(notes): validasi judul kosong + test` | Peer: **Request changes** → perbaikan → **Approve**; AI review (Sonnet) diverifikasi | squash-merged ke `develop` |
| [#3](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/3) | Dokumentasi Week 8 | [#7](https://github.com/adamarsyadfaizin/244107020164_mobile_course/pull/7) docs + [#8](https://github.com/adamarsyadfaizin/244107020164_mobile_course/pull/8) README | dipecah 2 PR kecil | squash-merged ke `develop` |
| [#10](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/10) | Screenshot emulator BlueStacks (ADB baru diaktifkan) | [#11](https://github.com/adamarsyadfaizin/244107020164_mobile_course/pull/11) | CI hijau | squash-merged ke `develop` |
| [#6](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/6) | `delete`/`refresh` masih menghapus daftar saat gagal; N1, N2 dari re-review | — | ditunda (di luar scope #2) | terbuka |

## Fitur utama PR #5

| Lapisan | Perubahan |
| --- | --- |
| domain | `validateNoteTitle()` murni Dart menjadi satu sumber aturan, dipakai `AddNote` dan use case baru `UpdateNote`. `ValidationFailure` membedakan input salah dari error database. |
| data | `updateNote` yang tidak mengubah baris (catatan sudah terhapus) dilaporkan `Catatan tidak ditemukan.` |
| presentation | `AddNoteDialog` menampilkan error di bawah field **Judul** dan tetap terbuka; error hilang saat mengetik. Halaman detail menampilkan error yang sama dan mencegah simpan ganda. Invalidasi badge *dirty* dilakukan di `NotesNotifier`. |
| test | 13 test baru: unit validator/use case/notifier dan 7 widget test (dialog + detail). Fake repository bisa gagal tulis (`failWrites`), lambat (`writeGate`), dan menghitung pemanggilan (`writeCalls`). |

Dependency rule tetap terjaga. Grep `package:flutter|dio|sqflite|firebase` di `lib/features/*/domain` dan `lib/core` menghasilkan **0 temuan**.

## Screenshot

**Alur aplikasi di emulator BlueStacks** (APK debug, SQLite asli, 1600 × 900). Alur dijalankan lewat `adb shell input`, dan screenshot diambil dengan `adb exec-out screencap`.

| 1. Judul kosong → error, dialog tetap terbuka | 2. Judul diisi → tersimpan, badge `1 dirty` |
| --- | --- |
| ![](screenshots/emulator-1-dialog-judul-kosong.png) | ![](screenshots/emulator-2-catatan-tersimpan.png) |
| **3. Detail: judul dikosongkan → error** | **4. Detail: simpan → snackbar** |
| ![](screenshots/emulator-3-detail-judul-kosong.png) | ![](screenshots/emulator-4-detail-diperbarui.png) |
| **5. Aplikasi ditutup paksa lalu dibuka lagi → data tetap ada (SQLite)** | |
| ![](screenshots/emulator-5-setelah-restart.png) | |

<details>
<summary>Pembanding: layar yang sama dirender dengan widget test (390 × 844, repository palsu)</summary>

| 1 | 2 | 3 | 4 |
| --- | --- | --- | --- |
| ![](screenshots/01-dialog-judul-kosong-simulated.png) | ![](screenshots/02-catatan-tersimpan-simulated.png) | ![](screenshots/03-detail-judul-kosong-simulated.png) | ![](screenshots/04-detail-diperbarui-simulated.png) |

</details>

**Bukti kolaborasi di GitHub** (screenshot halaman publik repository):

| Issue | PR #5 + review | CI PR #5 | PR #4 merged |
| --- | --- | --- | --- |
| [![](screenshots/05-issues.png)](screenshots/05-issues.png) | [![](screenshots/06-pr5-conversation.png)](screenshots/06-pr5-conversation.png) | [![](screenshots/07-pr5-checks.png)](screenshots/07-pr5-checks.png) | [![](screenshots/08-pr4-merged.png)](screenshots/08-pr4-merged.png) |

## Bukti mesin hijau

Dijalankan di `07-week-7-clean-architecture/` pada `develop` setelah PR #4 dan #5 di-merge (`daf401c`). Output lengkap: [`docs/evidence-analyze-test.txt`](docs/evidence-analyze-test.txt).

```text
$ dart format --output=none --set-exit-if-changed lib test
Formatted 41 files (0 changed)            exit=0
$ flutter analyze
No issues found!
$ flutter test
TOTAL 27 test, 27 lulus                  (sebelum Week 8: 14 test)
```

Di CI (Linux), 3 golden test dikecualikan dengan `--exclude-tags golden` karena rendering font berbeda dari Windows tempat golden dibuat; 24 test lainnya dijalankan.

## Stack teknologi

| Lapisan | Teknologi |
| --- | --- |
| UI | Flutter 3.47.1 (Material 3), GoRouter |
| State & DI | flutter_riverpod 3 (`Provider`, `AsyncNotifier`) |
| Data lokal | sqflite (catatan), SharedPreferences (tema, waktu buka) |
| Jaringan | Dio (posts cache-first) |
| Kualitas | flutter_lints 6, `dart format`, GitHub Actions `flutter-ci` |
| Test | flutter_test: unit use case, widget test, golden (lokal) |

## Cara menjalankan

```powershell
cd 07-week-7-clean-architecture
flutter create . --platforms=android   # sekali saja bila clone baru belum punya folder android/
flutter pub get
flutter run
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Untuk BlueStacks: aktifkan **Settings → Advanced → Android Debug Bridge (ADB)**, lalu `adb connect 127.0.0.1:5555` sebelum `flutter run`.

## AI Prompt Challenge

- AI reviewer: Claude **Sonnet** (lebih rendah dari asisten utama), read-only, dengan prompt persis dari jobsheet.
- Hasil: 5 temuan. **4 terbukti** (3 dengan test merah → hijau, 1 dengan grep) dan **1 ditolak** karena usulannya membuat `core` mengimpor domain fitur.
- Dokumen: [prompt + tabel usulan vs keputusan](docs/ai-review-vs-keputusan.md), [output mentah AI](docs/ai-review-output-awal.md), [bukti merah](docs/evidence-red-before-fix.txt), dan [bukti hijau](docs/evidence-green-after-fix.txt).

## Peer review

Tidak ada pasangan sejawat yang tersedia saat praktikum, sehingga review sejawat **disimulasikan** oleh agen AI terpisah (Claude Haiku) dengan checklist jobsheet: 2 kebenaran, 1 arsitektur, 1 test, 1 keterbacaan, dan keputusan akhir. Round 1: **Request changes** (7 temuan; 5 diterapkan, 1 ditunda, 1 ditolak dengan alasan). Round 2: **Approve**. Rincian: [`docs/peer-review-pr5.md`](docs/peer-review-pr5.md). Review juga dicatat sebagai komentar di [PR #5](https://github.com/adamarsyadfaizin/244107020164_mobile_course/pull/5).

## Hasil yang dicapai

- Branch `develop` dibuat; `main` tidak lagi menerima commit langsung.
- 5 issue dan 5 PR kecil (ditambah PR rilis ke `main`), semuanya squash-merge dengan pesan Conventional Commits dan branch dihapus setelah merge.
- CI menolak PR yang belum diformat, belum bersih analyze, atau test-nya gagal.
- Test bertambah dari 14 menjadi 27; 3 bug ditemukan lewat review dan dibuktikan dengan test yang awalnya gagal.

## Hal yang belum / pelajaran

- **Ukuran PR #5 melewati 300 baris** setelah perbaikan review (+459/−87, sekitar separuhnya test). Seharusnya dipecah dari awal: (a) domain + unit test, (b) UI + widget test. Pelajaran ini diterapkan pada dokumentasi Week 8 yang dipecah menjadi PR #7 dan #8.
- Screenshot emulator awalnya tertunda karena ADB BlueStacks nonaktif. Setelah ADB diaktifkan, alur 1–4 ditambah uji restart dijalankan di BlueStacks dan semuanya lulus (PR #11).
- Peer review sebaiknya diulang oleh teman sekelas langsung di GitHub (fitur *Approve* tidak tersedia untuk PR milik sendiri).

## Refleksi

**Apa beda LGTM buta dengan approve yang bertanggung jawab? Apa risikonya bagi tim?**
LGTM buta hanya membaca diff, atau bahkan tidak membacanya. Approve yang bertanggung jawab berarti reviewer checkout branch, menjalankan test, mencoba alurnya, dan bisa menjelaskan *mengapa* perubahan itu benar. Di PR #5, membaca diff saja tidak cukup: bug badge *dirty* yang basi saat dialog ditutup ketika menyimpan baru terlihat setelah ditulis test yang menutup dialog di tengah proses. Risiko LGTM buta: bug lolos dengan stempel "sudah direview", tanggung jawab kabur, dan kualitas review turun karena semua orang tahu approve hanya formalitas.

**Kapan komentar wajib berstatus *request changes*, dan kapan cukup saran?**
*Request changes* bila menyangkut kebenaran data atau perilaku (contoh: update 0 baris dilaporkan sukses, simpan ganda), pelanggaran dependency rule, atau perilaku baru tanpa test. Cukup saran bila soal keterbacaan, penamaan, atau perbaikan di luar scope issue (contoh: kebijakan error `delete` dipindah ke issue #6). Style sama sekali bukan bahan komentar, karena itu tugas `dart format` dan CI.

**Bagian mana dari review AI yang ditolak atau disederhanakan, dan mengapa?** *(dijawab oleh Claude, asisten AI yang mengerjakan dan memverifikasi review ini)*
Saya menolak temuan 2: menambah `enum NoteField` ke `ValidationFailure`. Usulan itu menaruh enum di `features/notes/domain/`, sementara `ValidationFailure` hidup di `lib/core/`, sehingga `core` (lapisan bersama yang saat ini punya 0 import) akan bergantung pada satu fitur. Itu membalik arah dependensi, demi aturan validasi kedua yang belum ada (YAGNI). Saya menyederhanakan temuan 1: invalidasi dipindah ke notifier, tetapi `PopScope`/`barrierDismissible: false` tidak dipakai, karena setelah invalidasi pindah, menutup dialog lebih awal sudah aman dan memblokir tombol back hanya memperburuk UX. Temuan 5 juga disederhanakan: AI mengusulkan logika gagal per method di fake, sedangkan yang dibuat adalah satu helper `_beginWrite()`. Pelajaran umumnya: AI cukup jeli menemukan masalah, tetapi usulan perbaikannya perlu dicek terhadap arsitektur yang sudah disepakati, bukan hanya terhadap file yang sedang dibaca.

**Satu hal konkret yang diperbaiki setelah review sejawat dan dampaknya?**
Tombol *Simpan perubahan* di halaman detail kini dinonaktifkan selama menyimpan. Sebelumnya, ketukan ganda memanggil `updateNote` dua kali (dibuktikan test: `Expected: <1> Actual: <2>`), sehingga ada dua `refresh` yang saling balapan dan dua snackbar. Dampaknya: satu ketukan menghasilkan tepat satu penulisan ke SQLite, dan perilaku halaman detail kini konsisten dengan dialog tambah.
