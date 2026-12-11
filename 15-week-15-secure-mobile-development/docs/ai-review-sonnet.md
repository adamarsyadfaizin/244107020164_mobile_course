# AI Prompt Challenge dan Refactoring Challenge (Sonnet)

Model yang dipakai: **Claude Sonnet**, dijalankan sebagai agen read-only yang hanya boleh membaca satu file berisi kode yang sudah disamarkan. Sonnet tidak diberi akses ke repo, perangkat, maupun internet, dan tidak menjalankan apa pun. Semua sarannya dianggap **klaim**, lalu dicek terhadap kode sumber, source paket di pub cache, dan uji di perangkat.

## 1. Konteks yang disamarkan

File: [evidence/sonnet-masked-context.md](evidence/sonnet-masked-context.md) (421 baris).

| Dimasukkan | Tidak dimasukkan |
|---|---|
| `secure_api_key_repository.dart`, `gemini_ai_repository.dart`, `prefs_assistant_usage_repository.dart`, `firebase_telemetry.dart`, `AndroidManifest.xml`, blok `android {}` dari `build.gradle.kts`, state dialog API key | `google-services.json`, API key apa pun, `gemini_api.dart`, SQLite catatan, fitur Posts, workflow CI, riwayat git |

Penyamaran sebelum dikirim:
- `week5_offline_notes` diganti `notes_app`.
- ID proyek Firebase diganti `<project-id>`.
- Kode sudah dicek tidak memuat email, nama, path lokal, atau nomor proyek.
- `grep -E "AIza|@gmail|<id proyek>|week5|<nama>|<nama laptop>|<nomor proyek>"` pada file tersebut menghasilkan **0** baris.

## 2. Prompt

```text
Peran: reviewer keamanan aplikasi mobile.
Konteks: aplikasi Flutter (Android), catatan offline di SQLite, asisten AI yang memanggil
Gemini lewat Dio memakai API key milik pengguna sendiri (disimpan di flutter_secure_storage
^11.2.0), shared_preferences ^2.5.6, Firebase Crashlytics + Analytics. Aplikasi TIDAK punya
login/JWT/backend sendiri. targetSdk 36, minSdk 24.
Tugas: petakan potongan kode berikut ke OWASP Mobile Top 10 (2024). Untuk setiap temuan,
berikan: kategori (M1–M10), alasan, dampak, bukti yang perlu diperiksa, dan langkah
verifikasi. Tandai ketidakpastian dan tingkat keyakinan (tinggi/sedang/rendah). Jangan
mengarang API atau perilaku paket; bila tidak yakin perilaku default suatu paket/versi,
katakan tidak yakin. Sebutkan juga hal yang SUDAH baik (agar tidak jadi false positive).
Kode (sudah disamarkan) ada di SATU file ini saja … baca hanya file ini.
Ini tugas read-only … Jawab dalam Bahasa Indonesia, ringkas, berupa daftar temuan berurutan
dari severity tertinggi. Akhiri dengan daftar "yang tidak bisa dinilai dari potongan ini".
```

## 3. Temuan Sonnet dan hasil verifikasi

Ringkasan klaim di bawah ditulis ulang dengan kata-kata sendiri. Kolom "Verifikasi" berisi apa yang benar-benar diperiksa.

| # | Klaim Sonnet (kategori, keyakinan) | Verifikasi | Keputusan |
|---|---|---|---|
| 1 | Release ditandatangani debug keystore (M7/M8, tinggi) | Benar: `build.gradle.kts`. Week 14 juga membuktikan sertifikat berubah antar-run CI (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`) | **Diterima**, menjadi SEC-007. Ditunda (R-03) |
| 2 | Tidak ada R8/minify/obfuscation, dan `applicationId` `com.example.*` (M7, sedang) | **Sebagian salah.** R8 Java/Kotlin sudah aktif secara default di build release Flutter: stack trace Crashlytics Week 14 berbentuk `q2.run`. Klaim "Dart tidak diobfuskasi" **benar**: `grep` di `libapp.so` menemukan `NotesNotifier`, `SecureApiKeyRepository`, dll. `applicationId` benar | Obfuskasi Dart **diterima** → SEC-005. "R8 tidak ada" **ditolak**. `applicationId` → SEC-010 (diterima, R-05) |
| 3 | Cache jawaban AI plaintext di SharedPreferences. Bila kunci cache berisi teks prompt, ikut bocor. `allowBackup` tidak jelas (M9, sedang) | Kunci cache adalah **hash FNV-1a** (`promptCacheKey` di `assistant_prompt.dart`), jadi kekhawatiran soal kunci **tidak terbukti**. Jawaban memang plaintext tanpa retensi dan tidak dihapus bersama key. `allowBackup` efektif = `true`, dibuktikan dengan `adb backup` 6034 byte yang memuat catatan terbaca | **Diterima** dengan koreksi → SEC-003 dan SEC-001 |
| 4 | Tidak ada `networkSecurityConfig`/pinning. Cleartext default tidak diizinkan sejak API 28 (M5, sedang) | Default cleartext Android **benar untuk stack platform**, tetapi uji di perangkat menunjukkan `dart:io` tetap mendapat **200** untuk `http://` walau config melarang. Asumsi bahwa default melindungi Dio **salah**. Pinning: benar tidak ada | HTTPS-only **diterima** dengan koreksi → SEC-002. Pinning **diterima sebagai risiko** (R-02) |
| 5a | `recordError` bisa mengirim `DioException` yang `toString()`-nya memuat header `x-goog-api-key` atau body (M6, sedang–rendah) | **Ditolak.** Di `dio-5.11.1/lib/src/dio_exception.dart:321–331`, `toString()` default hanya berisi tipe, `message`, dan `error`, tanpa header maupun body. Lagi pula, `grep recordError lib` menunjukkan error asisten tidak pernah dikirim ke Crashlytics (hanya `notes_sync` dan menu beta) | **Ditolak** |
| 5b | Telemetri menyala tanpa persetujuan (M6) | Benar: `setCrashlyticsCollectionEnabled(kReleaseMode)` | **Diterima** → SEC-004 |
| 6 | Default `flutter_secure_storage` 11.2.0 tidak pasti, data mungkin ikut backup (M9, rendah) | README paket di pub cache: sejak v10 memakai cipher sendiri (bukan lagi EncryptedSharedPreferences), dan backup bisa memicu `Failed to unwrap key`. Di perangkat: ciphertext ikut backup, nilai `TESTKEY-palsu` tidak ditemukan plaintext | **Diterima** sebagai alasan tambahan SEC-001. Ketidakpastian yang ditandai Sonnet memang tepat |
| 7 | Clipboard di Android < 10 bisa dibaca aplikasi lain (M9, rendah) | Aplikasi tidak pernah menulis ke clipboard (`grep Clipboard lib` = 0). Pengguna bisa menempel key dari aplikasi lain, tetapi itu perilaku OS, bukan kode aplikasi. Tidak diuji di perangkat | **Ditolak** sebagai temuan aplikasi (tidak bisa ditindaklanjuti di kode) |
| 8 | Prompt injection dan rendering output (M4, rendah) | Jawaban dirender dengan `SelectableText`, tanpa markdown/HTML/link, dan tidak memicu aksi apa pun. Prompt meminta "tanpa markdown" | **Diterima** sebagai risiko rendah (T-13), tanpa perubahan kode |
| 9 | Kuota harian di klien mudah direset (M8/M1, informasional) | Benar, tetapi key milik pengguna sendiri, jadi ini bukan batas keamanan | **Diterima** sebagai informasi. SEC-003 sengaja tidak menghapus hitungan saat key dihapus |
| — | "Sudah baik": hanya `MainActivity` yang exported | **Sebagian salah.** Manifest *hasil merge* (`aapt2`) juga memuat `androidx.profileinstaller.ProfileInstallReceiver` dengan `exported=true`, tetapi dilindungi permission `android.permission.DUMP`. Sonnet tidak melihat manifest hasil merge | Dikoreksi di threat model (T-12) |
| — | "Sudah baik": `crashForTest()` perlu dipastikan hanya di jalur beta | Benar: hanya dipanggil dari `_BetaToolsSection`, yang tampil bila `betaToolsEnabledProvider` (`kBetaBuild`) aktif | Terverifikasi, tidak ada temuan |

**Rekap:**
- Diterima: 6 (termasuk 3 dengan koreksi)
- Ditolak: 3 (5a, 7, dan bagian "R8 tidak ada" pada #2)
- Koreksi pada daftar "sudah baik": 1 (komponen exported)

Bagian "tidak bisa dinilai" dari Sonnet (SQLite, Posts, `gemini_api.dart`, dependensi, konsol Firebase) dikerjakan sendiri di [security-review.md](security-review.md).

## 4. AI Verification Checklist

| Pertanyaan | Hasil |
|---|---|
| Apakah setiap klaim merujuk ke kode yang memang ada di konteks? | Ya. Klaim yang butuh file lain ditandai Sonnet sebagai "tidak bisa dinilai" |
| Apakah ada API atau perilaku paket yang dikarang? | Tidak ada API fiktif. Dua klaim perilaku diperiksa ke source paket di pub cache: `DioException.toString` (klaim ditolak) dan default `flutter_secure_storage` (ketidakpastian Sonnet benar) |
| Apakah klaim diverifikasi dengan bukti independen, bukan dengan AI lain? | Ya: grep kode, source paket, `aapt2`, `adb backup`, integration test, dan logcat |
| Apakah default platform diuji, bukan diasumsikan? | Ya. Asumsi "cleartext diblokir default" ternyata tidak berlaku untuk `dart:io` |
| Apakah severity masuk akal untuk konteks (tanpa backend, key milik pengguna)? | Sebagian besar ya. Severity #3 dinaikkan karena backup terbukti aktif |
| Apakah ada saran yang menambah risiko (mis. pinning domain pihak ketiga)? | Pinning ditolak sebagai perubahan karena berisiko memutus layanan (R-02) |
| Apakah data sensitif ikut terkirim ke AI? | Tidak. Konteks disamarkan dan dipindai (0 kecocokan) |

## 5. Refactoring Challenge: cache jawaban AI (SEC-003)

**Temuan yang dipilih.** Sonnet #3 (M9). Temuan ini terverifikasi dan berprioritas tinggi bila digabung dengan backup yang aktif: risiko T-01 bernilai 6, sementara cache adalah salah satu isi backup.

**Prompt.** Sama dengan bagian 2. Konteks yang disamarkan memuat `prefs_assistant_usage_repository.dart`.

**Temuan AI.** Cache jawaban AI plaintext di SharedPreferences. Bila kunci cache berupa prompt, isi catatan ikut bocor. Perlu cek `allowBackup` dan `dataExtractionRules`.

**Koreksi setelah verifikasi:**
1. Kunci cache **bukan** prompt, melainkan hash FNV-1a. Bagian klaim ini tidak berlaku.
2. Masalah sebenarnya adalah **retensi**: tidak ada umur maksimal, dan cache tidak terhapus saat pengguna mencabut key. Sonnet tidak menyebut hal ini.
3. `allowBackup` efektif `true`, terbukti lewat `adb backup`. Ini dipisah menjadi SEC-001.

**Keputusan akhir dan perubahan kode:**
- `PrefsAssistantUsageRepository` menyimpan `{"date", "entries"}` dan hanya mengembalikan cache dengan tanggal hari ini. Cache basi, format lama, atau JSON rusak dihapus.
- Interface `AssistantUsageRepository` mendapat metode `clearCache()`.
- `ApiKeyStatusNotifier.delete()` memanggil `clearCache()`.
- Enkripsi cache sengaja **tidak** dipilih. Cache hanya berumur satu hari, backup sudah mati, dan enkripsi membutuhkan kunci di secure storage dengan biaya I/O di setiap pertanyaan. Retensi singkat menyelesaikan masalah utama dengan perubahan yang lebih kecil.

**Test:**
- `assistant_gemini_data_test.dart`:
  - cache kemarin tidak dipakai dan dihapus;
  - format lama dibuang;
  - JSON rusak aman;
  - `clearCache` tidak mengubah hitungan.
- `security_hardening_test.dart`:
  - `delete()` mengosongkan key dan cache;
  - menyimpan key baru tidak menghapus cache.
- Test FIFO 30 entri yang sudah ada tetap lulus (regresi).
