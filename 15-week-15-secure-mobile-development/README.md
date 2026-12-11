# Week 15: Secure Mobile Development

## Tujuan dan ruang lingkup

Jobsheet ini menilai keamanan aplikasi **Offline Notes** (`07-week-7-clean-architecture`) dengan threat modeling dan OWASP Mobile Top 10 (2024). Temuan yang berisiko diperbaiki di kode dan konfigurasi. Setiap perbaikan dibuktikan dengan perbandingan sebelum/sesudah dan dengan test. Risiko yang tidak diperbaiki diterima secara sadar dan dicatat.

Ruang lingkup:
- Penyimpanan lokal: SQLite, SharedPreferences, secure storage.
- Rahasia: API key Gemini milik pengguna, konfigurasi Firebase, secret CI.
- Jaringan: Dio ke Gemini dan jsonplaceholder, SDK Firebase.
- Privasi telemetri.
- Konfigurasi build/manifest Android.
- Pipeline CI.

Di luar ruang lingkup: backend (aplikasi tidak punya backend) dan iOS.

Issue: #36. Kode: PR #37 (`fix/36-security-hardening`).

| Dokumen | Isi |
|---|---|
| [docs/threat-model.md](docs/threat-model.md) | 4 pertanyaan threat modeling, 7 aset, aliran data dan batas kepercayaan, 15 ancaman dengan kontrol yang ada dan risiko awal (Kemungkinan × Dampak) |
| [docs/security-review.md](docs/security-review.md) | 11 temuan SEC-001…SEC-011 (format ID, Temuan, Bukti, Dampak, Kemungkinan, Severity, Mitigasi, Status), verifikasi, dan keterbatasan pengujian |
| [docs/risk-register.md](docs/risk-register.md) | Risiko sisa setelah hardening dan 10 keputusan penerimaan risiko (R-01…R-10) beserta justifikasi dan pemicu tinjau ulang |
| [docs/ai-review-sonnet.md](docs/ai-review-sonnet.md) | AI Prompt Challenge (Sonnet): konteks yang disamarkan, prompt, verifikasi tiap klaim, checklist, dan Refactoring Challenge |
| [docs/evidence/](docs/evidence/) | Bukti mentah yang sudah diredaksi: isi backup, perbandingan APK, logcat consent, uji jaringan di perangkat, scan rahasia |
| [screenshots/](screenshots/) | Bukti dari BlueStacks (data uji saja) |

## Ringkasan hasil

| ID | OWASP | Perbaikan | Sebelum → sesudah |
|---|---|---|---|
| SEC-001 | M9, M8 | `allowBackup=false`, `fullBackupContent=false`, `dataExtractionRules` | `adb backup`: **6034 byte, 21 entri**, catatan uji terbaca → **47 byte, 0 entri** |
| SEC-002 | M5 | `HttpsOnlyInterceptor` untuk semua Dio + `network_security_config.xml` | Di perangkat, `dart:io` HTTP cleartext **tetap 200** walau config melarang, sehingga guard Dart diperlukan. Sesudahnya Dio menolak `http://` sebelum koneksi dibuat |
| SEC-003 | M9, M6 | Cache jawaban AI hanya hari yang sama, dihapus bersama API key | Cache tanpa batas waktu → maksimal 1 hari, dan kosong setelah key dihapus (unit test) |
| SEC-004 | M6 | Telemetri opt-in, default mati | Logcat release: consent ON 1 event `notes_sync`, dicabut **0** event |
| SEC-005 | M7 | CI `--obfuscate --split-debug-info`, simbol sebagai artefak terpisah, pemeriksaan APK | `NotesNotifier`, `SecureApiKeyRepository`, dll. di `libapp.so`: 1–2 → **0**. `notes_sync` tetap 1 |
| SEC-006 | M6 | Log error Firebase hanya di debug | 3 `debugPrint` release → 0 |

Masih terbuka atau diterima:
- **SEC-007:** debug key. Ditunda sampai pemilik membuat upload keystore (R-03).
- **SEC-008:** SQLite tanpa enkripsi (R-01).
- **SEC-009:** tanpa pinning (R-02).
- **SEC-010:** `com.example` (R-05).
- **SEC-011:** dependensi tertinggal (R-08).

**Test.**
- `flutter test`: 136 lulus (sebelumnya 120; 16 test baru). Test baru ada di `test/security_hardening_test.dart` dan `test/assistant_gemini_data_test.dart`, termasuk negatif dan regresi.
- `integration_test/network_policy_test.dart` lulus 3/3 di BlueStacks.
- CI kini menggagalkan build release bila `allowBackup` bukan `false`, `networkSecurityConfig` hilang, APK `debuggable`, atau nama kelas Dart terbaca.

## Demo penyimpanan: prefs vs secure storage

Jobsheet meminta `adb shell run-as <pkg> ls shared_prefs` dan `cat shared_prefs/FlutterSharedPreferences.xml` pada build debug sendiri.

- **Kendala.** Di BlueStacks (Android 9), `run-as` selalu gagal dengan `setegid(AID_PACKAGE_INFO) failed: Operation not permitted`, bahkan untuk build debug ([bukti](docs/evidence/run-as-bluestacks.txt)). Emulator juga tidak punya `su`.
- **Alternatif.** `adb backup` pada build release sebelum hardening. Cara ini mengambil isi sandbox yang sama tanpa root.
- **Batasan.** Hanya bisa dipakai selama backup aktif.

Data uji yang dipakai:
- catatan `UJIBACKUP judul / isi rahasia UJIBACKUP42`;
- API key palsu `TESTKEY-palsu-0000` (bukan key sungguhan).

| File di backup | Isi |
|---|---|
| `sp/FlutterSharedPreferences.xml` | `flutter.last_opened_at` dalam **plaintext** |
| `db/offline_notes.db-wal` | `UJIBACKUP judulisi rahasia UJIBACKUP42…` dalam **plaintext** |
| `sp/FlutterSecureStorage.xml` | entri `…_gemini_api_key` bernilai **ciphertext base64**. String `TESTKEY-palsu` tidak ada di file mana pun |

Isi lengkapnya ada di [backup-before-isi.txt](docs/evidence/backup-before-isi.txt). Kesimpulannya: secure storage melindungi key, tetapi SQLite dan prefs tidak. Karena itu backup dimatikan (SEC-001), sementara enkripsi SQLite diterima sebagai risiko (R-01).

**Pembersihan setelah demo.**
- Aplikasi uji di-uninstall dari BlueStacks. Paket `com.example.week5_offline_notes` memang belum ada sebelum Week 15.
- `log.tag.FA*` dikembalikan ke `INFO`.
- File `.ab` di laptop dihapus.
- `google-services.json` dikembalikan ke tempatnya dan tetap di-ignore.

## Screenshot

| | |
|---|---|
| ![](screenshots/01-sebelum-catatan-uji.png) Catatan uji pada build sebelum hardening | ![](screenshots/02-sebelum-api-key-palsu-tersimpan.png) API key palsu tersimpan di secure storage |
| ![](screenshots/03-adb-backup-konfirmasi.png) Konfirmasi `adb backup` di perangkat (dipicu sendiri, tanpa password) | ![](screenshots/04-sesudah-update-data-tetap-ada.png) Setelah update ke build hardening: data tetap ada |
| ![](screenshots/05-sesudah-consent-default-mati.png) Switch telemetri, default mati | ![](screenshots/06-consent-dinyalakan.png) Consent dinyalakan: event terkirim |
| ![](screenshots/07-consent-dicabut.png) Consent dicabut: 0 event | |

## Mini Project / Industry Challenge

**Konteks:** Offline Notes akan dibagikan ke kelompok belajar (±30 pengguna) lewat App Distribution.

### Tiga aset kritis dan ancamannya

| Aset | Ancaman utama | OWASP |
|---|---|---|
| Isi catatan (SQLite) | Disalin lewat backup/USB tanpa root, atau dibaca pada perangkat root | M9, M10 |
| API key Gemini pengguna | Terkirim lewat HTTP karena salah konfigurasi, atau bocor ke log | M1, M5 |
| Identitas rilis (APK + kunci tanda tangan) | APK palsu dipasang sebagai update, atau reverse engineering | M7, M8 |

### Dua kontrol wajib

1. **Backup dan ekstraksi data dimatikan** (SEC-001). Kontrol ini menutup jalur termudah pencurian catatan dan biayanya hanya beberapa baris manifest.
2. **HTTPS-only di lapisan Dart** (SEC-002). Kontrol ini melindungi API key dalam transit, karena terbukti kebijakan Android tidak berlaku untuk Dio.

### Dua risiko yang diterima secara sadar

1. **SQLite tanpa enkripsi (R-01).** Jalur tanpa root sudah ditutup, sementara SQLCipher butuh migrasi data dan manajemen kunci.
2. **Tanpa certificate pinning (R-02).** Semua domain milik pihak ketiga, sehingga pin kedaluwarsa bisa mematikan fitur untuk semua pengguna.

### Rencana verifikasi dalam satu sprint (5 hari kerja)

| Hari | Kegiatan | Alat | Kriteria lulus |
|---|---|---|---|
| 1 | Baseline: build release lama, isi data uji, `adb backup`, `aapt2 dump xmltree`, `grep` `libapp.so` | BlueStacks, adb, aapt2 | Bukti sebelum tersimpan dan diredaksi |
| 2 | Terapkan SEC-001 dan SEC-002, tulis test manifest dan test interceptor (negatif + regresi) | `flutter test` | Test baru merah sebelum perubahan dan hijau sesudahnya |
| 3 | Terapkan SEC-003 dan SEC-004, tulis test retensi dan consent | `flutter test`, widget test | 0 kegagalan, golden diperbarui dengan sengaja |
| 4 | Uji perangkat: backup sesudah, integration test jaringan, logcat consent ON/OFF | BlueStacks, logcat | Backup 0 entri, `http://` ditolak, 0 event saat consent mati |
| 5 | CI: obfuskasi + pemeriksaan APK, review PR, dokumentasi risiko | GitHub Actions | Run hijau, artefak simbol ada, risk register disetujui |

### Trade-off

- **Keamanan vs kegunaan.**
  - Tanpa backup, catatan tidak ikut pindah ke ponsel baru. Perlu fitur ekspor manual di masa depan.
  - Consent default mati berarti crash dari pengguna yang tidak setuju tidak terlihat.
  - Retensi cache 1 hari membuat pertanyaan yang sama esok hari memakai kuota lagi.
- **Keamanan vs jadwal.**
  - Upload keystore, SQLCipher, dan unggah simbol Crashlytics masing-masing butuh secret baru atau migrasi data. Ketiganya ditunda dengan pemicu yang jelas, agar sprint ini bisa menutup dua risiko Tinggi dengan perubahan kecil yang teruji.

## Refleksi

**Risiko mana yang paling berdampak, dan mengapa?**
Backup yang aktif (SEC-001). Dampaknya paling nyata karena tidak butuh root, eksploit, atau keahlian khusus. Cukup ponsel tak terkunci, USB debugging, dan satu perintah `adb backup`, lalu seluruh catatan keluar dalam bentuk terbaca. Saya juga baru sadar risiko ini setelah mengujinya: di kode tidak ada baris yang salah, yang ada hanya atribut yang **tidak ditulis**, sehingga default `true` yang berlaku.

**Kontrol mana yang gagal atau belum ada, dan bagaimana prioritas perbaikan ditentukan?**
Yang belum ada: aturan backup, persetujuan telemetri, retensi cache, obfuskasi Dart, dan HTTPS-only di Dart. Kontrol yang "gagal" justru asumsi saya sendiri bahwa larangan cleartext Android juga melindungi Dio. Integration test di perangkat membuktikan `dart:io` tetap mendapat 200. Prioritas ditentukan dari nilai risiko (Kemungkinan × Dampak) dibagi biaya perbaikan. Dua risiko Tinggi yang murah diperbaiki (backup, telemetri) dikerjakan lebih dulu, disusul yang Sedang dan murah. Risiko Tinggi yang mahal dan butuh keputusan pemilik (debug key) ditunda dengan pemicu yang jelas.

**Hasil Sonnet mana yang ditolak setelah verifikasi, dan mengapa?**
1. Klaim bahwa `DioException` yang dikirim ke Crashlytics bisa memuat header API key. Source `dio 5.11.1` menunjukkan `toString()` tidak menyertakan header, dan error asisten memang tidak pernah dikirim ke Crashlytics.
2. Klaim "tidak ada R8". R8 sudah aktif untuk Java/Kotlin (trace Crashlytics `q2.run`); yang belum ada hanya obfuskasi Dart.
3. Klaim clipboard Android 9 sebagai temuan aplikasi, karena aplikasi tidak menyentuh clipboard.

Selain itu ada dua koreksi:
- Kunci cache ternyata hash, bukan prompt.
- Daftar komponen exported kurang satu (`ProfileInstallReceiver`).

Pelajarannya: Sonnet berguna untuk memetakan kategori dan memberi tahu apa yang perlu dicek. Namun klaim tentang perilaku paket atau platform harus dibuktikan dari source atau perangkat. Satu-satunya asumsi Sonnet yang tidak ditandai sebagai ketidakpastian (cleartext default) justru yang salah untuk Flutter.

**Risiko sisa mana yang diterima, dan apa justifikasinya?**
- SQLite tanpa enkripsi (R-01)
- Tanpa pinning (R-02)
- Obfuskasi tanpa anti-tamper (R-04)
- `com.example` (R-05)
- Simbol Crashlytics belum diunggah (R-06)
- Tanpa app lock (R-07)
- Prompt diproses Gemini (R-09)
- Firebase API key di APK (R-10)

Justifikasi dan pemicu tinjau ulang masing-masing ada di [risk-register.md](docs/risk-register.md). Debug key (R-03) **tidak** diterima permanen: statusnya diterima sementara dan wajib selesai sebelum distribusi di luar tester internal.

## Referensi

- OWASP Mobile Top 10 (2024): https://owasp.org/www-project-mobile-top-10/
- OWASP MASVS dan MASTG: https://mas.owasp.org/
- Android: Auto Backup dan `dataExtractionRules`: https://developer.android.com/identity/data/autobackup
- Android: Network security configuration: https://developer.android.com/privacy-and-security/security-config
- Flutter: Obfuscating Dart code: https://docs.flutter.dev/deployment/obfuscate
- README `flutter_secure_storage` 11.2.0 dan source `dio` 5.11.1 (dibaca dari pub cache lokal)
- Firebase Crashlytics: opt-in reporting (`setCrashlyticsCollectionEnabled`, `deleteUnsentReports`)
