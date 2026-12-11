# Mobile Development Course Portfolio

Repository portofolio praktikum Mobile Development milik:

| Identitas | Keterangan |
| --- | --- |
| Nama | Moch. Adam Arsyad Faizin |
| NIM | 244107020164 |
| Kelas | TI-3F |
| Program studi | Teknik Informatika |
| Email | adamkull36@gmail.com |
| Repository | [adamarsyadfaizin/244107020164_mobile_course](https://github.com/adamarsyadfaizin/244107020164_mobile_course) |

## Checklist Week 1–15

Status berikut berdasarkan isi `README.md`, source pada `lib/`, test, dokumentasi, dan screenshot yang tersedia di repository lokal per 11 Desember 2026.

| Week | Materi | Status | Catatan |
| ---: | --- | :---: | --- |
| 1 | Mobile Development Ecosystem & Flutter Refresh | ✅ | Implementasi profil, identitas mahasiswa, dan screenshot tersedia. |
| 2 | Declarative UI & Responsive Design | ✅ | Academic Overview, tampilan sempit/lebar, dark mode, test, dan screenshot tersedia. |
| 3 | Navigation & State Management | ✅ | GoRouter, Riverpod, AsyncValue, test, dokumentasi AI, dan screenshot alur tersedia. |
| 4 | Networking & REST API | ✅ | Dio, repository, pagination, error handling, test, dokumentasi AI, dan screenshot tersedia. |
| 5 | Local Storage & Offline First | ✅ | SharedPreferences, SQLite, offline-first, test, dokumentasi, dan screenshot tersedia. |
| 6 | Authentication, Security & FCM | ✅ | Auth, secure storage, FCM, test, dokumentasi, dan bukti perubahan token setelah clear data tersedia. |
| 7 | Clean Architecture | ✅ | Refactor feature-first, dependency rule, test use case, dokumentasi, APK, dan screenshot tersedia. |
| 8 | Mid Project Review | ✅ | Git Flow (`develop`, issue → PR → review → squash merge), CI format/analyze/test, validasi judul + 13 test, peer review & AI review terverifikasi, dan screenshot tersedia. |
| 9 | AI-Assisted Development | ✅ | Fitur cari judul catatan + empty state dibuat dengan AI (Sonnet), diverifikasi 6 langkah, 4 bug/halusinasi dibuktikan, refactor ke provider, review AI dengan tabel terima/tolak, 39 test, `docs/ai-log.md`, dan screenshot BlueStacks tersedia. |
| 10 | AI Feature Integration | ✅ | Asisten catatan Gemini (streaming, tombol hentikan), API key di secure storage lewat header, redaksi NIK/HP/email di perangkat, kuota harian + cache, fallback jawaban lokal, tabel risiko & mitigasi, 6 bug dibuktikan merah→hijau, 69 test, `docs/ai-log.md` dengan output Gemini asli, dan screenshot BlueStacks tersedia. |
| 11 | Performance Optimization | ✅ | Profiling mode profile di BlueStacks (2000 catatan, harness `integration_test` 3 run × before/after, median), 5 temuan + 3 hipotesis ditolak, 4 optimasi (`select` di Asisten −81 % build/frame, hapus tanpa spinner + perbaikan crash `ref`, tab *lazy*, `autoDispose` dari diff heap), test merah→hijau, leak test dengan kontrol negatif, flame chart before/after, screenshot DevTools, 74 test, `docs/performance-report.md`. |
| 12 | Testing & Quality Assurance | ✅ | 8 skenario (sukses, kasus tepi, kegagalan), test unit repository terhadap SQLite in-memory, `SyncNotes` dengan fake, test widget halaman catatan, test integrasi alur utama di BlueStacks dengan screenshot, 2 bug nyata (lost update saat sinkron, hapus gagal menghapus daftar) + indikator sinkron/cegah sinkron ganda merah→hijau, coverage 77,3 % → 85,5 % (fitur catatan 96,9 %), uji mutasi 12/12 tertangkap, 109 test, temuan yang belum selesai, dan refleksi. |
| 13 | CI/CD & Automation | ✅ | GitHub Actions: `checks` (format, `analyze --fatal-infos`, test + coverage) → `build-android` (APK + AAB release, cek izin/versi dengan `aapt2`, `build-info.txt` berisi commit + sha256, artefak 7 hari), `permissions: contents: read`, cek tag = versi pubspec, versi `1.1.0+2` dan tag `v1.1.0`. Bukti: demo regresi membuat test merah dan build dilewati, artefak diunduh lalu checksum/versi/penanda tangan diverifikasi, 1 bug nyata (APK release tanpa izin INTERNET) merah→hijau, tabel risiko keamanan, dan screenshot run. |
| 14 | Deployment & Monitoring | ✅ | Kandidat beta `1.2.0-beta.1+3` dan `1.2.0-beta.2+4` dibangun di CI dari tag `v*-beta*` (paket `.beta` terpisah, `GIT_SHA` di build, sha256 di `build-info.txt`). Didistribusikan lewat Firebase App Distribution ke 1 tester, biner diunduh ulang lalu dipasang di BlueStacks. Crashlytics (crash + non-fatal, key `git_sha`/`channel`) dan satu event Analytics `notes_sync` tanpa data pribadi, diverifikasi di dasbor dan DebugView. 11 temuan (event offline tidak terkirim merah→hijau, GA belum aktif, tanda tangan berubah antar-build, mapping R8 belum terbukti). Keputusan tahan/lanjut tertulis, analisis log oleh Sonnet beserta verifikasinya, `docs/release-report.md`, dan screenshot. |
| 15 | Secure Mobile Development | ✅ | Threat model (4 pertanyaan, 7 aset, 15 ancaman dipetakan ke OWASP Mobile Top 10 2024, risiko Kemungkinan × Dampak), security review 11 temuan format SEC-xxx, dan 6 perbaikan dengan bukti sebelum/sesudah: backup dimatikan (`adb backup` 21 entri → 0), HTTPS-only untuk Dio (uji perangkat membuktikan `dart:io` mengabaikan kebijakan cleartext Android), retensi cache jawaban AI, telemetri opt-in (logcat 1 event → 0), obfuskasi Dart + pemeriksaan APK di CI, dan log debug-only. Demo prefs vs secure storage (alternatif `run-as` yang gagal di BlueStacks didokumentasikan), review Sonnet atas kode yang disamarkan beserta verifikasinya (6 diterima, 3 ditolak), Refactoring Challenge, risk register 10 keputusan, mini project, 136 test, dan screenshot. |

Keterangan: ✅ selesai dan ⬜ belum dikerjakan. Week 1–15 sudah selesai.

## Alur kerja

Sejak Week 8 repository memakai Git Flow: `main` hanya menerima rilis dari `develop`, setiap perubahan dimulai dari issue dan masuk lewat PR kecil ke `develop`, dan workflow `.github/workflows/flutter-ci.yml` menolak PR yang belum lolos `dart format`, `flutter analyze`, atau `flutter test`. Sejak Week 13 workflow juga membangun APK + AAB release (hanya bila pemeriksaan lulus) dan menyimpannya sebagai artefak. Sejak Week 14 tag `v*-beta*` membangun kandidat beta (paket `.beta`, menu uji, Firebase dari secret) yang didistribusikan lewat Firebase App Distribution. Sejak Week 15 build release diobfuskasi (simbol disimpan sebagai artefak terpisah) dan CI memeriksa hardening di APK: `allowBackup=false`, `networkSecurityConfig`, tidak `debuggable`, dan nama kelas Dart tidak terbaca.

## Struktur repository

Folder `01-week-1-...` sampai `16-week-16-...` menyimpan deliverable tiap minggu. Setiap `.gitignore` mingguan hanya mengizinkan folder tugas seperti `lib/`, `test/`, `docs/`, `screenshots/`, `coverage/`, atau folder khusus yang tercantum pada struktur mata kuliah. Project Flutter lengkap tetap tersedia secara lokal untuk menjalankan aplikasi, tetapi boilerplate platform, cache build, dan dependency hasil generate tidak dimasukkan ke Git.

Ringkasan portofolio tambahan tersedia di [portfolio-summary.md](portfolio-summary.md).
