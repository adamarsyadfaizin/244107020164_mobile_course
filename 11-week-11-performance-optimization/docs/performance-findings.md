# Temuan Profiling (Langkah 2): Offline Notes, Baseline

Aplikasi yang diprofiling: Offline Notes (proyek Week 7–10, folder [`07-week-7-clean-architecture/`](../../07-week-7-clean-architecture/)), commit `58263bb` (sebelum optimasi).

## Cara mengukur

| | |
| --- | --- |
| Perangkat | BlueStacks 5 (Android 9, x86_64, layar 1600×900). Vsync emulator terukur ~30 Hz (jarak antar-frame 33 ms di timeline). |
| Mode | `flutter drive --profile --no-dds` (AOT, tanpa overhead debug) |
| Harness | [`integration_test/perf_test.dart`](../../07-week-7-clean-architecture/integration_test/perf_test.dart) + [`test_driver/perf_driver.dart`](../../07-week-7-clean-architecture/test_driver/perf_driver.dart) |
| Data | **2000 catatan** di `perf_notes.db`, database terpisah, sehingga catatan asli pengguna di perangkat tidak tersentuh. Disemai ulang setiap run. |
| Skenario | start → scroll cepat (4× fling turun, 4× naik) → ketik query "catatan 19" huruf demi huruf → scroll 1500 px lalu hapus catatan → buka detail dan kembali 5× → streaming asisten (60 potongan, AI palsu) |
| Metrik | `watchPerformance` (frame build/raster per skenario), timeline dengan `debugProfileBuildsEnabled` (jumlah build per widget), `ProcessInfo.currentRss` (memori proses), stopwatch |
| Pengulangan | **3 run**, dilaporkan median. Angka tiap run ada di tabel. |

Kenapa bukan hanya DevTools? DevTools dipakai untuk melihat flame chart (screenshot di `../screenshots/`). Tetapi angka *before/after* harus berasal dari skenario yang **identik dan bisa diulang**. Merekam manual sambil mengetuk layar tidak memenuhi syarat itu.

## Baseline (median 3 run)

Angka tiap run ada di [`evidence/profile-summary.md`](evidence/profile-summary.md), dan JSON mentahnya di [`evidence/before-*.json`](evidence/).

| Metrik | Nilai | Per run |
| --- | ---: | --- |
| Start → daftar tampil | 108 ms | 234, 108, 72 |
| Tab Bacaan memuat data saat start (tab belum dibuka) | **1×** | 1, 1, 1 |
| Ambil 2000 catatan dari SQLite (repository) | 21,7 ms | 74, 21,7, 21,7 |
| `openNotesDb()` per panggilan | 0,007 ms | 0,024, 0,004, 0,007 |
| Scroll: frame build rata-rata / p90 | 2,33 / 4,36 ms | |
| Scroll: frame build > 16 ms | 0 dari 1115 | 1, 0, 0 |
| Scroll: frame raster rata-rata | 5,66 ms | 5,66, 5,63, 8,68 |
| Scroll: frame raster > 16 ms | 92 dari 1115 | 83, 92, 214 |
| Cari: frame build terburuk | 15,8 ms | 14,7, 29,8, 15,8 |
| Hapus: sampai daftar diperbarui | 88 ms | 117, 88, 78 |
| Hapus: posisi scroll sebelum → sesudah | **1480 → 0 px** | sama di 3 run |
| Hapus: daftar diganti spinner | **ya** | 3/3 |
| Exception tidak tertangkap | **`Bad state: Using "ref" when a widget is about to or has been unmounted`** | 2, 1, 2 |
| Detail ×5: frame build > 16 ms | 0 | 0, 0, 0 |
| RSS awal → setelah scroll → setelah detail ×5 | 159 → 194 → 193 MB | |

Jumlah build widget dari timeline (median):

| Skenario | Widget | Build |
| --- | --- | ---: |
| Streaming asisten (60 potongan) | `AssistantPage` | **30** |
| | `_MessageList` | **30** |
| | `_Composer` | **30** |
| | `ChatBubble` | **60** (2 gelembung × 30 frame) |
| Hapus catatan | `NoteTile` | 9 |
| | `_NotesBody` | 2 |
| Cari (10 huruf + kosongkan) | `NoteTile` | 83 |
| | `_NotesBody` / `_NotesList` | 10 / 10 |

## Temuan

### Masalah yang terbukti (dioptimasi)

| # | Masalah | Bukti | Penyebab di kode |
| --- | --- | --- | --- |
| **T1** | **Hapus catatan membuang seluruh daftar**: spinner muncul, posisi scroll kembali ke atas, dan crash async | Scroll 1480 → 0 px di 3/3 run; spinner 3/3; exception `ref` unmounted di 3/3 run | `NotesNotifier.refresh()` memasang `AsyncLoading()` → `_NotesBody` mengganti `ListView` dengan spinner → `_NotesList` di-unmount → `onDelete` memanggil `ref.invalidate(notesSyncProvider)` lewat `ref` yang sudah mati. Akibatnya chip "N dirty" **tidak diperbarui** setelah hapus. |
| **T2** | **Rebuild berlebih saat streaming asisten** | 60 potongan → `AssistantPage`, `_MessageList`, `_Composer` masing-masing 30 build; gelembung pengguna ikut di-rebuild | `AssistantPage` me-`watch(chatProvider)` utuh; setiap potongan teks membuat `ChatState` baru, jadi Scaffold, AppBar, daftar, dan composer ikut di-rebuild |
| **T3** | **Request jaringan dan baca DB untuk tab yang belum dibuka** | `loadCacheFirst` tab Bacaan terpanggil 1× saat start di 3/3 run | `IndexedStack(children: _pages)` membangun keempat halaman sekaligus. `CachedPostsPage` me-watch `cachedPostsProvider`, yang membaca SQLite dan memanggil `jsonplaceholder` di latar belakang. |
| **T4** | **Data detail catatan tertahan di memori setelah halaman ditutup** | Diff heap snapshot DevTools (buka-tutup detail 5×, GC sebelum tiap snapshot): `ProviderDirectory`, `FutureProviderElement` **+1 persisted**. Test `container.exists(noteDetailProvider(id))` masih `true` setelah halaman ditutup ([`red-autodispose.txt`](evidence/red-autodispose.txt)). Screenshot: [`devtools-memory-diff-detail-x5-before-fix.jpg`](../screenshots/devtools-memory-diff-detail-x5-before-fix.jpg) | `noteDetailProvider` adalah `FutureProvider.family` **tanpa** `autoDispose`, jadi setiap id catatan yang pernah dibuka menyimpan satu elemen + `Note` sampai aplikasi ditutup |
| T5 | `NotesPage` (Scaffold + AppBar) ikut rebuild setiap jumlah dirty berubah | `NotesPage` me-`watch(notesSyncProvider)` dan `forceOfflineProvider` di `build` | Hanya chip yang butuh angka itu; `forceOffline` hanya dipakai saat tombol sinkron ditekan |

### Hipotesis yang ditolak (tidak dioptimasi)

Sebelum mengukur, saya menduga beberapa hal dari membaca kode. Data menolaknya:

| Dugaan awal | Data | Keputusan |
| --- | --- | --- |
| `openNotesDb()` dipanggil di setiap operasi DB, jadi DB dibuka berulang | 0,007 ms per panggilan. `sqflite` memakai *single instance* untuk path yang sama. | **Tidak diubah.** Memoize sendiri hanya menambah kode tanpa manfaat. |
| Memuat 2000 catatan sekaligus terlalu berat → perlu pagination SQL | 21,7 ms dari SQLite; start → daftar tampil 108 ms; `ListView.builder` sudah hanya membangun item yang terlihat | **Tidak diubah** (lihat refleksi tentang *premature optimization*). Pagination SQL juga memaksa pencarian pindah ke `LIKE` di SQL. Akan relevan bila data mencapai puluhan ribu. |
| Navigasi detail ×5 membocorkan *controller* (lupa `dispose()`) | Tidak ada frame build > 16 ms; RSS 194 → 193 MB; leak test (`leak_tracker`) **0 objek** tidak di-dispose | Bagian *dispose* bersih; leak test dipasang sebagai penjaga. Tetapi diff heap menemukan masalah lain, yaitu provider yang tertahan (T4). |
| Gambar besar | Aplikasi tidak menampilkan gambar jaringan sama sekali | Optimasi gambar (`cached_network_image`) **tidak relevan** |

### Catatan pengukuran (kesalahan alat ukur yang ditemukan)

Tiga kali angka awal ternyata salah karena **alat ukurnya**, bukan aplikasinya. Semuanya diperbaiki sebelum baseline final:

1. **"Hapus butuh 2,3 detik."** Stopwatch dimulai sebelum `watchPerformance`, yang lebih dulu membuka koneksi VM service dan menyalakan timeline. Setelah stopwatch dipindah ke dalam skenario, waktunya 88 ms.
2. **"Pencarian ringan, build 0,6 ms."** `tester.enterText` tidak sampai ke `TextField` di binding integration *live*: judul pertama tetap "Catatan 0000". Jadi tidak ada yang tersaring. Harness kini mengubah `notesQueryProvider`, jalur yang sama dengan `onChanged`. Hasilnya "Catatan 1900 …" sebagai bukti filter bekerja.
3. **Run yang terhenti diam-diam.** Satu run *after* versi awal mengetuk tile di luar layar (masih di *cache extent*), lalu error-nya tertelan, sehingga angka detail dan asisten kosong tetapi run tampak sukses. Harness kini memakai `hitTestable()` dan menandai `completed`, dan `summarize.py` menolak run yang tidak `completed`. Before dan after diulang 3× dengan harness final yang identik.
4. **Leak test yang *placebo*.** `experimentalLeakTesting` diam-diam tidak aktif tanpa `LeakTesting.enable()`. Ini ketahuan karena kontrol negatif (sengaja menghapus `dispose()`) tetap lulus.

### Batasan

- BlueStacks memakai GPU emulasi. Build UI rata-rata hanya 2,3 ms, sedangkan 92 frame raster > 16 ms ada di sisi GPU emulator. Tanpa perangkat fisik, raster tidak saya optimasi secara buta; angka ini hanya dipantau supaya tidak memburuk.
- Ada outlier antar-run (misalnya raster > 16 ms 83 vs 214, start 234 vs 72 ms), kemungkinan GC atau emulator. Karena itu dipakai median dari 3 run.
