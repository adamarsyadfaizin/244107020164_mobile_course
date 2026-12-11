# Week 14: Deployment & Monitoring

Aplikasi: Offline Notes (kode di [`07-week-7-clean-architecture`](../07-week-7-clean-architecture)), kanal beta `com.example.week5_offline_notes.beta`.
Laporan lengkap: **[docs/release-report.md](docs/release-report.md)**. Issue: #31.

## Ringkasan

| Tugas | Hasil |
| --- | --- |
| 1. Kandidat beta | `1.2.0-beta.1+3` (tag `v1.2.0-beta.1`, CI run #42) dan `1.2.0-beta.2+4` (tag `v1.2.0-beta.2`, CI run #45). APK dan AAB release dibangun di CI, dengan sha256 dan commit tercatat di `build-info.txt`. |
| 2. Distribusi | Firebase App Distribution ke 1 tester. APK diunduh kembali dari App Distribution lalu dipasang di BlueStacks (Android 9). |
| 3. Monitoring | Crashlytics (fatal + non-fatal, key `git_sha` dan `channel`) dan satu event Analytics `notes_sync` (`result`, `synced_count`). Diverifikasi di dasbor. |
| 4. Laporan | [docs/release-report.md](docs/release-report.md): bukti distribusi, hasil uji, 11 temuan, dampak, keputusan, langkah berikutnya. |
| 5. AI | Sonnet menganalisis log beta yang sudah disamarkan. Setiap sarannya diverifikasi: 6 diterima (1 sebagian), 2 ditolak, 2 belum bisa diverifikasi (bagian 9 laporan). |

## Arsitektur telemetri

```
main() ── initTelemetry() ── release? ──ya──► FirebaseTelemetry (Crashlytics + Analytics)
                                 └──tidak──► NoopTelemetry (debug/test tidak mengirim apa pun)

NotesNotifier.synchronize() ──► telemetry.logNotesSync(NotesSyncEvent(result, count))
Pengaturan > Uji beta (hanya build BETA=true) ──► recordError(non-fatal) / crashForTest()
```

- Port `Telemetry` di `lib/core/telemetry/telemetry.dart`. Fitur tidak mengimpor Firebase.
- Pengumpulan dimatikan di manifest dan hanya dinyalakan dari Dart pada `kReleaseMode`.
- `google-services.json` tidak di-commit. CI menulisnya dari secret `GOOGLE_SERVICES_JSON_B64`. Tanpa file itu, plugin Gradle Firebase tidak diterapkan dan aplikasi memakai `NoopTelemetry`.
- Izin `AD_ID` dan `ACCESS_ADSERVICES_*` dihapus. Langkah `aapt2` di CI gagal bila izin itu muncul lagi.

## Bukti

| Distribusi dan dasbor | |
| --- | --- |
| ![](screenshots/10-appdistribution-rilis-beta1.png) | ![](screenshots/13-crashlytics-crash-dan-nonfatal.png) |
| Rilis 1.2.0-beta.1 (3) di App Distribution, email tester disamarkan | Crash uji dan non-fatal di Crashlytics |
| ![](screenshots/15-crashlytics-custom-keys.png) | ![](screenshots/12-ga-aktif-stream-beta.png) |
| Key `git_sha=ba72abd59866` dan `channel=beta` | GA diaktifkan, stream "Offline Notes Beta" |

| Uji di perangkat (beta.1) | |
| --- | --- |
| ![](screenshots/02-beta1-sinkron-sukses.png) | ![](screenshots/03-beta1-menu-uji-beta.png) |
| Sinkron sukses, event `result=success` | Menu "Uji beta" dengan `GIT_SHA`, hanya ada di build beta |
| ![](screenshots/06-beta1-mode-offline.png) | ![](screenshots/05-beta1-konfirmasi-crash.png) |
| Mode offline: snackbar muncul, tetapi **event tidak terkirim** (temuan T1) | Crash uji harus dikonfirmasi |

| Uji ulang beta.2 dan DebugView | |
| --- | --- |
| ![](screenshots/08-beta2-offline-event-terkirim.png) | ![](screenshots/18-debugview-result-success-offline.png) |
| beta.2: mode offline, chip "1 dirty" tetap tampil | DebugView: `result = success` dan **`offline`**, fix T1 terbukti |
| ![](screenshots/16-appdistribution-rilis-beta2.png) | ![](screenshots/19-crashlytics-nonfatal-beta2-git-sha.png) |
| Rilis 1.2.0-beta.2 (4) di App Distribution | Non-fatal beta.2 dengan `git_sha=a3b7721e6079` |

Bukti teks (sudah disamarkan) ada di [docs/evidence](docs/evidence):
- `build-info.txt`
- keluaran CLI App Distribution
- logcat beta
- keluaran test merah

## Temuan utama

1. **Event offline tidak pernah terkirim** (beta.1). Halaman menolak sinkron sebelum memanggil notifier. Test unit lulus karena melewati jalur UI. Diperbaiki di PR #33 dengan test widget yang menekan tombol seperti di perangkat (merah lalu hijau), lalu dikirim sebagai beta.2. Hasilnya terbukti di logcat dan DebugView.
2. **Google Analytics belum aktif** di proyek, jadi event tercatat di perangkat tetapi tidak masuk property mana pun. Diaktifkan dengan semua opsi berbagi data dimatikan.
3. **Tanda tangan berubah antar-build CI** (debug keystore baru tiap run), jadi beta.2 tidak bisa menimpa beta.1 dan satu tester terhitung dua pengguna di Crashlytics. Ini temuan terbuka.
4. **Stack trace Android masih teracak R8** dan unggahan mapping belum terbukti. Ini temuan terbuka.

Keputusan: beta.1 **ditahan**. beta.2 lolos uji fix dan tetap untuk tester internal, tetapi **perluasan ditahan** sampai temuan 3 dan 4 selesai dan opt-in telemetri ada. Kriterianya ada di bagian 7 laporan.

## Refleksi singkat

- **Sebelum beta diperluas** perlu bukti dari dua sisi: perangkat (langkah uji lulus) dan dasbor (crash, non-fatal dan event terlihat dengan `git_sha` yang cocok). beta.1 gagal di sini, dan kegagalan itu hanya terlihat karena keduanya diperiksa.
- **Tahan atau lanjut** diputuskan dengan kriteria yang ditulis sebelum melihat data. Data monitoring yang salah dianggap seberat crash.
- **Yang tidak boleh dikirim:** isi catatan, identitas, token dan API key, advertising ID, serta teks error mentah. Event hanya membawa kategori dan angka, dan parameternya dikunci oleh test.
