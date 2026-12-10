# Review Checklist & Hygiene Git — Week 8

Dokumen ini berisi hasil Praktikum 1 (audit riwayat, branch kerja, perbaikan pesan commit) dan checklist yang dipakai saat mereview PR di repository ini.

## 1. Audit riwayat sebelum Week 8

Perintah yang dijalankan (output lengkap: [`git-audit-before.txt`](git-audit-before.txt)):

```powershell
git log --oneline -15
git branch -a
git status
```

| Temuan | Bukti | Risiko |
| --- | --- | --- |
| Semua commit langsung ke `main` | `git branch -a` hanya berisi `main`; tidak ada `develop`, `feature/*`, PR, atau issue | `main` tidak terlindungi; perubahan tidak pernah direview |
| Pesan commit tidak menjelaskan isi | `lab 1`, `feat: push`, `feat: week2` | Riwayat tidak bisa dibaca; sulit di-revert per perubahan |
| Commit duplikat | `4ca637d` dan `f3c5f02` sama-sama `feat: create week 1 Flutter profile app` | Pesan kedua sebenarnya memindahkan screenshot, bukan membuat app |
| Commit raksasa campur aduk | `c2a34eb feat: week2` = 262 file / 10.338 baris termasuk boilerplate `windows/runner` | Tidak mungkin direview; boilerplate seharusnya di-ignore |
| Tipe commit salah | `3bf9c5d lab 1` menambah notebook `JS06/JS06_01.ipynb` (bukan Flutter) | Konten di luar struktur portofolio masuk tanpa jejak alasan |
| Project tidak bisa direproduksi dari clone | `07-week-7-clean-architecture/.gitignore` hanya men-track `lib/` dan `test/` | Reviewer/CI tidak bisa menjalankan `flutter analyze`/`flutter test` (diperbaiki di PR #4) |
| Branch berumur > 1 minggu | Tidak ada (hanya `main`) | — |
| File tak terlacak | `git status` bersih | — |

## 2. Branch kerja yang benar

`develop` dibuat sekali dari `main` lalu di-push; setelah itu `main` tidak disentuh langsung.

```powershell
git branch develop origin/main
git push -u origin develop
git checkout -b feature/2-notes-title-validation develop
# satu perubahan logis per commit
git commit -m "feat(notes): pusatkan validasi judul di domain + use case UpdateNote"
git commit -m "feat(notes): tampilkan error judul kosong di dialog dan halaman detail + test"
git push -u origin feature/2-notes-title-validation
```

Nama branch memakai nomor issue (`feature/2-...`) agar branch, issue, dan PR saling terhubung.

## 3. Tulis ulang 3+ pesan commit lama

| Sebelum | Sesudah (Conventional Commits) | Alasan |
| --- | --- | --- |
| `lab 1` | `chore(js06): tambah notebook praktikum JS06_01` | Tipe `chore` + scope folder; jelas file apa yang masuk dan bahwa ini bukan perubahan Flutter |
| `feat: push` | `refactor(week1): pindahkan screenshot ke folder screenshot/` | Isinya hanya memindahkan 5 PNG (0 baris kode), jadi bukan `feat`; "push" adalah perintah git, bukan deskripsi |
| `feat: week2` | `feat(week2): academic overview responsif + dark mode + test` | Menyebut fitur dan bukti test. Idealnya dipecah: `chore(week2): scaffold project` + `feat(week2): ...` agar boilerplate tidak bercampur dengan kode yang direview |
| `feat: create week 1 Flutter profile app` (duplikat ke-2, `f3c5f02`) | `docs(week1): tambah screenshot dan README profil` | Commit kedua menambah screenshot/README, bukan membuat app; pesan duplikat menyesatkan saat `git log` |

## 4. Checklist reviewer (dipakai di PR #5)

**Sebelum membaca diff**
- [ ] CI `flutter-ci` hijau (format, analyze, test).
- [ ] PR < 300 baris, satu fitur, menutup satu issue (`Closes #N`).
- [ ] Deskripsi berisi masalah → solusi → cara uji → screenshot.
- [ ] Checkout branch, `flutter test`, dan uji manual minimal 1 alur (review tanpa dijalankan tidak sah).

**Kebenaran**
- [ ] Null / `!` aman; `mounted` dicek setelah `await` sebelum memakai `context`.
- [ ] State Riverpod: kegagalan tulis tidak menghapus data yang sudah tampil.
- [ ] Error path: setiap `Failure` sampai ke pengguna dengan pesan yang bisa ditindaklanjuti.
- [ ] Edge case input: kosong, hanya spasi, sangat panjang.

**Arsitektur**
- [ ] `domain/` tidak mengimpor `package:flutter`, `sqflite`, `dio`, `firebase`.
- [ ] Presentation tidak memanggil repository/DB langsung bila ada aturan bisnis (pakai use case).
- [ ] Model data (`fromMap/toMap`) tidak bocor ke UI.

**Test**
- [ ] Ada test sukses dan gagal untuk perilaku baru.
- [ ] Test domain memakai repository palsu, tanpa SQLite/jaringan.

**Keterbacaan**
- [ ] Nama menjelaskan maksud; tidak ada duplikasi aturan di beberapa layer.
- [ ] Style diserahkan ke `dart format` + CI, bukan komentar review.

**Keputusan**: Approve hanya bila semua butir *blocker* sudah ditindaklanjuti. Komentar wajib berstatus *Request changes* bila menyangkut kebenaran data, pelanggaran dependency rule, atau perilaku tanpa test; selain itu cukup saran.
