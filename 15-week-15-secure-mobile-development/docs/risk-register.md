# Risk Register: Offline Notes (Week 15)

Register ini mencatat **risiko sisa** (residual risk) setelah hardening di PR #37, beserta keputusan yang diambil secara sadar.

- **Skala:** sama dengan [threat-model.md](threat-model.md), yaitu Kemungkinan × Dampak (1–3).
- **Pemilik:** pemilik repository (mahasiswa), karena proyek ini dikerjakan seorang diri.
- **Ditinjau ulang:** setiap akhir sprint, atau lebih cepat bila pemicu tertulis terjadi.

## Risiko yang sudah dimitigasi

| Ancaman | Sebelum | Kontrol yang ditambahkan | Risiko sisa | Sesudah |
|---|---|---|---|---|
| T-01 backup | 6 Tinggi | SEC-001 `allowBackup=false` + `dataExtractionRules` | Pengguna kehilangan catatan saat ganti ponsel, karena tidak ada backup otomatis. Ekstraksi masih mungkin di perangkat root (lihat R-01) | 1 × 3 = 3 Sedang |
| T-02 cache AI | 4 Sedang | SEC-003 retensi 1 hari + hapus bersama key | Jawaban hari ini masih plaintext di prefs | 1 × 2 = 2 Rendah |
| T-03 HTTP di Dio | 3 Sedang | SEC-002 `HttpsOnlyInterceptor` + network security config | Client HTTP baru yang tidak dibuat lewat `withHttpsOnly` tidak terlindungi. Ini dicegah lewat review PR, bukan oleh lint | 1 × 1 = 1 Rendah |
| T-05 telemetri | 6 Tinggi | SEC-004 opt-in, default mati | Data crash jauh lebih sedikit karena hanya pengguna yang setuju yang mengirim | 1 × 1 = 1 Rendah |
| T-06 reverse engineering | 4 Sedang | SEC-005 obfuskasi Dart | Literal string dan alur tetap bisa dianalisis. Lihat R-04 | 1 × 2 = 2 Rendah |
| T-11 log | 2 Rendah | SEC-006 log debug-only | Tidak ada yang berarti | 1 Rendah |

## Keputusan penerimaan risiko

| ID | Risiko sisa | Terkait | K × D | Keputusan | Justifikasi | Pemicu tinjau ulang |
|---|---|---|:-:|---|---|---|
| R-01 | SQLite catatan tidak terenkripsi: terbaca pada perangkat root atau ekstraksi forensik | T-15, SEC-008 | 1 × 3 = 3 | **Terima** | Setelah SEC-001, jalur tanpa root sudah tertutup. Android 9+ memakai enkripsi perangkat (FBE) saat perangkat terkunci. SQLCipher menambah library native, mengharuskan manajemen kunci (kunci disimpan di Keystore), dan menuntut migrasi database yang berisiko kehilangan data. Biaya itu tidak sebanding untuk catatan latihan tanpa data sensitif yang diwajibkan | Aplikasi dipakai untuk data pribadi sungguhan, atau dirilis publik |
| R-02 | Tanpa certificate pinning: MITM mungkin bila CA jahat ada di trust store **sistem** | T-04, SEC-009 | 1 × 2 = 2 | **Terima** | Semua domain milik pihak ketiga (`generativelanguage.googleapis.com`, `jsonplaceholder.typicode.com`, Firebase). Mereka bisa merotasi sertifikat atau intermediate kapan saja, sehingga pin yang kedaluwarsa akan mematikan fitur untuk semua pengguna tanpa jalan pulih selain update. Sudah ada HTTPS-only dan hanya CA sistem (CA pengguna tidak dipercaya) | Aplikasi memiliki backend sendiri yang sertifikatnya kita kendalikan |
| R-03 | Release ditandatangani debug key yang berubah di setiap run CI | T-07, SEC-007 | 2 × 3 = 6 | **Tunda (diterima sementara)** | Distribusi saat ini hanya ke 1 tester internal lewat App Distribution, yang mengautentikasi tester. Membuat upload keystore adalah keputusan pemilik dan butuh secret baru di GitHub. Keystore yang hilang berarti aplikasi tidak bisa di-update selamanya, jadi pembuatannya tidak dilakukan otomatis | **Wajib sebelum** distribusi di luar tester internal, atau sebelum unggah ke Play |
| R-04 | Obfuskasi tidak melindungi literal string dan tidak ada deteksi root/hooking/tamper | T-06 | 1 × 2 = 2 | **Terima** | Rahasia tidak pernah disimpan di APK: key milik pengguna dimasukkan saat runtime. Deteksi root mudah dibypass dan menimbulkan false positive di emulator seperti BlueStacks yang dipakai untuk pengujian | Ada logika bisnis atau rahasia server di klien |
| R-05 | `applicationId` masih `com.example.week5_offline_notes` | SEC-010 | 1 × 1 = 1 | **Terima** | Mengganti ID memutus registrasi aplikasi Firebase, dan instalasi lama tidak bisa di-update. Penggantian paling tepat dilakukan bersamaan dengan R-03 | Persiapan rilis Play |
| R-06 | Stack trace Dart di Crashlytics terobfuskasi, dan simbol belum diunggah ke Crashlytics. Artefak `symbols-*` berisi nama asli (DWARF tidak terobfuskasi) dan, karena repo publik, bisa diunduh akun GitHub mana pun selama 7 hari | SEC-005 | 2 × 1 = 2 | **Terima** | Simbol dibutuhkan untuk `flutter symbolize`. Unggah otomatis ke Crashlytics butuh kredensial Firebase di CI, yaitu secret baru yang memperluas akses CI. Artefak simbol yang publik hanya membantu orang yang sudah mau repot menganalisis biner. Source aplikasi ini sendiri juga publik, jadi tujuan obfuskasi di sini adalah kebiasaan rilis yang benar, bukan menyembunyikan kode | Volume crash nyata membuat simbolisasi manual tidak praktis |
| R-07 | Tidak ada app lock: orang yang memegang ponsel tak terkunci bisa membaca catatan | T-14 | 2 × 2 = 4 | **Terima** | Aplikasi tidak punya akun. Kunci layar Android adalah kontrol utama. App lock biometrik menambah gesekan setiap kali aplikasi dibuka | Permintaan pengguna, atau kategori data berubah |
| R-08 | Dependensi tertinggal (29 paket punya versi baru di luar constraint) | T-10, SEC-011 | 1 × 3 = 3 | **Mitigasi berkala** | `pubspec.lock` dan versi Flutter dipatok, sehingga build dapat diulang. Upgrade besar (mis. Riverpod 3.5) dilakukan per PR dengan CI | Ada advisori keamanan untuk paket yang dipakai, atau setiap sprint |
| R-09 | Prompt (catatan yang sudah diredaksi) diproses Gemini, layanan pihak ketiga | A4 | 2 × 2 = 4 | **Terima** | Fitur ini opt-in: pengguna harus memasukkan key sendiri. NIK, nomor HP, dan email diredaksi di perangkat (Week 10). Konteks dibatasi 20 catatan × 200 karakter. Kebijakan data Gemini berlaku untuk akun pemilik key | Redaksi terbukti bocor, atau ada data kategori khusus |
| R-10 | Firebase API key ada di APK (dari `google-services.json`) | T-09 | 1 × 1 = 1 | **Terima** | Firebase API key bukan rahasia: fungsinya hanya mengidentifikasi proyek. Akses dibatasi di sisi Firebase. Berkasnya tetap tidak di-commit (secret CI) | Penyalahgunaan kuota proyek terdeteksi |

## Trade-off yang disadari

- **Keamanan vs kegunaan.**
  - Backup dimatikan, sehingga catatan tidak ikut pindah saat ganti ponsel. Pengguna perlu fitur ekspor manual di masa depan.
  - Consent telemetri default mati, sehingga crash dari pengguna yang tidak setuju tidak terlihat.
- **Keamanan vs jadwal.**
  - SQLCipher (R-01), upload keystore (R-03), dan unggah simbol (R-06) ditunda karena masing-masing butuh migrasi data atau secret baru. Ketiganya tidak muat dengan aman dalam satu sprint bersama perbaikan lain.
  - Lima perbaikan yang dipilih murah, bisa diuji otomatis, dan menutup dua risiko Tinggi (T-01, T-05).
