# Week 13: CI/CD & Automation

Pipeline GitHub Actions untuk aplikasi **Offline Notes** (`07-week-7-clean-architecture`). Setiap PR dan push ke `develop`/`main` menjalankan format, analisis, dan test. Bila semua lulus, aplikasi dibangun menjadi **APK + AAB release** dan disimpan sebagai artefak, lengkap dengan commit asal dan checksum.

Pipeline ini menemukan **1 bug nyata yang lolos dari semua pengujian sebelumnya**: APK release tidak punya izin `INTERNET`, sehingga fitur Posts dan Asisten Gemini tidak bisa mengakses jaringan di build release (lihat [T2](#5-temuan-masalah-yang-ditemukan-otomatis)).

| | |
| --- | --- |
| Workflow | [`.github/workflows/flutter-ci.yml`](../.github/workflows/flutter-ci.yml) (salinan: [`workflows/flutter-ci.yml`](workflows/flutter-ci.yml)) |
| Issue | [#28](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/28) |
| Pull request | [#29](https://github.com/adamarsyadfaizin/244107020164_mobile_course/pull/29): `feature/28-ci-cd` → `develop` (squash) → rilis ke `main` |
| Versi | `1.0.0+1` → **`1.1.0+2`**, tag rilis **`v1.1.0`** |
| Run | [daftar run workflow](https://github.com/adamarsyadfaizin/244107020164_mobile_course/actions/workflows/flutter-ci.yml) |

## 1. Alur pipeline

```
PR / push develop|main / tag v* / manual
          │
          ▼
┌─────────────────────────────────────┐      gagal ──► PR merah, build TIDAK dijalankan
│ checks  (ubuntu, ±1 menit)          │
│  checkout → Flutter 3.47.1 → pub get│
│  [tag] versi tag == versi pubspec   │
│  dart format --set-exit-if-changed  │
│  flutter analyze --fatal-infos      │
│  flutter test --coverage            │──► artefak coverage-lcov
└─────────────────────────────────────┘
          │ needs: checks
          ▼
┌─────────────────────────────────────┐
│ build-android (ubuntu, ±5 menit)    │
│  JDK 17 → Flutter → pub get         │
│  flutter build apk --release        │
│  flutter build appbundle --release  │
│  aapt2: izin INTERNET + versi APK   │──► gagal bila APK tidak benar
│  build-info.txt (commit, run, sha256)│
└─────────────────────────────────────┘
          │
          ▼
artefak android-builds-<versi>-run<N>: app-release.apk, app-release.aab, build-info.txt (7 hari)
```

## 2. Workflow dan alasan tiap keputusan

Workflow mengikuti template jobsheet, dengan penyesuaian berikut:

| Bagian | Isi | Alasan |
| --- | --- | --- |
| Trigger | `pull_request` ke `develop`/`main`, `push` ke `develop`/`main`, tag `v*`, `workflow_dispatch` | Repo memakai Git Flow: PR fitur masuk ke `develop`, rilis ke `main`. Keduanya harus diperiksa. |
| `permissions` | `contents: read` | Job hanya membaca kode. Tidak ada izin tulis dan tidak ada secret. |
| `concurrency` | per workflow + ref, `cancel-in-progress` | Push baru ke PR yang sama membatalkan run lama, sehingga runner tidak terbuang. |
| Dua job | `checks` → `build-android` (`needs`) | Build (±5 menit) hanya berjalan bila checks lulus. Run #30 membuktikan build dilewati saat test gagal. |
| `working-directory` | `07-week-7-clean-architecture` | Repo berisi banyak project mingguan; aplikasi yang dibangun ada di subfolder. |
| Versi Flutter | dikunci `3.47.1` | Sama dengan versi lokal, sehingga hasil CI bisa direproduksi. |
| Format | folder eksplisit `lib test integration_test test_driver` | Di laptop, `dart format .` crash karena ikut menjelajah `build/` (`PathNotFoundException` pada folder aset). |
| Analyze | `--fatal-infos` | Info lint pun membuat job gagal, sesuai jobsheet. |
| Test | `--coverage --exclude-tags golden` | Golden dibuat dengan render font Windows; di Linux pikselnya berbeda. 106 dari 109 test berjalan di CI, dan 3 golden dijalankan lokal. |
| JDK | `setup-java@v6`, Temurin 17 | Android Gradle Plugin 9 / Gradle 9.3 butuh JDK 17+. |
| Pemeriksaan APK | `aapt2 dump permissions/badging` | Build hijau belum tentu APK benar (lihat T2). |
| `build-info.txt` | commit, `built-sha`, URL run, versi, Flutter, sha256, ukuran, izin | Artefak bisa ditelusuri ke commit dan run yang menghasilkannya. |
| Nama artefak | `android-builds-1.1.0+2-run33` | Versi dan nomor run terlihat dari nama file unduhan. |
| Retensi | 7 hari | Sesuai jobsheet. Bukti permanen disimpan di [`docs/evidence/`](docs/evidence/). |
| Cek tag | tag `vX.Y.Z` harus sama dengan `version:` di `pubspec.yaml` | Mencegah tag `v1.2.0` membangun APK bernomor `1.1.0`. |
| Versi action | `checkout@v7`, `upload-artifact@v7`, `setup-java@v6` | Run pertama memberi peringatan bahwa Node.js 20 sudah deprecated (T3). |

## 3. Bukti run

| Run | Commit | Hasil | Arti |
| --- | --- | --- | --- |
| [#29](https://github.com/adamarsyadfaizin/244107020164_mobile_course/actions/runs/48760095049) | `00f7dfb` workflow baru | ✅ checks 1m17s, build 5m54s, 2 artefak | Pipeline berjalan dari awal sampai artefak |
| [#30](https://github.com/adamarsyadfaizin/244107020164_mobile_course/actions/runs/48761808566) | `9e5ff7b` **DEMO bug**: validasi judul tanpa `trim()` | ❌ `100 tests passed, 6 failed`; **build dilewati** | Test yang gagal membuat job gagal dan menahan build |
| [#31](https://github.com/adamarsyadfaizin/244107020164_mobile_course/actions/runs/48763746090) | `cebfbc9` revert demo | ✅ | Kembali hijau |
| [#32](https://github.com/adamarsyadfaizin/244107020164_mobile_course/actions/runs/48764581282) | `8dc51a5` pemeriksaan izin APK (manifest belum diperbaiki) | ❌ `APK release tidak punya izin INTERNET` | Pemeriksaan baru menangkap bug T2 |
| [#33](https://github.com/adamarsyadfaizin/244107020164_mobile_course/actions/runs/48765772515) | `7876692` perbaikan manifest | ✅ tanpa peringatan Node.js 20 | APK release benar |

| | |
| --- | --- |
| ![run 29](screenshots/01-run29-sukses-artefak.png) **01** Run #29: dua job hijau, artefak `android-builds-1.1.0+2-run29` (74 MB) dan `coverage-lcov`. Ada 3 peringatan Node.js 20 / `setup-java@v4` (T3). | ![run 30](screenshots/02-run30-test-gagal-build-dilewati.png) **02** Run #30: demo regresi, `100 tests passed, 6 failed`, job build **dilewati** (0 detik), tidak ada artefak |
| ![run 32](screenshots/03-run32-apk-tanpa-internet.png) **03** Run #32: checks hijau, build merah karena "APK release tidak punya izin INTERNET" | ![run 33](screenshots/04-run33-sukses-final.png) **04** Run #33: hijau, artefak `android-builds-1.1.0+2-run33`, tanpa peringatan |
| ![daftar run](screenshots/05-daftar-run.png) **05** Daftar run: hijau → merah (demo) → hijau → merah (izin) → hijau | |

Kutipan log kegagalan:
- [`ci-fail-tests.txt`](docs/evidence/ci-fail-tests.txt): nama 6 test yang gagal beserta `Expected`/`Actual`.
- [`ci-fail-permission.txt`](docs/evidence/ci-fail-permission.txt): output `aapt2` tanpa `INTERNET`.
- Pemeriksaan yang sama di laptop: [`local-checks.txt`](docs/evidence/local-checks.txt). Format 0 berubah, analyze bersih, 106 test lulus.

## 4. Artefak: diunduh dan diverifikasi

Artefak run #29 dan #33 diunduh dari tab Actions, lalu diperiksa ulang di laptop ([`artifact-verification.md`](docs/evidence/artifact-verification.md)):

| Pemeriksaan | Run #29 | Run #33 |
| --- | --- | --- |
| sha256 APK di laptop sama dengan yang dicatat runner | ✅ `aa82b0e7…` | ✅ `f3ffb283…` |
| sha256 AAB di laptop sama dengan yang dicatat runner | ✅ `386df2b3…` | ✅ `c96b075f…` |
| `versionName` / `versionCode` | `1.1.0` / `2` | `1.1.0` / `2` |
| ABI | arm64-v8a, armeabi-v7a, x86_64 | sama |
| Izin `INTERNET` | ❌ **tidak ada** | ✅ ada |
| Penanda tangan | `CN=Android Debug`, `48d8271c…` | `CN=Android Debug`, **`2e108549…` (berbeda)** |
| Ukuran | APK 54,3 MB, AAB 52,8 MB | sama |

Catatan commit: untuk event PR, `GITHUB_SHA` adalah merge commit sementara (`refs/pull/29/merge`, misalnya `acc9a3e`), bukan commit branch (`7876692`). Karena itu `build-info.txt` kini mencatat dua nilai: `commit` (head PR) dan `built-sha` (yang benar-benar dibangun).

## 5. Temuan: masalah yang ditemukan otomatis

| # | Temuan | Ditemukan oleh | Tindakan |
| --- | --- | --- | --- |
| T1 | Regresi validasi judul (judul spasi diterima) | `flutter test` di CI, 6 test merah (run #30) | Demo yang disengaja, lalu di-revert. Membuktikan pipeline menahan PR yang rusak. |
| **T2** | **APK release tanpa izin `INTERNET`.** Template Flutter hanya menaruh izin itu di manifest `debug` dan `profile`. Test, integrasi, dan profiling selama ini memakai build debug/profile, jadi bug ini tidak pernah terlihat. Di build release, Posts (REST) dan Asisten (Gemini) akan gagal koneksi. | Pemeriksaan artefak dengan `aapt2`, lalu dijadikan step CI (run #32 merah) | `<uses-permission android:name="android.permission.INTERNET"/>` di `src/main/AndroidManifest.xml`. Run #33 hijau. |
| T3 | Action v4 memakai Node.js 20 yang sudah deprecated; `setup-java@v4` tidak lagi diperbarui | Anotasi peringatan di run #29 | Naik ke `checkout@v7`, `upload-artifact@v7`, `setup-java@v6`, yang semuanya Node 24 (dicek di `action.yml` rilis terbaru) |
| T4 | Folder `android/` tidak di-track oleh `.gitignore` project, sehingga runner tidak bisa membangun APK | Persiapan workflow | `!/android/` di-whitelist. `key.properties`, `*.jks`, `*.keystore`, dan `local.properties` tetap diabaikan oleh `android/.gitignore` (dicek dengan `git add -n`). |
| T5 | `dart format .` crash di laptop karena masuk ke `build/` | Menjalankan perintah jobsheet secara lokal | Format diarahkan ke folder source saja |
| T6 | Penanda tangan APK berubah setiap run | Membandingkan sertifikat artefak #29 dan #33 | Dicatat sebagai risiko (R1) |

## 6. Versi

`pubspec.yaml`: `version: 1.1.0+2`

| Bagian | Nilai | Alasan |
| --- | --- | --- |
| Versi aplikasi | `1.0.0` → `1.1.0` (**minor**) | Ada fitur baru yang kompatibel (indikator sinkron dan pencegahan sinkron ganda dari Week 12) plus perbaikan izin release. Data dan skema SQLite tidak berubah. |
| Build number | `1` → `2` | Naik untuk setiap unggahan baru. Play Store menolak `versionCode` yang sama. |
| Tag | `v1.1.0` pada merge commit rilis di `main` | Tag dibuat setelah commit itu lolos pemeriksaan di `main`. Push tag menjalankan workflow lagi, dan step "Tag rilis harus sama dengan versi di pubspec.yaml" menolak tag yang tidak cocok ([uji logika](docs/evidence/security-scan.txt): `v1.1.0` lolos, `v1.0.0` dan `1.1.0` gagal). |

**Versi berikutnya:**

| Rencana | Versi | Kenapa |
| --- | --- | --- |
| Perbaikan bug tanpa fitur baru | `1.1.1+3` | patch |
| Fitur baru yang kompatibel (misalnya ekspor catatan) | `1.2.0+3` | minor |
| Ganti `applicationId` dari `com.example.*` dan pakai keystore produksi | `2.0.0+3` | **major**: di perangkat terhitung aplikasi baru, sehingga pengguna tidak bisa upgrade dan data lama tidak ikut pindah |

## 7. Secret dan keamanan

**Yang sudah dijaga:**
- Tidak ada secret, password, token, atau keystore di repo maupun di workflow. Workflow PR tidak memakai `secrets.*` sama sekali, dan PR dari fork memang tidak mendapat secret.
- `permissions: contents: read`.
- API key Gemini (Week 10) **tidak** dimasukkan saat build. Pengguna mengisinya di aplikasi dan key disimpan di secure storage. Tidak ada `--dart-define` berisi credential.
- Pemindaian isi APK run #33 (359 file, [`security-scan.txt`](docs/evidence/security-scan.txt)): **0** kecocokan untuk pola Google API key `AIza…`, token GitHub, `PRIVATE KEY`, `storePassword`, dan `keyPassword`.
- Log hanya mencetak commit, versi, checksum, dan izin. Tidak ada nilai sensitif.

**Risiko yang masih perlu ditangani:**

| # | Risiko | Dampak | Langkah berikutnya |
| --- | --- | --- | --- |
| R1 | Build release **ditandatangani debug key** (`CN=Android Debug`), dan key-nya dibuat baru di setiap run | Tidak bisa diunggah ke Play Store. APK dari run berbeda tidak bisa saling menimpa (signature berbeda). | Keystore produksi disimpan sebagai GitHub Secret (base64) dan hanya dipakai di workflow rilis yang dipicu tag, dengan *environment* yang butuh persetujuan. Tidak pernah dipakai di workflow PR. |
| R2 | `applicationId` masih `com.example.week5_offline_notes` | Play Store menolak paket `com.example.*` | Ganti saat versi 2.0.0 |
| R3 | Action dikunci ke tag mayor (`@v7`), bukan commit SHA | Bila tag action diganti oleh pihak yang tidak berhak, kode itu ikut berjalan di runner (risiko supply chain). Saat ini dampaknya dibatasi `contents: read` tanpa secret. | Pin ke SHA (misalnya dengan Dependabot) sebelum ada secret di workflow |
| R4 | `allowBackup` tidak diset (default `true`) | Database catatan ikut backup Android | Tentukan `dataExtractionRules` bila catatan dianggap sensitif |
| R5 | Repo publik, sehingga artefak bisa diunduh pengguna GitHub yang login | Hanya berisi APK tanpa secret (sudah dipindai). Tidak bermasalah selama R1 belum diselesaikan dengan benar. | Artefak rilis bertanda tangan sebaiknya ditaruh di GitHub Release atau Play Console, bukan sebagai artefak PR |
| R6 | Kode tidak diobfuscate | Logika aplikasi mudah dibaca dari APK | `--obfuscate --split-debug-info` di workflow rilis, dengan simbol disimpan sebagai artefak privat |

## 8. Menyelidiki build yang gagal

Informasi yang dibutuhkan (semuanya tersedia dari pipeline ini):
1. **URL run dan commit**: di halaman run dan di `build-info.txt` (`commit` serta `built-sha`).
2. **Step yang gagal**: ditampilkan di Annotations ringkasan run tanpa perlu membuka log. Contoh run #30: `100 tests passed, 6 failed`; run #32: `APK release tidak punya izin INTERNET`.
3. **Log step**: nama test, `Expected`/`Actual`, dan baris file (lihat [`ci-fail-tests.txt`](docs/evidence/ci-fail-tests.txt)).
4. **Versi alat**: Flutter 3.47.1 dan JDK 17 tercatat di workflow dan `build-info.txt`. Kegagalan bisa diulang di laptop dengan perintah yang sama ([`local-checks.txt`](docs/evidence/local-checks.txt)).

## 9. Refleksi

**Masalah apa yang ditemukan otomatis sebelum merge?**
Regresi validasi (6 test merah, build ditahan) dan, yang lebih penting, APK release tanpa izin `INTERNET`. Bug kedua tidak tertangkap oleh 109 test, analisis statis, maupun profiling Week 11, karena semuanya berjalan di build debug/profile. Pelajarannya: **build yang sukses belum tentu menghasilkan aplikasi yang benar.** Pipeline perlu memeriksa isi artefak, bukan hanya exit code. Peringatan deprecation Node.js 20 juga muncul otomatis.

**Informasi apa yang dibutuhkan untuk menyelidiki build gagal?**
Commit (head PR, bukan merge commit sementara), URL run, step yang gagal, pesan error yang jelas di Annotations, versi Flutter/JDK, dan perintah yang bisa diulang di lokal. Semua itu kini tersedia di pipeline (bagian 8).

**Apa yang masih butuh persetujuan atau pemeriksaan manual sebelum rilis?**
- Signing dengan keystore produksi (R1) dan `applicationId` (R2).
- Uji di perangkat nyata dengan APK release. APK dari CI belum saya pasang di BlueStacks: signature-nya berbeda dari aplikasi debug yang sudah terpasang, dan menghapus aplikasi itu akan menghapus catatan asli di perangkat.
- Alur yang memakai jaringan sungguhan (Posts, Asisten Gemini dengan key milik pengguna).
- Keputusan menaikkan versi dan membuat tag.
- Pengunggahan ke Play Console. Workflow ini **tidak** mengunggah apa pun.
