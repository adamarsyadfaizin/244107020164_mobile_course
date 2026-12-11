# Threat Model: Offline Notes (Week 15)

Aplikasi yang dimodelkan adalah `07-week-7-clean-architecture` (paket `com.example.week5_offline_notes`, versi `1.2.0`). Dokumen ini disusun dari kode di `develop` commit `322abbb` sebelum hardening. Tiap ancaman dipetakan ke OWASP Mobile Top 10 (2024).

## 1. Apa yang sedang dikerjakan?

Offline Notes adalah aplikasi catatan berbasis Flutter untuk Android.

- **Catatan** disimpan di SQLite (`offline_notes.db`), lalu disinkronkan secara simulasi. Belum ada backend sungguhan.
- **Asisten AI** memanggil Gemini lewat Dio (SSE).
  - API key milik pengguna sendiri, disimpan di `flutter_secure_storage`, dan dikirim lewat header `x-goog-api-key`.
  - Sebelum dikirim, isi catatan diredaksi (NIK/HP/email) di perangkat.
  - Ada kuota 20 permintaan per hari dan cache jawaban di `SharedPreferences`.
- **Bacaan** mengambil data dari `jsonplaceholder.typicode.com` lewat Dio, dengan cache di SQLite.
- **Telemetri** memakai Firebase Crashlytics dan Analytics (satu event, `notes_sync`), aktif hanya di build release.
- **Distribusi:** CI GitHub Actions membangun APK dan AAB. Kandidat beta dikirim lewat Firebase App Distribution.
- Tidak ada akun atau login. Setiap perangkat berdiri sendiri.

### Aliran data dan batas kepercayaan

```text
[Pengguna] ──UI──> [Aplikasi Flutter]
                     │  ├─ SQLite offline_notes.db ........ (A1)  ┐
                     │  ├─ secure storage: API key ......... (A2)  ├─ batas 1: sandbox aplikasi
                     │  └─ SharedPreferences: cache AI ..... (A3)  ┘   vs adb / backup / root
                     │
                     ├─ Dio HTTPS ──> Gemini API (prompt teredaksi + key di header)  (A4)  ┐ batas 2:
                     ├─ Dio HTTPS ──> jsonplaceholder (data publik)                        ├ jaringan &
                     └─ Firebase SDK ──> Crashlytics / Analytics (A5)                     ┘ pihak ketiga
[Repo publik GitHub] ──CI──> APK/AAB + simbol (A6) ──> App Distribution ──> perangkat tester
        └─ secret GOOGLE_SERVICES_JSON_B64 (A7)                     batas 3: rantai build/rilis
```

### Aset

| ID | Aset | Lokasi | Kebutuhan keamanan |
|---|---|---|---|
| A1 | Isi catatan pengguna | SQLite `databases/offline_notes.db` (+ `-wal`) | Kerahasiaan, integritas |
| A2 | API key Gemini milik pengguna | `flutter_secure_storage` (ciphertext di `FlutterSecureStorage.xml`, kunci di Android Keystore) | Kerahasiaan (kuota dan tagihan milik pengguna) |
| A3 | Cache jawaban AI (maks 30) | `SharedPreferences` → `ai_answer_cache` | Kerahasiaan. Jawaban bisa merangkum isi catatan |
| A4 | Prompt dan jawaban saat dikirim | HTTPS ke `generativelanguage.googleapis.com` | Kerahasiaan dalam transit, minimisasi data |
| A5 | Data telemetri | Firebase Crashlytics/Analytics | Privasi, persetujuan pengguna |
| A6 | Integritas dan identitas rilis | Kunci tanda tangan, `libapp.so`, artefak CI | Keaslian (anti-repackaging), sulit di-reverse |
| A7 | Konfigurasi Firebase dan secret CI | `google-services.json` (gitignored), secret base64 di GitHub | Tidak bocor ke repo publik |

## 2. Apa yang bisa salah?

**Skala.**
- Kemungkinan (K) dan Dampak (D) masing-masing diberi nilai 1 (rendah), 2 (sedang), atau 3 (tinggi).
- Risiko awal dihitung sebagai K × D: 1–2 = **Rendah**, 3–4 = **Sedang**, 6–9 = **Tinggi**.
- Nilai di bawah adalah risiko **sebelum** hardening Week 15.

| ID | Ancaman | Aset | OWASP 2024 | Kontrol yang sudah ada | K | D | Risiko awal |
|---|---|---|---|---|:-:|:-:|---|
| T-01 | Catatan dan prefs disalin lewat `adb backup` atau Auto Backup, lalu dibaca di laptop/akun lain | A1, A3 | M9, M8 | Sandbox aplikasi. **Tidak ada** `allowBackup`, sehingga default-nya `true` | 2 | 3 | 6 Tinggi |
| T-02 | Jawaban AI tersimpan plaintext tanpa batas waktu dan tetap ada setelah key dicabut | A3 | M9, M6 | FIFO 30 entri. Kunci cache berupa hash FNV-1a, bukan teks prompt | 2 | 2 | 4 Sedang |
| T-03 | Request Dio lewat `http://` karena salah konfigurasi atau base URL disuntikkan | A2, A4 | M5 | Base URL ditulis `https://`. **Asumsi** bahwa larangan cleartext Android juga berlaku untuk Dart | 1 | 3 | 3 Sedang |
| T-04 | MITM memakai CA buatan pengguna/penyerang | A2, A4 | M5 | TLS sistem. Sejak API 24, CA pengguna tidak dipercaya secara default | 1 | 2 | 2 Rendah |
| T-05 | Data crash/analytics terkirim tanpa persetujuan pengguna | A5 | M6 | Event berupa enum, tanpa `setUserIdentifier`, AD_ID dihapus. **Selalu menyala** di release | 3 | 2 | 6 Tinggi |
| T-06 | Reverse engineering: nama kelas/fungsi Dart terbaca di `libapp.so` | A6 | M7 | R8 untuk kode Java/Kotlin (bawaan Flutter). Dart **tidak** diobfuskasi | 2 | 2 | 4 Sedang |
| T-07 | APK palsu/repackaged dipasang sebagai update karena rilis ditandatangani debug key | A6 | M7, M8 | Distribusi terbatas (App Distribution ke 1 tester) | 2 | 3 | 6 Tinggi |
| T-08 | API key Gemini bocor (hardcode, URL, log, UI) | A2 | M1 | Secure storage, header bukan query, `obscureText`, tidak ada `LogInterceptor` | 1 | 2 | 2 Rendah |
| T-09 | Rahasia proyek ter-commit ke repo publik | A7 | M1, M2 | `.gitignore`, secret CI base64, `permissions: contents: read` | 1 | 3 | 3 Sedang |
| T-10 | Dependensi usang atau disusupi | A1–A6 | M2 | `pubspec.lock` di-commit, versi Flutter dipatok di CI | 1 | 3 | 3 Sedang |
| T-11 | Log/laporan crash memuat data sensitif | A1, A2, A5 | M6 | Event bertipe tetap, `reason` berupa label tetap, `debugPrint` hanya di telemetri | 1 | 2 | 2 Rendah |
| T-12 | Komponen ter-export dipanggil aplikasi lain | A1 | M8 | Hanya `MainActivity` (launcher) dan `ProfileInstallReceiver` (dilindungi permission `DUMP`) | 1 | 1 | 1 Rendah |
| T-13 | Prompt injection dari isi catatan memanipulasi jawaban | A4 | M4 | Jawaban hanya ditampilkan sebagai `SelectableText`, tanpa markdown/link/tool | 2 | 1 | 2 Rendah |
| T-14 | Orang yang memegang ponsel tak terkunci membuka catatan | A1 | M3 | Kunci layar Android. Aplikasi tidak punya login atau app lock | 2 | 2 | 4 Sedang |
| T-15 | Catatan di disk tidak terenkripsi, sehingga terbaca di perangkat root/forensik | A1 | M10, M9 | Sandbox dan enkripsi perangkat (FBE) | 1 | 3 | 3 Sedang |

**Kategori yang tidak berlaku.** M3 dalam arti autentikasi/otorisasi server tidak berlaku karena aplikasi tidak punya akun. Sisi lokal M3 dicatat sebagai T-14.

## 3. Apa yang akan dilakukan?

| Ancaman | Keputusan | Tindakan | Rincian |
|---|---|---|---|
| T-01 | **Mitigasi** | SEC-001: `allowBackup=false`, `fullBackupContent=false`, `dataExtractionRules` | [security-review.md](security-review.md#sec-001) |
| T-02 | **Mitigasi** | SEC-003: cache hanya berlaku hari yang sama dan dihapus saat key dihapus | [security-review.md](security-review.md#sec-003) |
| T-03 | **Mitigasi** | SEC-002: `HttpsOnlyInterceptor` di semua Dio dan `network_security_config` | [security-review.md](security-review.md#sec-002) |
| T-05 | **Mitigasi** | SEC-004: telemetri opt-in, default mati | [security-review.md](security-review.md#sec-004) |
| T-06 | **Mitigasi** | SEC-005: `--obfuscate --split-debug-info` di CI, ditambah pemeriksaan APK | [security-review.md](security-review.md#sec-005) |
| T-11 | **Mitigasi** | SEC-006: log error Firebase hanya di debug | [security-review.md](security-review.md#sec-006) |
| T-07 | **Tunda** (butuh keputusan pemilik) | Upload keystore sebagai secret CI sebelum distribusi publik | [risk-register.md](risk-register.md) R-03 |
| T-04, T-12, T-13, T-14, T-15, T-08, T-09, T-10 | **Terima** dengan kontrol yang ada | Alasan per risiko | [risk-register.md](risk-register.md) |

## 4. Apakah sudah dikerjakan dengan baik?

Setiap mitigasi dicek dengan bukti yang bisa diulang, bukan dengan klaim:

- **Uji dinamis di BlueStacks (Android 9).** `adb backup` sebelum dan sesudah, integration test kebijakan jaringan, dan logcat Firebase dengan consent ON lalu dicabut.
- **Perbandingan APK release sebelum dan sesudah:** manifest lewat `aapt2` dan string di `libapp.so`.
- **Test otomatis:** negatif dan regresi di `test/security_hardening_test.dart` dan `test/assistant_gemini_data_test.dart`. Pemeriksaan isi APK juga dijalankan di CI, sehingga regresi manifest atau obfuskasi akan membuat build gagal.

Risiko awal yang turun setelah hardening:
- T-01 dan T-05: Tinggi → Rendah
- T-02, T-03, T-06: Sedang → Rendah

Satu risiko Tinggi masih terbuka, yaitu T-07 (debug key). Risiko ini tercatat dengan pemilik dan pemicunya di risk register.
