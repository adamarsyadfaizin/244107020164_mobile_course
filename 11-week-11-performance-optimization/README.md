# Week 11: Performance Optimization (Offline Notes)

Aplikasi Offline Notes (Week 7–10) diprofiling dalam **mode profile** di BlueStacks dengan 2000 catatan, lalu dioptimasi berdasarkan data, bukan dugaan. Setiap angka before/after berasal dari harness otomatis yang sama, diulang 3× per versi, dan dilaporkan median-nya.

| | |
| --- | --- |
| Kode aktif | [`07-week-7-clean-architecture/`](../07-week-7-clean-architecture/) (proyek Flutter yang sama sejak Week 7) |
| Salinan kode yang diubah | [`lib/`](lib/): snapshot 4 file untuk penilaian. Sumber yang dijalankan tetap di folder 07. |
| Temuan (langkah 2) | [`docs/performance-findings.md`](docs/performance-findings.md): cara mengukur, baseline, 5 temuan, hipotesis yang ditolak, kesalahan alat ukur |
| Laporan (langkah 3–6) | [`docs/performance-report.md`](docs/performance-report.md): flame chart before/after, 4 optimasi + alasan, metrik after, memory profiling |
| Harness profiling | [`integration_test/perf_test.dart`](../07-week-7-clean-architecture/integration_test/perf_test.dart), [`test_driver/perf_driver.dart`](../07-week-7-clean-architecture/test_driver/perf_driver.dart), [`integration_test/devtools_app.dart`](../07-week-7-clean-architecture/integration_test/devtools_app.dart) (sesi DevTools manual) |
| Issue | [#19](https://github.com/adamarsyadfaizin/244107020164_mobile_course/issues/19) |
| Branch | `feature/19-performance` → `develop` (squash) → rilis ke `main` |

## Ringkasan

| Optimasi | Metrik | Before | After |
| --- | --- | ---: | ---: |
| **O1** `select` + widget per pesan di Asisten | build `AssistantPage` / `_Composer` selama streaming | 30 / 30 | **1 / 2** |
| | widget dibangun per frame streaming | 152,6 | **28,7 (−81 %)** |
| **O2** hapus tanpa spinner + perbaikan crash | posisi scroll setelah hapus (dari 1480 px) | 0 px | **1480 px** |
| | exception `ref` unmounted per run | 1–2 | **0** |
| **O3** tab dibangun saat pertama dibuka | load tab Bacaan (SQLite + HTTP) saat start | 1× | **0×** |
| **O4** `autoDispose` detail catatan (dari diff heap) | `noteDetailProvider` setelah detail ditutup | tersimpan | **dilepas** |
| *tidak diubah* | start → daftar tampil | 108 ms | 111 ms |
| *tidak diubah* | scroll: frame build rata-rata | 2,33 ms | 2,64 ms (noise) |

Tabel lengkap, termasuk yang tidak membaik dan trade-off-nya, ada di [laporan bagian 4](docs/performance-report.md#4-hasil-after-median-3-run).

## Flame chart

Satu frame streaming asisten dengan durasi BUILD median. Skala sumbu X sama (0–4 ms). Merah = widget halaman Asisten.

| Sebelum: 358 widget, 2,15 ms per frame | Sesudah: 50 widget, 0,64 ms per frame |
| --- | --- |
| ![before](screenshots/before-profile.png) | ![after](screenshots/after-profile.png) |

## Screenshot DevTools (mode profile, BlueStacks)

| | |
| --- | --- |
| ![frames](screenshots/devtools-after-streaming-frames.jpg) **Performance**: frame chart selama streaming (kode after), analisis satu frame: Build 4,7 ms, Raster 2,4 ms, tanpa jank | ![memory](screenshots/devtools-memory-profile-2000-notes.jpg) **Memory**: heap Dart ~19 MB; 2000 `Note` hanya 62,5 KB |
| ![diff](screenshots/devtools-memory-diff-detail-x5-before-fix.jpg) **Diff Snapshots**: buka-tutup detail 5× → `FutureProviderElement` +1 *persisted*, ditemukan di sini lalu diperbaiki (O4) | |

## Bukti mesin hijau

Dijalankan di `07-week-7-clean-architecture/` dengan Flutter 3.47.1. Output lengkap ada di [`docs/evidence/analyze.txt`](docs/evidence/analyze.txt) dan [`docs/evidence/test.txt`](docs/evidence/test.txt).

```
$ dart format --output=none --set-exit-if-changed lib test integration_test test_driver
Formatted 72 files (0 changed)

$ flutter analyze
Analyzing 07-week-7-clean-architecture...
No issues found!

$ flutter test
performance_widget_test.dart: 3/3   (baru, merah di kode lama)
memory_leak_test.dart: 2/2          (baru, leak tracker + autoDispose)
… (test Week 5–10 tetap hijau)
00:23 +74: All tests passed!
```

Bukti merah→hijau: [`red-perf.txt`](docs/evidence/red-perf.txt) → [`green-perf.txt`](docs/evidence/green-perf.txt), [`red-autodispose.txt`](docs/evidence/red-autodispose.txt) → [`green-autodispose.txt`](docs/evidence/green-autodispose.txt). Kontrol negatif leak test: [`leak-negative-control.txt`](docs/evidence/leak-negative-control.txt).

## Cara mengulang pengukuran

```powershell
cd 07-week-7-clean-architecture
$env:PERF_LABEL = "after-1"
flutter drive --profile --no-dds -d <device> --driver=test_driver/perf_driver.dart --target=integration_test/perf_test.dart
```

Hasilnya `build/perf/after-1.json` beserta file timeline. Ringkasan median dibuat dengan [`docs/tools/summarize.py`](docs/tools/summarize.py), dan flame chart dengan [`docs/tools/flame.py`](docs/tools/flame.py). Harness memakai database terpisah `perf_notes.db`, sehingga catatan asli di perangkat tidak tersentuh. `--no-dds` wajib; tanpa itu `watchPerformance` gagal tersambung ke VM service.

Sesi DevTools manual dengan data yang sama:

```powershell
flutter run --profile -d <device> -t integration_test/devtools_app.dart
```

## Refleksi

**1. Optimasi mana yang memberikan dampak terbesar dan mengapa?**
Secara angka, **O1 (rebuild selektif di Asisten)**: widget yang dibangun per frame streaming turun 81 % (152,6 → 28,7) dan `AssistantPage` turun dari 30 build ke 1. Dampaknya besar karena streaming adalah satu-satunya tempat di aplikasi ini yang memicu rebuild **terus-menerus**, puluhan kali per jawaban. Biaya kecil per frame (358 widget) jadi dikali banyak frame. Sebaliknya, yang paling terasa bagi pengguna adalah **O2**: sebelumnya menghapus catatan ke-50 melempar pengguna ke atas daftar dan memicu crash async yang membuat chip "dirty" salah. Itu bug UX nyata, bukan sekadar milidetik.

**2. Bagaimana memverifikasi bahwa optimasi benar-benar berdampak (bukan placebo)?**
- Setiap optimasi punya test yang **merah di kode lama** lalu hijau. Kalau test-nya sudah hijau sebelum perubahan, berarti test itu tidak mengukur apa-apa. Ini pernah terjadi dua kali: test hapus yang lulus dengan repository palsu yang instan, dan leak test yang tidak aktif tanpa `LeakTesting.enable()`. Leak test kemudian dibuktikan dengan **kontrol negatif** (`dispose()` sengaja dihapus → 10 controller terdeteksi).
- Angka before/after diambil dengan **harness identik**, 3 run per versi, dan dilaporkan median beserta nilai tiap run. Run yang tidak selesai ditolak otomatis.
- Saya membandingkan dengan metrik yang **tidak** saya sentuh. Scroll berubah ±0,3 ms ke arah yang berbeda di dua set pengukuran, padahal kodenya tidak diubah. Itu menjadi ukuran noise: perubahan sekecil itu di metrik lain juga tidak saya klaim sebagai perbaikan (misalnya hapus 88 → 79 ms).
- Empat kali angka awal ternyata salah karena alat ukurnya ("hapus 2,3 detik" ternyata overhead VM service). Jadi alat ukur juga harus diverifikasi, bukan hanya aplikasinya.

**3. Apa trade-off dari optimasi yang diterapkan?**
- **O1:** kode Asisten lebih panjang dan lebih tersebar (empat widget dengan `select` masing-masing), dan `_MessageItem` perlu penjaga indeks. Developer berikutnya harus paham kenapa tidak cukup satu `watch`.
- **O2:** *stale-while-revalidate* berarti daftar lama tetap tampil sebentar tanpa indikator loading. Total build saat hapus naik (924 → 1.333) karena daftar tetap di tengah dan membangun 13 tile, bukan 9 tile di atas. Frame terburuk sama (7,5 vs 7,6 ms).
- **O3:** membuka tab Bacaan pertama kali sedikit lebih lambat karena datanya baru dimuat saat itu, bukan sudah siap di latar belakang.
- **O4:** membuka catatan yang sama lagi membaca ulang satu baris dari SQLite, bukan dari memori.

**4. Kapan sebaiknya menghindari premature optimization?**
Saat belum ada **data** yang menunjukkan masalah, atau saat masalahnya tidak dialami pengguna. Dari membaca kode saya menduga tiga hal: DB dibuka berulang, 2000 catatan perlu pagination, dan gambar perlu di-cache. Ketiganya ditolak oleh data: buka DB 0,007 ms, ambil 2000 catatan 21,7 ms, dan aplikasi tidak memuat gambar. Kalau tetap dikerjakan, misalnya pagination SQL, pencarian harus pindah ke `LIKE` di SQL dan kode bertambah rumit tanpa manfaat yang terukur. Raster yang tinggi juga tidak saya "optimasi" karena GPU BlueStacks diemulasikan; tanpa perangkat fisik, perubahan itu tidak bisa dibuktikan. Urutannya: ukur → temukan bottleneck nyata → ubah satu hal → ukur ulang dengan cara yang sama.
