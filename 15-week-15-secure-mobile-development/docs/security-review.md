# Security Review: Offline Notes (Week 15)

**Ruang lingkup**
- Kode `07-week-7-clean-architecture` di `develop` commit `322abbb`.
- Manifest Android dan Gradle.
- Workflow `.github/workflows/flutter-ci.yml`.
- APK release yang dibangun lokal dan dari CI.

**Metode**
- Review statis: grep pola rahasia dan log, membaca kode penyimpanan dan jaringan, serta manifest hasil merge lewat `aapt2`.
- Uji dinamis di BlueStacks (Android 9, emulator milik sendiri, hanya aplikasi sendiri).
- Review AI oleh Sonnet atas kode yang sudah disamarkan, lalu diverifikasi (lihat [ai-review-sonnet.md](ai-review-sonnet.md)).

**Data uji**
- Catatan `UJIBACKUP judul / isi rahasia UJIBACKUP42` dan API key palsu `TESTKEY-palsu-0000`. Keduanya bukan data maupun key asli.
- Setelah pengujian, aplikasi uji di-uninstall dan file backup di laptop dihapus.

**Severity** mengikuti risiko di [threat-model.md](threat-model.md): Kemungkinan × Dampak.

## Ringkasan

| ID | Temuan | OWASP | Severity | Status |
|---|---|---|---|---|
| [SEC-001](#sec-001) | Backup aplikasi aktif: catatan dan prefs terbaca lewat `adb backup` | M9, M8 | Tinggi | Diperbaiki |
| [SEC-002](#sec-002) | Traffic Dart tidak tunduk pada kebijakan cleartext Android | M5 | Sedang | Diperbaiki |
| [SEC-003](#sec-003) | Cache jawaban AI plaintext tanpa retensi, tidak ikut terhapus dengan key | M9, M6 | Sedang | Diperbaiki |
| [SEC-004](#sec-004) | Telemetri release menyala tanpa persetujuan pengguna | M6 | Tinggi | Diperbaiki |
| [SEC-005](#sec-005) | Kode Dart tidak diobfuskasi, nama kelas terbaca di `libapp.so` | M7 | Sedang | Diperbaiki |
| [SEC-006](#sec-006) | `debugPrint` error Firebase tetap tercetak di logcat release | M6 | Rendah | Diperbaiki |
| [SEC-007](#sec-007) | Release ditandatangani debug key, dan kunci berubah tiap run CI | M7, M8 | Tinggi | Diterima sementara (R-03) |
| [SEC-008](#sec-008) | SQLite catatan tidak dienkripsi | M10, M9 | Sedang | Diterima (R-01) |
| [SEC-009](#sec-009) | Tidak ada certificate pinning | M5 | Rendah | Diterima (R-02) |
| [SEC-010](#sec-010) | `applicationId` masih `com.example.*` | M8 | Rendah | Diterima (R-05) |
| [SEC-011](#sec-011) | 29 paket punya versi baru di luar constraint | M2 | Rendah | Terbuka, dipantau (R-08) |

Pemeriksaan yang **tidak** menghasilkan temuan:
- `grep` rahasia di `lib/` hanya menemukan nama key storage dan header, bukan nilai key.
- Pola `AIza…` tidak ditemukan di seluruh riwayat git.
- `google-services.json`, keystore, dan `.env` tidak pernah di-commit ([secret-scan.txt](evidence/secret-scan.txt)).
- Tidak ada `LogInterceptor`, `badCertificateCallback`, `http://`, atau `Clipboard` di `lib/`.
- `debuggable` tidak ada di APK release.
- Komponen ter-export hanya `MainActivity` (launcher) dan `ProfileInstallReceiver` (permission `android.permission.DUMP`).

---

## SEC-001

**Backup aplikasi aktif: catatan dan prefs terbaca lewat `adb backup`**

| | |
|---|---|
| **Temuan** | `<application>` tidak menyetel `android:allowBackup`, sehingga default-nya `true`. Tidak ada `dataExtractionRules` atau aturan backup. |
| **Bukti** | APK release *sebelum* hardening dipasang di BlueStacks, lalu diisi catatan uji dan API key palsu. Perintah: `adb backup -f before.ab -noapk com.example.week5_offline_notes` (dikonfirmasi di layar perangkat, [03-adb-backup-konfirmasi.png](../screenshots/03-adb-backup-konfirmasi.png)).<br>Hasil: file **6034 byte, 21 entri, tanpa enkripsi** (header `ANDROID BACKUP / 5 / 1 / none`). Isinya mencakup `db/offline_notes.db-wal` yang memuat teks `UJIBACKUP judulisi rahasia UJIBACKUP42` dalam bentuk terbaca, `sp/FlutterSharedPreferences.xml`, dan `sp/FlutterSecureStorage.xml` ([backup-before-listing.txt](evidence/backup-before-listing.txt), [backup-before-isi.txt](evidence/backup-before-isi.txt)). |
| **Dampak** | Siapa pun yang memegang ponsel tak terkunci dengan USB debugging aktif bisa menyalin semua catatan ke laptop tanpa root. Auto Backup juga mengirim data ke Google Drive pengguna. Ciphertext secure storage ikut ter-backup, tetapi kuncinya ada di Keystore perangkat, sehingga saat restore di perangkat lain key tidak bisa didekripsi. README `flutter_secure_storage` 11.2.0 menyebut ini sebagai penyebab `InvalidKeyException: Failed to unwrap key`. |
| **Kemungkinan** | Sedang. Butuh akses fisik dan USB debugging, atau akses ke akun Google. |
| **Severity** | **Tinggi** (2 × 3 = 6) |
| **Mitigasi** | Di `AndroidManifest.xml`: `android:allowBackup="false"`, `android:fullBackupContent="false"`, dan `android:dataExtractionRules="@xml/data_extraction_rules"`. Aturan tersebut mengecualikan `root/file/database/sharedpref/external` untuk `cloud-backup` **dan** `device-transfer`, karena di Android 12+ `allowBackup=false` tidak menghentikan transfer antar-perangkat. |
| **Verifikasi** | APK *sesudah* dipasang dengan `install -r` di atas data yang sama. Catatan tetap ada setelah update ([04-sesudah-update-data-tetap-ada.png](../screenshots/04-sesudah-update-data-tetap-ada.png)), jadi regresi aman.<br>`adb backup` diulang: file **47 byte, 0 entri**, tidak memuat `UJIBACKUP` maupun `gemini_api_key` ([backup-after.txt](evidence/backup-after.txt)).<br>`aapt2` pada APK: `allowBackup(0x01010280)=false` ([apk-before-after.txt](evidence/apk-before-after.txt)).<br>Test `SEC-001/002: konfigurasi Android` memeriksa manifest dan aturan. Langkah CI "Periksa hardening di APK release" menggagalkan build bila `allowBackup` bukan `false`. |
| **Status** | Diperbaiki (PR #37) |

## SEC-002

**Traffic Dart tidak tunduk pada kebijakan cleartext Android**

| | |
|---|---|
| **Temuan** | Kedua client Dio (Gemini dan Posts) memakai `dart:io HttpClient`. Tidak ada `networkSecurityConfig`, dan perlindungan dari HTTP hanya bergantung pada asumsi bahwa targetSdk ≥ 28 memblokir cleartext. |
| **Bukti** | Integration test [`integration_test/network_policy_test.dart`](../../07-week-7-clean-architecture/integration_test/network_policy_test.dart) dijalankan di BlueStacks **setelah** `network_security_config.xml` (`cleartextTrafficPermitted="false"`) terpasang. `HttpClient().getUrl('http://example.com/')` tetap mengembalikan **`CLEARTEXT_DART_IO: 200`** ([network-policy-device.txt](evidence/network-policy-device.txt)). Artinya kebijakan Android hanya berlaku untuk stack HTTP platform (dipakai SDK Firebase), bukan untuk Dart. |
| **Dampak** | Bila base URL berubah menjadi `http://` (salah ketik, konfigurasi, atau URL dari data), header `x-goog-api-key` dan prompt bisa terkirim tanpa enkripsi dan bisa disadap di Wi-Fi publik. |
| **Kemungkinan** | Rendah. Saat ini base URL ditulis `https://`. |
| **Severity** | **Sedang** (1 × 3 = 3) |
| **Mitigasi** | `lib/core/network/https_only.dart`: `HttpsOnlyInterceptor` menolak skema selain `https` **sebelum** koneksi dibuat. Pesan error tidak memuat URL, sehingga query tidak ikut ke log. Interceptor dipasang lewat `withHttpsOnly()` di kedua repository, termasuk pada Dio yang disuntikkan. Sebagai tambahan untuk stack platform: `res/xml/network_security_config.xml` hanya mengizinkan HTTPS dan hanya mempercayai CA sistem. |
| **Verifikasi** | Unit test negatif: `http://…?q=rahasia` ditolak, adapter tidak pernah dipanggil, dan pesan tidak memuat `rahasia`. Untuk Gemini dengan base URL `http`, API key tidak sampai ke adapter. Regresi: `https://` tetap jalan, dan interceptor terpasang sekali saja. Di perangkat: Dio + interceptor menolak `http://example.com/` dan `https://example.com/` mengembalikan 200 (3/3 lulus). |
| **Status** | Diperbaiki (PR #37) |

## SEC-003

**Cache jawaban AI plaintext tanpa retensi, tidak ikut terhapus dengan key**

| | |
|---|---|
| **Temuan** | `PrefsAssistantUsageRepository` menyimpan hingga 30 jawaban Gemini sebagai JSON di `SharedPreferences` (`ai_answer_cache`) tanpa tanggal. Cache baru hilang setelah tergeser entri baru. Menghapus API key di Pengaturan tidak menghapus cache. |
| **Bukti** | Kode sebelum perbaikan: `cacheAnswer` hanya FIFO, dan `ApiKeyStatusNotifier.delete()` hanya memanggil `apiKeyRepository.delete()`. `SharedPreferences` tidak terenkripsi: di backup SEC-001, `FlutterSharedPreferences.xml` terbaca langsung. Kunci cache adalah hash FNV-1a dari prompt teredaksi (`promptCacheKey`), sehingga teks prompt tidak tersimpan. Isi cache di perangkat tidak bisa ditunjukkan karena butuh panggilan Gemini dengan key asli. Bagian ini diverifikasi lewat unit test, bukan di perangkat. |
| **Dampak** | Jawaban AI bisa merangkum isi catatan, misalnya "Catatan Anda menyebut jadwal kontrol dokter…". Jawaban ini tersimpan plaintext tanpa batas waktu, ikut backup sebelum SEC-001, dan tertinggal setelah pengguna mencabut key. |
| **Kemungkinan** | Sedang |
| **Severity** | **Sedang** (2 × 2 = 4) |
| **Mitigasi** | Cache disimpan sebagai `{"date": "YYYY-MM-DD", "entries": {...}}` dan hanya dipakai pada tanggal yang sama. Cache basi, format lama tanpa tanggal, atau JSON rusak langsung dihapus dari penyimpanan. Metode baru `clearCache()` dipanggil di `ApiKeyStatusNotifier.delete()`. Hitungan kuota harian tidak ikut terhapus, agar kuota tidak bisa direset dengan menghapus key. |
| **Verifikasi** | Test negatif: cache kemarin tidak dipakai dan dihapus; format lama dibuang; JSON rusak tidak membuat crash; `delete()` mengosongkan key dan cache. Test regresi: FIFO 30 entri tetap; menyimpan key baru tidak menghapus cache; `clearCache` tidak mengubah hitungan harian. |
| **Status** | Diperbaiki (PR #37). Ini temuan yang dipilih untuk Refactoring Challenge. |

## SEC-004

**Telemetri release menyala tanpa persetujuan pengguna**

| | |
|---|---|
| **Temuan** | `initTelemetry()` memanggil `setCrashlyticsCollectionEnabled(kReleaseMode)` dan `setAnalyticsCollectionEnabled(kReleaseMode)`. Akibatnya setiap build release langsung mengirim crash dan event tanpa pilihan pengguna. |
| **Bukti** | Kode Week 14 di `lib/core/telemetry/firebase_telemetry.dart`. Logcat beta Week 14 memperlihatkan event `notes_sync` terkirim tanpa langkah persetujuan apa pun di aplikasi. |
| **Dampak** | Data perangkat dan perilaku dikirim ke pihak ketiga tanpa dasar persetujuan. Ini bermasalah untuk prinsip persetujuan (UU PDP) dan deklarasi Data Safety Play. |
| **Kemungkinan** | Tinggi. Terjadi di setiap instalasi release. |
| **Severity** | **Tinggi** (3 × 2 = 6) |
| **Mitigasi** | Switch "Kirim laporan crash & statistik" di Pengaturan, default **mati**, disimpan di `SharedPreferences` (`telemetry_consent`). Saat aplikasi dimulai, `FirebaseTelemetry.setCollectionEnabled(consent)` dipanggil. Saat consent dicabut, kedua collection dimatikan dan `deleteUnsentReports()` dipanggil, karena dokumentasi plugin menyebut laporan disimpan di perangkat ketika collection mati. Handler `FlutterError.onError` dan `PlatformDispatcher.onError` hanya meneruskan ke Crashlytics bila consent aktif. Bila tidak, perilaku bawaan Flutter dipakai. |
| **Verifikasi** | Unit test: default `false`; ON lalu OFF tersimpan dan diteruskan ke SDK sebagai `[true, false]`. Widget test: switch mati di awal dan tap menyalakannya.<br>Di perangkat (APK release + Firebase, build lokal), logcat [telemetry-consent-logcat.txt](evidence/telemetry-consent-logcat.txt): consent ON → `Logging event: name=notes_sync … synced_count=1`; consent dicabut → **0** baris `Logging event` dalam 12 detik setelah sinkron. Screenshot: [05](../screenshots/05-sesudah-consent-default-mati.png), [06](../screenshots/06-consent-dinyalakan.png), [07](../screenshots/07-consent-dicabut.png). |
| **Status** | Diperbaiki (PR #37). Menutup catatan terbuka Week 14 tentang persetujuan telemetri. |

## SEC-005

**Kode Dart tidak diobfuskasi, nama kelas terbaca di `libapp.so`**

| | |
|---|---|
| **Temuan** | CI membangun dengan `flutter build apk --release` tanpa `--obfuscate`. R8 sudah aktif untuk Java/Kotlin (stack trace Crashlytics Week 14 berbentuk `q2.run`), tetapi tidak menyentuh kode Dart. |
| **Bukti** | `grep -c -a` pada `lib/arm64-v8a/libapp.so` APK *sebelum*: `NotesNotifier` 2, `SecureApiKeyRepository` 1, `GeminiAiRepository` 2, `PrefsAssistantUsageRepository` 1, `redactPii` 1, `buildAssistantPrompt` 1 ([apk-before-after.txt](evidence/apk-before-after.txt)). APK beta.2 dari CI memberi hasil yang sama. |
| **Dampak** | Struktur aplikasi (lokasi penyimpanan key, fungsi redaksi) mudah dipetakan. Ini memudahkan hooking atau tampering pada perangkat root. |
| **Kemungkinan** | Sedang |
| **Severity** | **Sedang** (2 × 2 = 4) |
| **Mitigasi** | Langkah build di CI ditambah `--obfuscate --split-debug-info=build/symbols/{apk,aab}`. Simbol diunggah sebagai artefak `symbols-*` terpisah (7 hari, tidak ikut APK). Langkah baru "Periksa hardening di APK release" menggagalkan build bila nama kelas tersebut terbaca. |
| **Verifikasi** | APK *sesudah* (flag yang sama, lokal): keenam nama di atas **0** kemunculan. Regresi: string data `notes_sync` tetap 1, sehingga nama event Analytics tidak berubah. Logcat SEC-004 juga menunjukkan event `notes_sync` dengan parameter benar dari build terobfuskasi. Ukuran APK 55,5 MB → 52,1 MB. CI PR #37 (run 50) menjalankan pemeriksaan yang sama pada APK hasil CI: `hardening OK: allowBackup=false, networkSecurityConfig, tidak debuggable, Dart terobfuskasi`. Artefak `symbols-release-…-run50` terunggah terpisah ([ci-run50-hardening.txt](evidence/ci-run50-hardening.txt)). |
| **Batasan** | Literal string seperti `gemini_api_key` dan `x-goog-api-key` tetap terbaca, karena obfuskasi hanya mengganti nama simbol. Ini tidak masalah karena nilai key tidak pernah ada di APK. Stack trace Dart di Crashlytics kini berupa simbol acak dan harus dibaca dengan `flutter symbolize` memakai artefak simbol (R-06). Log CI menulis peringatan `The generated ELF library contains unobfuscated DWARF debugging information`: file simbol memuat nama asli, dan karena repo ini publik, artefaknya bisa diunduh akun GitHub mana pun selama 7 hari (R-06). |
| **Status** | Diperbaiki (PR #37) |

## SEC-006

**`debugPrint` error Firebase tetap tercetak di logcat release**

| | |
|---|---|
| **Temuan** | Tiga `debugPrint` di `firebase_telemetry.dart` mencetak objek error. `debugPrint` tidak otomatis mati di release. |
| **Bukti** | `grep -rn debugPrint lib` → 3 baris (sebelum), semuanya di telemetri. |
| **Dampak** | Detail lingkungan atau konfigurasi Firebase bisa terbaca oleh siapa pun yang punya akses `adb logcat`. Tidak ada data catatan atau key. |
| **Kemungkinan** | Rendah |
| **Severity** | **Rendah** (1 × 1) |
| **Mitigasi** | Fungsi `_debugLog()` yang hanya mencetak bila `kDebugMode`. |
| **Verifikasi** | Review kode: `grep debugPrint lib` kini hanya menemukan isi `_debugLog`. Tidak ada test khusus karena perilakunya bergantung pada mode build. |
| **Status** | Diperbaiki (PR #37) |

## SEC-007

**Release ditandatangani debug key, dan kunci berubah tiap run CI**

| | |
|---|---|
| **Temuan** | `buildTypes.release.signingConfig = signingConfigs.getByName("debug")`. Runner CI membuat `debug.keystore` baru di setiap run. |
| **Bukti** | `android/app/build.gradle.kts`. Week 14 (temuan T11): `adb install -r` beta.2 di atas beta.1 gagal dengan `INSTALL_FAILED_UPDATE_INCOMPATIBLE`; sertifikat kedua APK berbeda (`cf427a51…` vs `c9684e37…`). Sonnet menandai ini sebagai temuan dengan keyakinan tinggi. |
| **Dampak** | Tester tidak bisa update tanpa uninstall, sehingga data hilang. Identitas rilis tidak bisa dipercaya karena siapa pun bisa menandatangani ulang dengan debug key. Aplikasi juga tidak bisa dipublikasikan ke Play. |
| **Kemungkinan** | Sedang |
| **Severity** | **Tinggi** (2 × 3 = 6) |
| **Mitigasi yang direncanakan** | Upload keystore dibuat oleh pemilik repo, disimpan sebagai secret CI (base64 + password), lalu `signingConfig` release membacanya dari environment. Tidak dikerjakan di Week 15 karena membuat dan menyimpan kunci adalah keputusan pemilik dan butuh secret baru. |
| **Status** | Diterima sementara (R-03), wajib selesai sebelum distribusi di luar tester internal. |

## SEC-008

**SQLite catatan tidak dienkripsi**

| | |
|---|---|
| **Temuan** | `offline_notes.db` memakai sqflite biasa. |
| **Bukti** | Teks catatan terbaca langsung dari `db-wal` di backup SEC-001. |
| **Dampak** | Pada perangkat root atau ekstraksi forensik, semua catatan terbaca. |
| **Kemungkinan** | Rendah setelah SEC-001, karena jalur tanpa root sudah ditutup. |
| **Severity** | **Sedang** (1 × 3 = 3) |
| **Mitigasi** | Tidak dikerjakan. Alasan dan pemicunya ada di R-01. |
| **Status** | Diterima (R-01) |

## SEC-009

**Tidak ada certificate pinning**

| | |
|---|---|
| **Temuan** | Dio memakai trust store sistem tanpa pin. |
| **Bukti** | Tidak ada `badCertificateCallback` atau `SecurityContext` khusus. |
| **Dampak** | Penyerang yang berhasil menanam CA di trust store **sistem** (butuh root) bisa membaca traffic. |
| **Kemungkinan** | Rendah |
| **Severity** | **Rendah** (1 × 2) |
| **Mitigasi** | HTTPS-only (SEC-002) dan hanya CA sistem. Pinning tidak dipasang karena semua domain milik pihak ketiga (Google, jsonplaceholder) yang bisa mengganti sertifikat kapan saja. Lihat R-02. |
| **Status** | Diterima (R-02) |

## SEC-010

**`applicationId` masih `com.example.*`**

| | |
|---|---|
| **Temuan** | `applicationId = "com.example.week5_offline_notes"` (TODO bawaan template). |
| **Bukti** | `build.gradle.kts`, `aapt2 dump badging`. |
| **Dampak** | Tidak bisa dipublikasikan ke Play, dan nama paket mudah bentrok. Ini bukan celah yang bisa langsung dieksploitasi. |
| **Kemungkinan** | Rendah |
| **Severity** | **Rendah** |
| **Mitigasi** | Ditunda. Mengganti ID akan memutus registrasi aplikasi Firebase dan membuat instalasi lama tidak bisa di-update. Lihat R-05. |
| **Status** | Diterima (R-05) |

## SEC-011

**29 paket punya versi baru di luar constraint**

| | |
|---|---|
| **Temuan** | `flutter pub get` melaporkan "29 packages have newer versions incompatible with dependency constraints". |
| **Bukti** | Output `flutter analyze`/`pub get` saat review, misalnya `flutter_riverpod 3.4.3 (3.5.0 available)` dan `sqflite 2.4.4+1 (2.4.6 available)`. |
| **Dampak** | Perbaikan bug atau keamanan dari upstream belum masuk. Belum ada advisori keamanan yang diketahui untuk versi yang terkunci, tetapi ini belum diperiksa dengan basis data advisori. |
| **Kemungkinan** | Rendah |
| **Severity** | **Rendah** |
| **Mitigasi** | `pubspec.lock` di-commit dan versi Flutter dipatok di CI. Rencananya `flutter pub outdated` dijalankan tiap sprint, dan upgrade dilakukan lewat PR terpisah yang wajib lulus CI. |
| **Status** | Terbuka, dipantau (R-08) |

---

## Keterbatasan pengujian

- **`run-as` tidak bisa dipakai di BlueStacks.** Jobsheet meminta `adb shell run-as <pkg> ls shared_prefs` pada build debug. Di BlueStacks (Android 9) perintah ini selalu gagal dengan `run-as: setegid(AID_PACKAGE_INFO) failed: Operation not permitted`, bahkan pada build debug milik sendiri ([run-as-bluestacks.txt](evidence/run-as-bluestacks.txt)). Emulator juga tidak punya `su`.
  - **Alternatif:** `adb backup` pada build release *sebelum* hardening (SEC-001). Cara ini mengambil file yang sama dari sandbox (`shared_prefs/`, `databases/`) tanpa root.
  - **Batasan:** cara ini hanya bisa dipakai selama `allowBackup=true`, jadi setelah SEC-001 isi sandbox tidak bisa diperiksa lagi dari luar. Perilaku sesudah perbaikan diverifikasi lewat aplikasi dan test.
- **Perbandingan prefs dan secure storage.**
  - `FlutterSharedPreferences.xml` saat uji hanya berisi `flutter.last_opened_at`, karena belum ada pertanyaan AI dengan key asli. Isi `ai_answer_cache` di perangkat tidak ditunjukkan.
  - `FlutterSecureStorage.xml` berisi entri `…_gemini_api_key` bernilai **ciphertext base64**. String `TESTKEY-palsu` **tidak** ditemukan di file mana pun ([backup-before-isi.txt](evidence/backup-before-isi.txt)). Kebalikannya, catatan di SQLite terbaca langsung. Inilah beda penyimpanan biasa dan secure storage.
- **Crashlytics dengan consent.** Hanya jalur Analytics yang diamati di logcat. Penghapusan laporan Crashlytics tertunda (`deleteUnsentReports`) mengikuti dokumentasi plugin dan tidak diamati langsung di dasbor.
- **Build lokal vs CI.** Perbandingan before/after memakai APK yang dibangun lokal tanpa `google-services.json`, agar build uji tidak mengirim telemetri. Pemeriksaan yang sama dijalankan CI pada APK resmi.
- **Pembersihan.** Saat `flutter test integration_test/...` dijalankan di perangkat, aplikasi dipasang ulang dan data uji ikut hilang. Setelah semua pengujian, paket `com.example.week5_offline_notes` di-uninstall (sebelum Week 15 paket itu memang tidak ada di BlueStacks), properti `log.tag.FA*` dikembalikan ke `INFO`, dan file `.ab` di laptop dihapus.
