# Peer review PR #5 — `feat(notes): validasi judul kosong + test`

> **Catatan kejujuran:** saat praktikum ini dikerjakan tidak ada pasangan sejawat yang tersedia. Review sejawat **disimulasikan** oleh agen AI terpisah (Claude Haiku, read-only) yang diberi checklist jobsheet (2 kebenaran, 1 arsitektur, 1 test, 1 keterbacaan, keputusan akhir). Reviewer ini berbeda dari AI Prompt Challenge (Sonnet) di [`ai-review-vs-keputusan.md`](ai-review-vs-keputusan.md). Bila pasangan sejawat tersedia, minta ia mereview PR berikutnya langsung di GitHub dan tambahkan tautannya di sini.

Round 1 dijalankan pada commit `dd1a786`. Teks reviewer disalin apa adanya; kolom **Tindak lanjut** ditambahkan oleh author.

## Round 1 — Request changes

### Temuan kebenaran

| # | Lokasi | Observasi → dampak → usulan | Tindak lanjut |
| --- | --- | --- | --- |
| 1 | `note_repository_impl.dart:93-99` | `db.update(...)` tidak memeriksa jumlah baris yang terpengaruh, lalu langsung `return null`. Jika catatan sudah terhapus (id tidak ada), `UpdateNote` menganggap sukses dan halaman detail menampilkan "Catatan diperbarui." padahal tidak ada yang tersimpan. **Usul:** `final rows = await db.update(...)`; jika `rows == 0`, kembalikan `LocalFailure('Catatan tidak ditemukan.')`. | ✅ Diterapkan |
| 2 | `add_note_dialog.dart:43-58` | `onChanged` hanya menghapus `_titleError`; `_saveError` tidak pernah dihapus saat pengguna mengetik. Pesan "Gagal menyimpan catatan." tetap tampil sampai Simpan ditekan lagi. **Usul:** hapus juga `_saveError` di `onChanged`. | ✅ Diterapkan + test |
| 3 | `note_detail_page.dart:77-92` | Tombol "Simpan perubahan" tidak punya guard saat menyimpan. Dialog tambah sudah punya `_saving`, halaman detail belum. Ketukan ganda memicu dua `updateNote` dan dua `refresh`. **Usul:** tambah `bool _saving`, nonaktifkan `onPressed`, reset di setiap jalur keluar. | ✅ Diterapkan + test |

### Temuan arsitektur

| # | Lokasi | Observasi → dampak → usulan | Tindak lanjut |
| --- | --- | --- | --- |
| 4 | `note_detail_page.dart:85-91` | UI membangun `Note` dengan `dirty: true`, padahal `UpdateNote` sudah menetapkan `dirty: true` dan repository menimpa `updatedAt`. Aturan sinkronisasi bocor ke UI dan tersebar di tiga tempat. **Usul:** UI hanya mengirim data yang diedit. | ✅ Sebagian: `dirty` dihapus dari UI (dimiliki `UpdateNote`). `updatedAt` tetap diteruskan karena field wajib pada entity `Note`. |
| 5 | `notes_providers.dart:61` (`delete`) | Kegagalan `delete` masih menjadikan seluruh daftar `AsyncError`, beda kebijakan dengan `add`/`updateNote`. **Usul:** `delete` mengembalikan `Failure?` + SnackBar. | ⏭️ Follow-up issue #6. Perilaku lama di luar scope issue #2; reviewer menyatakan boleh follow-up. |

### Temuan test

| # | Lokasi | Observasi → dampak → usulan | Tindak lanjut |
| --- | --- | --- | --- |
| 6 | `fake_note_repository.dart:32-52` | Fake hanya bisa gagal di `fetchNotes`; jalur `_saveError`, snackbar gagal update, dan validasi di halaman detail tidak pernah diuji. **Usul:** flag `failWrite` pada fake + test (a) dialog gagal simpan, (b) validasi detail, (c) update gagal. Duplikat test `AddNote` judul kosong di dua file; pindahkan widget test ke file sendiri. | ✅ Diterapkan: `failWrites` + `writeCalls`, widget test pindah ke `notes_validation_widget_test.dart`, duplikat dihapus. |

### Keterbacaan

| # | Lokasi | Observasi → usulan | Tindak lanjut |
| --- | --- | --- | --- |
| 7 | `note_detail_page.dart:65-67`, `add_note_dialog.dart:43-45` | Blok `onChanged` penghapus error ditulis dua kali. **Usul:** ekstrak ke helper. | ❌ Tidak diterapkan. Setelah temuan 2, isi kedua blok berbeda (dialog menghapus dua pesan, detail satu). Helper lintas dua `State` berbeda menambah abstraksi untuk 3 baris. |

**Keputusan round 1: Request changes.** Alasan reviewer: temuan 1 adalah bug pada jalur error yang diklaim PR ini perbaiki; temuan 2, 3, 6 sebaiknya diselesaikan di PR yang sama; 4 dan 5 boleh follow-up.

## Round 2 — Re-review (commit `8c70256`) — **Approve**

Reviewer yang sama memeriksa 3 commit perbaikan (`8d0d11f`, `731f296`, `8c70256`).

| # | Status reviewer | Catatan reviewer |
| --- | --- | --- |
| 1 | Terverifikasi (kode) | `changed == 0` → `LocalFailure`. Jalur ini tidak diuji karena fake menggantikan `NoteRepositoryImpl` (lihat N1). |
| 2 | Terverifikasi | `_clearErrors()` + test "pesan gagal simpan hilang…" |
| 3 | Terverifikasi | `_saving` di-set/di-reset di semua jalur; test ketukan ganda ada |
| 4 | Sebagian, sesuai klaim | `dirty` hilang dari UI; `updatedAt` masih dikirim lalu ditimpa repository |
| 5 | Diterima (issue #6) | — |
| 6 | Terverifikasi | Fake baru, file widget test baru, duplikat dihapus |
| 7 | Penolakan diterima | Isi kedua blok kini memang berbeda |

**Temuan baru (non-blocking):**

- **N1:** jalur `changed == 0` di `NoteRepositoryImpl` belum punya test. Perlu `sqflite_common_ffi` in-memory. Dicatat di issue #6 sebagai tech debt.
- **N2:** `updatedAt` dari UI diteruskan lalu diabaikan repository (input mati). Dicatat di issue #6. Perbaikannya butuh mengubah signature `UpdateNote` menjadi parameter bernama.
- Catatan: test barrier memakai `tapAt(Offset(4, 4))` dan bisa rapuh bila layout berubah.

**Keputusan round 2: Approve.** Reviewer menyarankan `flutter test` dijalankan author/CI sebelum merge. Hasilnya 27/27 lulus lokal, dan CI `flutter-ci` hijau.
