# Release report: Offline Notes beta internal (Week 14)

Aplikasi: Offline Notes (`07-week-7-clean-architecture`), kanal beta `com.example.week5_offline_notes.beta`.
Issue: #31. Proyek Firebase: `campus-notify-27d27`. Tester: 1 orang (pemilik repo).
Tanggal uji: 11 Desember 2026. Perangkat: BlueStacks, Android 9, model SM-G998B (1600×900).

## 1. Ringkasan dan keputusan

| Kandidat | Hasil | Keputusan |
| --- | --- | --- |
| `1.2.0-beta.1+3` | Terdistribusi dan terpasang. Crash dan non-fatal terlihat di Crashlytics. Event `notes_sync` sukses terkirim. **Event offline tidak pernah terkirim** (bug), dan Google Analytics belum aktif di proyek. | **Tahan.** Jangan diperluas. Perbaiki di beta.2. |
| `1.2.0-beta.2+4` | Fix T1 terbukti: event `result=offline` terkirim, terlihat di logcat **dan** DebugView. Non-fatal masuk Crashlytics dengan `git_sha=a3b7721e6079`. Ada temuan baru: tanda tangan berubah antar-build (T11), dan mapping R8 masih terbuka (T5). | **Lanjut hanya untuk tester internal yang sama. Tahan perluasan** sampai T5, T11 dan opt-in telemetri selesai. |

Beta belum diperluas ke tester lain. Alasannya ada di [bagian 7](#7-keputusan-tahan-atau-lanjut).

## 2. Kandidat rilis

| | beta.1 | beta.2 |
| --- | --- | --- |
| Versi (pubspec) | `1.2.0-beta.1+3` | `1.2.0-beta.2+4` |
| versionName / versionCode | 1.2.0-beta.1 / 3 | 1.2.0-beta.2 / 4 |
| Commit | `ba72abd` (squash PR #32) | `a3b7721` (squash PR #33) |
| Tag | `v1.2.0-beta.1` | `v1.2.0-beta.2` |
| CI PR | run #40 sukses | run PR #33 sukses, run push `develop` sukses |
| CI tag (build beta) | run #42 sukses ([log](https://github.com/adamarsyadfaizin/244107020164_mobile_course/actions/runs/48783543791)) | run #45 sukses ([log](https://github.com/adamarsyadfaizin/244107020164_mobile_course/actions/runs/48794338109)) |
| Pemeriksaan | format 0 berubah, `analyze --fatal-infos` bersih, 118 test lulus, cek izin `aapt2` (tanpa AD_ID/ADSERVICES) | format 0 berubah, analyze bersih, 120 test lulus, cek izin `aapt2` |
| Artefak | `android-beta-1.2.0-beta.1+3-run42` | `android-beta-1.2.0-beta.2+4-run45` |
| sha256 APK | `8ceca785…62f5eb` | `ceb8d0db…dd05a32` |
| sha256 AAB | `f4b59de3…6e869c` | `e0da5fbe…2d47f132` |

Build beta dibuat di CI dari tag `v*-beta*`: `-Pbeta=true` (suffix `.beta`, terpasang terpisah dari aplikasi asli), `--dart-define=BETA=true` (menu "Uji beta" di Pengaturan), dan `--dart-define=GIT_SHA=<12 karakter>`. Bukti isi `build-info.txt`: [beta1](evidence/beta1-build-info.txt), [beta2](evidence/beta2-build-info.txt).

AAB dibuat dan disimpan sebagai artefak (syarat Play Console). AAB tidak diunggah ke Play Internal testing karena repo ini tidak punya akun Play Console. Yang didistribusikan adalah APK dari artefak yang sama, lewat Firebase App Distribution.

## 3. Distribusi

- Kanal: Firebase App Distribution, aplikasi "Offline Notes Beta".
- Tester: 1 undangan (email pemilik, disamarkan di screenshot).
- Perintah: `firebase appdistribution:distribute app-release.apk --app <appId beta> --testers <email> --release-notes-file release-notes.txt`. Keluaran CLI dengan URL disamarkan: [beta1-appdistribution-cli.txt](evidence/beta1-appdistribution-cli.txt).
- Release notes berisi commit, tag, run CI, apa yang baru, 3 langkah uji, dan batasan (ditandatangani debug key, jangan isi data pribadi).
- Biner yang dipasang di perangkat **diunduh kembali dari App Distribution**, bukan dari folder build lokal. sha256-nya sama dengan artefak CI: beta.1 `8ceca785…`, beta.2 `ceb8d0db…`.
- beta.2: dua unggahan pertama gagal di jaringan (`Failed to make request`). Percobaan ketiga berhasil: `RELEASE_CREATED`, release notes tersimpan, dibagikan ke tester ([log](evidence/beta2-appdistribution-cli.txt)).

![Rilis beta.1 di App Distribution](../screenshots/10-appdistribution-rilis-beta1.png)
![Rilis beta.2 di App Distribution](../screenshots/16-appdistribution-rilis-beta2.png)

Catatan jujur: dasbor menulis *Downloaded 0*. APK dipasang lewat `adb install` dari biner yang diunduh CLI, bukan lewat aplikasi Firebase App Tester di perangkat, jadi unduhan tidak tercatat atas nama tester. Undangan *Accepted 1*.

## 4. Uji di perangkat (beta.1)

| # | Langkah | Hasil yang diharapkan | Hasil | Bukti |
| --- | --- | --- | --- | --- |
| 1 | Pasang APK dari App Distribution | versionName 1.2.0-beta.1, code 3, paket `.beta` | ✅ `adb install` Success, `dumpsys` cocok | log |
| 2 | Buka aplikasi | Firebase init, Crashlytics aktif hanya di release | ✅ `FirebaseApp initialization successful`, Crashlytics 21.1.0 | logcat baris 12 |
| 3 | Tambah 2 catatan → sinkron | "0 dirty", event `notes_sync result=success` | ✅ snackbar "2 catatan berhasil disinkronkan" | ![](../screenshots/02-beta1-sinkron-sukses.png) |
| 4 | Tambah catatan → sinkron (logging VERBOSE aktif) | event berisi hanya `result` dan `synced_count` | ✅ `result=success, synced_count=1`. Tidak ada judul catatan (grep 0) | logcat baris 106 |
| 5 | Pengaturan → Uji beta → non-fatal | snackbar dan laporan non-fatal | ✅ snackbar, issue non-fatal di Crashlytics | ![](../screenshots/04-beta1-nonfatal-terkirim.png) |
| 6 | Mode offline → sinkron | snackbar dan event `result=offline` | ❌ snackbar muncul, **event tidak terkirim** (tidak ada baris FA sama sekali antara 20:05:29 dan 20:06:09) | ![](../screenshots/06-beta1-mode-offline.png) |
| 7 | Crash uji (dengan dialog konfirmasi) → buka lagi | crash, lalu laporan terkirim saat dibuka ulang | ✅ `FirebaseCrashlyticsTestCrash`, lalu `crashlyticsreports-pa.googleapis.com` Status 200 | ![](../screenshots/05-beta1-konfirmasi-crash.png) |

Log lengkap yang sudah disamarkan: [beta1-logcat-redacted.txt](evidence/beta1-logcat-redacted.txt) (685 baris).

## 4b. Uji ulang di perangkat (beta.2)

| # | Langkah | Hasil yang diharapkan | Hasil | Bukti |
| --- | --- | --- | --- | --- |
| 1 | `adb install -r` di atas beta.1 | upgrade | ❌ `INSTALL_FAILED_UPDATE_INCOMPATIBLE`: sertifikat beta.1 `cf427a51…` berbeda dari beta.2 `c9684e37…` (temuan T11). Paket `.beta` di-uninstall (hanya berisi catatan uji sesi ini), lalu dipasang ulang. | `apksigner verify --print-certs` |
| 2 | Buka aplikasi | versi 1.2.0-beta.2 (4), menu uji menampilkan SHA | ✅ "Build a3b7721e6079" | ![](../screenshots/09-beta2-menu-uji-beta-sha.png) |
| 3 | Tambah catatan → sinkron | `result=success, synced_count=1` | ✅ 21:07:26, unggahan 204 | ![](../screenshots/07-beta2-sinkron-sukses.png) |
| 4 | Pengaturan → Force offline → tambah catatan → sinkron | snackbar, chip "1 dirty" tetap tampil, event `result=offline` | ✅ `result=offline, synced_count=0` pada 21:07:52, unggahan 204 | ![](../screenshots/08-beta2-offline-event-terkirim.png) |
| 5 | Non-fatal uji → buka ulang | laporan dengan `git_sha` beta.2 | ✅ Crashlytics: 1.2.0-beta.2 (4), `git_sha=a3b7721e6079` | ![](../screenshots/19-crashlytics-nonfatal-beta2-git-sha.png) |

Log beta.2 yang sudah disamarkan: [beta2-logcat-redacted.txt](evidence/beta2-logcat-redacted.txt). Yang disimpan hanya baris dari proses aplikasi dan baris Analytics yang relevan. Penyamaran dilakukan berdasarkan nama field.

## 5. Monitoring

### Crashlytics

- Dikumpulkan **hanya di build release**. Manifest menulis `firebase_crashlytics_collection_enabled=false`, lalu Dart menyalakannya bila `kReleaseMode`. Debug dan test tidak mengirim apa pun.
- Handler fatal: `FlutterError.onError` dan `PlatformDispatcher.onError`.
- Custom key: `git_sha` dan `channel`. Tidak ada user ID.

![Crash dan non-fatal](../screenshots/13-crashlytics-crash-dan-nonfatal.png)

| Bukti di dasbor | Nilai |
| --- | --- |
| Issue crash | `q2.run`, `FirebaseCrashlyticsTestCrash`, versi 1.2.0-beta.1 (3), 1 event, 1 user |
| Issue non-fatal | `_BetaToolsSection.build.<fn>`, `FlutterError - Bad state: Error non-fatal uji…` |
| Perangkat | Samsung SM-G998B, Android 9 |
| Waktu event crash | 11 Des 2026 20:06:09, sama dengan logcat |
| Custom key | `channel=beta`, `git_sha=ba72abd59866` (cocok dengan commit kandidat) |

![Detail dan stack trace](../screenshots/14-crashlytics-detail-stacktrace.png)
![Custom keys](../screenshots/15-crashlytics-custom-keys.png)

### Analytics: satu event non-sensitif

| Event | Parameter | Nilai yang mungkin | Tidak pernah dikirim |
| --- | --- | --- | --- |
| `notes_sync` | `result` | `success`, `offline`, `error`, `busy` | judul, isi, ID catatan, teks error, email, token |
| | `synced_count` | bilangan bulat ≥ 0 | |

Parameter dibentuk oleh satu kelas (`NotesSyncEvent`), dan test memastikan kuncinya hanya dua itu (whitelist). Izin `AD_ID` dan `ACCESS_ADSERVICES_*` yang disuntikkan SDK dihapus dengan `tools:node="remove"`. Pengumpulan advertising ID dan SSAID serta sinyal personalisasi iklan dimatikan di manifest. CI gagal bila izin itu muncul lagi.

Status Google Analytics:
1. Saat uji beta.1, GA **belum diaktifkan** di proyek. Event tercatat di perangkat (`Logging event … notes_sync`) dan unggahan mendapat 204, tetapi log menulis `Did not find measurement config`, sehingga event tidak masuk ke property mana pun.
   ![GA belum aktif](../screenshots/11-ga-belum-aktif.png)
2. GA diaktifkan (lokasi Indonesia, **semua opsi berbagi data dimatikan**). Property `campus-notify-27d27` terbentuk dengan stream "Offline Notes Beta".
   ![GA aktif](../screenshots/12-ga-aktif-stream-beta.png)
3. Uji beta.2: aplikasi sekarang mendapat konfigurasi (`onConfigFetched`, `config_version` muncul untuk paket `.beta`). DebugView menampilkan `notes_sync` dengan parameter `result` dan `synced_count`, nilai `success` (9:07:27 PM) dan **`offline` (9:07:53 PM)**, sama dengan waktu di logcat.
   ![DebugView parameter](../screenshots/17-debugview-notes-sync-param.png)
   ![DebugView success + offline](../screenshots/18-debugview-result-success-offline.png)

## 6. Temuan

| # | Temuan | Bukti | Dampak | Status |
| --- | --- | --- | --- | --- |
| T1 | Event `notes_sync` offline tidak pernah terkirim. Halaman menolak sinkron saat offline sebelum memanggil notifier. | Uji #6: tidak ada baris FA. Test widget baru merah (`Expected ['offline'], Actual []`, [bukti](evidence/beta2-test-offline-merah.txt)). | Metrik offline selalu 0, jadi keputusan rilis berdasarkan data ini salah. | Diperbaiki di beta.2 (PR #33) |
| T2 | Exception tak terduga saat sinkron membuat state tertahan di loading (chip tidak kembali). | Test merah [beta1-test-stuck-merah.txt](evidence/beta1-test-stuck-merah.txt) | UI macet sampai aplikasi ditutup | Diperbaiki sebelum beta.1 (PR #32) |
| T3 | SDK Analytics menyuntikkan izin `AD_ID` dan `ACCESS_ADSERVICES_*` ke APK. | `aapt2 dump permissions` pada build percobaan | Melanggar prinsip data minimal. Wajib dideklarasikan di Play. | Dihapus. CI menolak bila muncul lagi |
| T4 | Google Analytics belum aktif di proyek Firebase. | Screenshot 11, `Did not find measurement config` | Event hilang tanpa error | GA diaktifkan, diverifikasi di beta.2 |
| T5 | Stack trace Android masih teracak R8 (`q2.run`). | Screenshot 14 | Laporan crash native sulit dibaca. Frame Dart tetap terbaca. | **Terbuka.** Task `uploadCrashlyticsMappingFileRelease` ada di Gradle, tetapi unggahan belum terbukti (keluaran Gradle disembunyikan `flutter build`). |
| T6 | Event crash membawa key `flutter_error_exception/reason` sisa non-fatal sebelumnya di sesi yang sama. | Screenshot 15 | Bisa menyesatkan: crash terlihat seolah disebabkan error non-fatal | Terbuka. Dicatat untuk triase: baca key bersama waktu event. |
| T7 | Peringatan "Impeller opt-out deprecated". | logcat baris 21–29 | Tidak memblokir | Bukan dari aplikasi: `aapt2` tidak menemukan `EnableImpeller` di manifest APK. Diduga dari engine di emulator. |
| T8 | Peluncuran ulang setelah crash menggantung sekitar 58 detik. | logcat (`Activity pause timeout`, `+58s658ms`) | Tidak memblokir | Diduga artefak BlueStacks. Perlu diuji di perangkat fisik. |
| T9 | Aplikasi asli (`com.example.week5_offline_notes`) tidak ada di BlueStacks saat uji dimulai. | `pm list packages -3` kosong | Tidak terkait beta (paket beta terpisah) | Dicatat. Tidak ada yang dihapus. |
| T10 | Build AAB lokal gagal "strip debug symbols" (cmdline-tools tidak terpasang). | keluaran `flutter build appbundle` | Hanya lingkungan lokal | Kandidat dibangun di CI |
| T11 | Setiap run CI menandatangani dengan debug keystore baru, sehingga beta.2 tidak bisa menimpa beta.1. | `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, sertifikat `cf427a51…` dan `c9684e37…`. Di Crashlytics, 1 tester terhitung "2 users". | Tester harus uninstall (data beta hilang), dan metrik pengguna terhitung ganda | **Terbuka.** Tanda tangani dengan keystore tetap dari secret CI. |

## 7. Keputusan: tahan atau lanjut

Aturan yang dipakai:
- **Tahan** bila ada crash baru yang bukan crash uji, data monitoring hilang atau salah (seperti T1 dan T4), ada data sensitif yang terkirim, atau build yang diuji tidak bisa dilacak ke commit.
- **Lanjut (perluas tester)** hanya bila semua langkah uji lulus di build dari CI, laporan crash dan non-fatal terlihat di dasbor dengan `git_sha` yang benar, event terlihat di Analytics, dan tidak ada temuan terbuka berdampak tinggi.

beta.1: **tahan** karena T1 dan T4.

beta.2: T1 dan T4 terbukti selesai di perangkat dan di dasbor. Masih terbuka T5 (stack trace native tidak terbaca) dan T11 (tester tidak bisa upgrade, metrik pengguna ganda). Keduanya merusak kualitas data bila tester bertambah. Keputusan: **beta.2 tetap dipakai tester internal, perluasan ditahan** sampai T5 dan T11 selesai dan opt-in telemetri ada.

Langkah berikutnya:
1. Buktikan unggahan mapping R8 (T5): simpan `mapping.txt` sebagai artefak dan periksa task Crashlytics dengan `--verbose` di CI. Kriteria lulus: frame `q2.run` tampil dengan nama kelas asli.
2. Uji di satu perangkat fisik dengan Google Play services (T7, T8).
3. Sebelum tester bertambah: tambahkan persetujuan (opt-in) telemetri di Pengaturan, dan beri tahu tester data apa yang dikumpulkan.
4. T11: tanda tangani build beta dengan keystore tetap (upload key) dari secret CI. Ini juga syarat Play Internal testing.

## 8. Data yang tidak boleh dikirim ke monitoring

- Isi atau judul catatan, kata kunci pencarian, pertanyaan dan jawaban Asisten AI.
- API key Gemini, token FCM, token auth, isi `google-services.json` di luar build.
- Email, nama, NIM, nomor HP, NIK, dan identitas lain. Tidak ada `setUserIdentifier`.
- Advertising ID dan SSAID (dimatikan, izin dihapus).
- Pesan error mentah yang bisa memuat data pengguna. Event hanya mengirim kategori `result`. Teks error hanya masuk Crashlytics untuk error buatan sendiri (`beta_test_nonfatal`, `notes_sync`).

Catatan: Firebase API key memang ada di APK dan `google-services.json` (itu pengenal proyek, bukan rahasia). File tersebut tetap tidak di-commit: CI menulisnya dari secret `GOOGLE_SERVICES_JSON_B64`.

## 9. Penggunaan AI (Sonnet)

Sonnet dipakai sebagai agen read-only untuk menganalisis log beta.1. Agen ini tidak menjalankan build, adb, atau perubahan apa pun.

**Konteks yang diberikan:**
- `beta1-logcat-redacted.txt` (log beta.1 yang sudah disamarkan),
- source telemetri dan notifier,
- `git diff` fix yang belum di-commit,
- daftar pertanyaan (a)–(f): event yang hilang, peringatan FA-SVC, bukti crash dan non-fatal, stack trace, Impeller, dan privasi.

Diminta: hipotesis, bukti per baris log, tingkat keyakinan, cara verifikasi, dan dampak rilis.

**Penyamaran sebelum dikirim:**
- `app_instance_id`, ID mapping, dan ID layar diganti `<id>`.
- Timestamp milidetik, nomor proyek, dan angka panjang diganti `<num>`.
- Query URL diganti `<query>`, hash diganti `<hex>`.
- Pemeriksaan: tidak ada `@`, `AIza`, atau email.

Tiga hal **terlewat** penyamaran dan justru ditemukan Sonnet: `firebase_instance_id`, `resettable_device_id` milik aplikasi launcher lain, dan `fabric.org_id`. Regex lama juga menggabungkan beberapa baris. Ketiganya disamarkan ulang (`<id>`, `<ad-id>`, `<org-id>`) dan baris dipisah lagi sebelum log masuk repo. Pelajaran: daftar pola harus dibuat dari nama field, bukan hanya bentuk nilai.

**Verifikasi tiap saran:**

| Saran Sonnet | Keyakinan Sonnet | Cara verifikasi | Hasil |
| --- | --- | --- | --- |
| Event offline tidak terkirim karena jalur pintas di halaman | tinggi | test widget dibuat dulu dan merah, lalu fix, lalu hijau; uji ulang di beta.2 | **Diterima** (T1) |
| Jalur `forceOffline` di `SyncNotes` jadi kode mati | – | `sync_notes_test.dart:44` masih menguji aturan itu di lapisan domain | **Ditolak.** Tetap dipertahankan sebagai penjaga domain. |
| "Config not found" karena GMS BlueStacks menolak debug key | sedang | Konsol Firebase: GA belum aktif di proyek. Setelah GA aktif, build beta.2 dengan debug key di BlueStacks yang sama langsung mendapat `config_version`. | **Hipotesis ditolak.** Penyebab sebenarnya T4. Pengamatannya ("app kita tidak punya `config_version`") benar dan berguna. |
| Non-fatal belum terbukti, karena logcat tidak menunjukkannya | – | dasbor Crashlytics | **Diterima sebagian.** Benar logcat tidak cukup, dan dasbor membuktikan non-fatal masuk (screenshot 13). |
| Mapping R8 mungkin tidak terunggah | sedang | `gradlew :app:tasks` (task ada), dasbor (`q2.run` masih teracak) | **Diterima** sebagai temuan terbuka (T5) |
| Impeller opt-out bukan dari kode kita | rendah | `aapt2 dump xmltree` manifest APK: tidak ada `EnableImpeller` | **Diterima** (T7) |
| Redaksi log bocor (3 ID) | tinggi | grep nama field di file | **Diterima.** Sudah diperbaiki. |
| Telemetri menyala tanpa persetujuan pengguna | tinggi | baca `firebase_telemetry.dart` | **Diterima** sebagai syarat sebelum beta diperluas |
| Relaunch 58 detik adalah artefak emulator | rendah | belum ada perangkat fisik | **Belum diverifikasi** (T8) |
| Key `FlutterSecureStorage…OAEP` dihapus, API key mungkin hilang | rendah | perlu memasukkan API key asli untuk diuji, dan itu tidak dilakukan | **Belum diverifikasi** |

## 10. Syarat layanan yang disetujui

Atas izin pemilik akun, satu persetujuan dilakukan saat mengaktifkan Google Analytics:
- **Google Analytics Terms** (lokasi Indonesia).
- Opsi berbagi data yang **dimatikan**: Google Products and Services, Benchmarking, Technical support, Account specialists.
- Measurement Controller-Controller Data Protection Terms tidak disetujui, karena hanya diperlukan bila berbagi data ke produk Google.

Crashlytics dan App Distribution sudah aktif tanpa dialog persetujuan baru.

## 11. Refleksi

**Bukti apa yang diperlukan sebelum beta diperluas?**
- Build yang diuji berasal dari CI, dan sha256 serta `git_sha` di dasbor cocok dengan commit kandidat.
- Semua langkah uji lulus di perangkat.
- Crash dan non-fatal uji terlihat di Crashlytics dengan versi yang benar, dan stack trace terbaca (mapping).
- Event terlihat di Analytics (DebugView atau laporan), bukan hanya di logcat.
- Tidak ada temuan terbuka berdampak tinggi.
- Tester baru sudah diberi tahu data yang dikumpulkan.

beta.1 gagal di dua butir. Kegagalan itu justru terlihat karena event diperiksa di dua tempat: perangkat dan dasbor.

**Bagaimana memutuskan tahan atau lanjut?**
- Dengan aturan yang ditulis **sebelum** melihat data (bagian 7), supaya keputusan tidak mengikuti harapan.
- Masalah yang membuat data monitoring salah sama beratnya dengan crash, karena keputusan berikutnya bergantung pada data itu.
- Masalah lingkungan yang tidak terkait pengguna (Impeller, emulator) dicatat sebagai pengawasan, tidak menahan rilis.

**Data apa yang tidak boleh dikirim ke monitoring?**
- Semua isi buatan pengguna dan identitas pribadi (lihat bagian 8).
- Monitoring cukup menjawab "apa yang gagal, di versi mana, seberapa sering", bukan "siapa menulis apa".
- Karena itu event hanya membawa kategori dan angka, dan parameternya dikunci oleh test.
