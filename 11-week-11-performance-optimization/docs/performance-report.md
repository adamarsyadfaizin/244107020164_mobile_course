# Laporan Optimasi Performa: Offline Notes

Ringkasan langkah 2–6 jobsheet. Temuan lengkap dan cara mengukur ada di [`performance-findings.md`](performance-findings.md).

| | |
| --- | --- |
| Aplikasi | Offline Notes (Week 7–10), [`07-week-7-clean-architecture/`](../../07-week-7-clean-architecture/) |
| Baseline | commit `58263bb` (harness saja, `lib/` belum diubah) |
| After | commit `861103b` (3 optimasi + perbaikan bug) dan `8e7a8ca` (`autoDispose`) |
| Perangkat | BlueStacks 5, Android 9 x86_64, 1600×900, vsync ~30 Hz |
| Mode | `flutter drive --profile --no-dds` dengan 2000 catatan di `perf_notes.db` terpisah |
| Pengulangan | 3 run per versi, dilaporkan **median**. Harness yang dipakai identik untuk before dan after. |
| Data mentah | [`evidence/before-*.json`](evidence/), [`evidence/after-*.json`](evidence/), [`evidence/profile-summary.md`](evidence/profile-summary.md) |

## 1. Baseline

| Metrik | Baseline |
| --- | ---: |
| Start → daftar tampil | 108 ms |
| Tab Bacaan memuat data saat start (tab belum dibuka) | 1× |
| Scroll 2000 catatan: frame build rata-rata / p90 | 2,33 / 4,36 ms |
| Scroll: frame raster > 16 ms | 92 dari 1115 |
| Hapus catatan: posisi scroll sebelum → sesudah | 1480 → **0 px** |
| Hapus catatan: daftar diganti spinner | **ya** |
| Exception tidak tertangkap per run | **1–2** (`Using "ref" ... unmounted`) |
| Streaming asisten (60 potongan): build `AssistantPage` / `_MessageList` / `_Composer` | **30 / 30 / 30** |
| Streaming: total widget dibangun / per frame BUILD | **11.292 / 152,6** |
| `noteDetailProvider` setelah halaman detail ditutup | **tetap tersimpan** |
| RSS awal → setelah scroll → setelah detail ×5 | 159 → 194 → 193 MB |

## 2. Flame chart before / after

Kedua gambar digambar dari trace timeline mode profile (`traceAction` + `debugProfileBuildsEnabled`), yaitu event yang sama dengan yang ditampilkan DevTools di tab *Timeline Events*. Skenarionya streaming asisten, run ke-2 dari masing-masing versi. Frame yang ditampilkan adalah frame dengan durasi BUILD median, dan skala sumbu X sama (0–4 ms) supaya lebar batang bisa dibandingkan langsung. Script: [`tools/flame.py`](tools/flame.py).

**Sebelum:** setiap potongan teks membangun ulang `AssistantPage` → Scaffold → daftar **dan** composer (`TextField`, tombol). Satu frame membangun 358 widget dalam 2,15 ms.

![before](../screenshots/before-profile.png)

**Sesudah:** hanya `_MessageItem` → `ChatBubble` yang sedang diisi yang dibangun ulang. Satu frame membangun 50 widget dalam 0,64 ms.

![after](../screenshots/after-profile.png)

Bukti dari DevTools langsung (kode *after*, mode profile, 2000 catatan): frame chart selama streaming dan analisis satu frame (Build 4,7 ms, Raster 2,4 ms, "no jank detected").

![DevTools frames](../screenshots/devtools-after-streaming-frames.jpg)

## 3. Optimasi yang diterapkan

Setiap perubahan diawali test yang **merah** pada kode lama ([`evidence/red-perf.txt`](evidence/red-perf.txt), [`evidence/red-autodispose.txt`](evidence/red-autodispose.txt)) lalu **hijau** setelah perbaikan ([`evidence/green-perf.txt`](evidence/green-perf.txt), [`evidence/green-autodispose.txt`](evidence/green-autodispose.txt)). Test ada di [`test/performance_widget_test.dart`](../../07-week-7-clean-architecture/test/performance_widget_test.dart) dan [`test/memory_leak_test.dart`](../../07-week-7-clean-architecture/test/memory_leak_test.dart).

### O1. Rebuild selektif saat streaming asisten (`select` + widget per pesan)

- **Masalah (T2):** `AssistantPage` me-`watch(chatProvider)` utuh. Setiap potongan teks membuat `ChatState` baru, sehingga seluruh halaman dibangun ulang 30×.
- **Perubahan** ([`assistant_page.dart`](../lib/features/assistant/presentation/pages/assistant_page.dart)):
  - `AssistantPage` hanya `select` `messages.isEmpty` dan `failure`.
  - `_MessageList` hanya `select` `messages.length`.
  - `_MessageItem(index)` hanya `select` `(message, typing)` miliknya sendiri.
  - `_Composer` hanya `select` `streaming`.
- **Alasan:** Riverpod membandingkan hasil `select` dengan `==`. Widget yang nilainya tidak berubah tidak dibangun ulang.
- **Test:** `ChatBubble` harus 15–22 build (kode lama: **36**, test berhenti di sini), `AssistantPage` ≤ 1, dan `_Composer` ≤ 1. Di timeline mode profile, `AssistantPage` turun dari 30 ke 1 build.

### O2. Hapus catatan tanpa spinner, dan perbaikan crash `ref` unmounted

- **Masalah (T1):** `refresh()` memasang `AsyncLoading()`, sehingga `ListView` diganti spinner. Akibatnya posisi scroll hilang, dan `_NotesList` di-unmount saat callback `onDelete` masih berjalan. Ini memicu `Bad state: Using "ref" ... unmounted`, dan chip "N dirty" tidak diperbarui.
- **Perubahan** ([`notes_providers.dart`](../lib/features/notes/presentation/providers/notes_providers.dart), [`notes_page.dart`](../lib/features/notes/presentation/pages/notes_page.dart)):
  - `refresh()` tidak lagi memasang `AsyncLoading`, jadi data lama tetap tampil sampai data baru tiba (*stale-while-revalidate*).
  - Invalidasi `notesSyncProvider` dipindah ke `NotesNotifier.delete()`, sehingga tidak ada `ref` widget yang dipakai setelah `await`.
  - `NotesPage` tidak lagi me-`watch` apa pun. Chip dirty dipisah ke `_DirtyChip`, dan `forceOffline` dibaca saat tombol ditekan (T5).
- **Alasan:** pengguna yang menghapus catatan ke-50 tidak boleh dilempar ke atas daftar. Crash async adalah bug nyata yang hanya terlihat saat profiling.

### O3. Tab dibangun saat pertama dibuka (*lazy* `IndexedStack`)

- **Masalah (T3):** `IndexedStack(children: _pages)` membangun keempat tab saat start. Tab Bacaan langsung membaca SQLite dan memanggil `jsonplaceholder` walaupun belum pernah dibuka.
- **Perubahan** ([`home_page.dart`](../lib/pages/home_page.dart)): tab yang belum dikunjungi diisi `SizedBox.shrink()`, dan `_visited` mencatat tab yang sudah dibuka.
- **Alasan:** request jaringan dan baca DB yang tidak diminta pengguna itu membuang kuota data dan baterai. `IndexedStack` tetap dipakai supaya state tab yang sudah dibuka (posisi scroll, input) bertahan.
- **Test:** Bacaan memuat 0× saat start, 1× setelah dibuka, dan tetap 1× setelah berpindah tab lalu kembali.

### O4. Lepas data detail catatan saat halaman ditutup (`autoDispose`), dari memory profiling

- **Masalah (T4):** diff heap snapshot di DevTools (GC → snapshot → buka-tutup detail 5× → GC → snapshot) menunjukkan `ProviderDirectory` dan `FutureProviderElement` **+1 persisted**.

  ![heap diff](../screenshots/devtools-memory-diff-detail-x5-before-fix.jpg)

  `noteDetailProvider` adalah `FutureProvider.family` tanpa `autoDispose`, jadi setiap id yang pernah dibuka tersimpan sampai aplikasi ditutup.
- **Perubahan:** `FutureProvider.autoDispose.family`.
- **Test:** setelah 3 catatan dibuka lalu ditutup, `container.exists(noteDetailProvider(id))` bernilai `false`. Pada kode lama nilainya `true` untuk id 1.
- **Catatan jujur:** ukurannya kecil (satu `Note` + elemen per catatan yang dibuka). Ini lebih tentang pertumbuhan tanpa batas pada sesi panjang daripada angka MB hari ini.

## 4. Hasil after (median 3 run)

| Metrik | Before | After | Arti |
| --- | ---: | ---: | --- |
| Streaming: build `AssistantPage` / `_MessageList` / `_Composer` | 30 / 30 / 30 | **1 / 1 / 2** | O1 bekerja |
| Streaming: total widget dibangun | 11.292 | **5.079 (−55 %)** | |
| Streaming: widget per frame BUILD | 152,6 | **28,7 (−81 %)** | |
| Hapus: posisi scroll sesudah | 0 px | **1480 px** (tetap) | O2 bekerja |
| Hapus: spinner muncul | ya | **tidak** | |
| Hapus: sampai daftar diperbarui | 88 ms | 79 ms | dalam rentang noise (78–117 vs 79–115) |
| Exception tidak tertangkap per run | 1–2 | **0** | bug diperbaiki |
| Tab Bacaan memuat saat start | 1× | **0×** | O3 bekerja |
| `noteDetailProvider` setelah detail ditutup | tersimpan | **dilepas** | O4 (test) |
| Start → daftar tampil | 108 ms | 111 ms | tidak berubah |
| Scroll: frame build rata-rata / p90 | 2,33 / 4,36 ms | 2,64 / 5,09 ms | noise, lihat bawah |
| Scroll: frame raster > 16 ms | 92 | 68 | noise GPU emulator |
| Hapus: frame build terburuk | 7,5 ms | 7,6 ms | tidak berubah |
| RSS setelah scroll / setelah detail ×5 | 194 / 193 MB | 188 / 189 MB | |
| RSS akhir | 282 MB | 283 MB | tidak berubah |

Run *after* di tabel ini diukur pada `861103b`. Perubahan O4 (`8e7a8ca`) hanya menyentuh provider detail dan diverifikasi lewat test dan diff heap, bukan lewat ulang run ini.

### Yang **tidak** membaik, dan kenapa ditulis apa adanya

- **Scroll** sedikit lebih buruk di angka (2,33 → 2,64 ms), padahal kode scroll tidak diubah sama sekali. Pada set pengukuran pertama (sebelum harness diperbaiki) arahnya justru terbalik (2,80 → 2,41 ms). Kesimpulannya, selisih ±0,3 ms adalah noise emulator, bukan efek optimasi.
- **Total build saat hapus naik** (924 → 1.333). Ini konsekuensi O2: sebelumnya daftar dilempar ke offset 0 dan hanya 9 tile terlihat yang dibangun. Sekarang daftar tetap di offset 1480 dan membangun 13 tile (viewport + *cache extent*) dalam 1 frame. Frame terburuknya sama (7,5 vs 7,6 ms). Ini trade-off yang disengaja demi UX.
- **Pencarian:** tidak dioptimasi dan memang tidak berubah (8.561 vs 8.800 build total, frame terburuk 15,8 vs 15,6 ms).

## 5. Memory profiling

| Cara | Hasil |
| --- | --- |
| DevTools *Profile Memory* (2000 catatan) | Heap Dart ~19 MB. `Note` 2000 instance = 62,5 KB, jadi data catatan bukan beban memori. ![](../screenshots/devtools-memory-profile-2000-notes.jpg) |
| DevTools *Diff Snapshots* (detail ×5) | Menemukan T4 (provider detail tertahan), diperbaiki di O4 |
| `leak_tracker` (`LeakTesting.enable()`, lacak semua kelas) | **0** objek lupa di-dispose setelah buka-tutup detail 5× ([`leak-green.txt`](evidence/leak-green.txt)) |
| Kontrol negatif leak test | `dispose()` sengaja dihapus → **10 `TextEditingController` terdeteksi** ([`leak-negative-control.txt`](evidence/leak-negative-control.txt)). Ini membuktikan leak test-nya benar-benar mendeteksi, bukan placebo. |
| RSS proses selama skenario | Stabil 188–194 MB setelah scroll/navigasi. Kenaikan ke ~283 MB di akhir terjadi pada before **dan** after (skenario asisten + timeline), jadi bukan regresi. |

`GoRouterDelegate` dan `GoRouteInformationProvider` dikecualikan dari leak test karena `router` global memang hidup sepanjang aplikasi (singleton), bukan kebocoran per navigasi.

## 6. Hipotesis yang ditolak

| Dugaan | Data | Keputusan |
| --- | --- | --- |
| DB dibuka ulang di setiap operasi | `openNotesDb()` 0,007 ms/panggilan (sqflite *single instance*) | tidak diubah |
| Perlu pagination SQL untuk 2000 catatan | ambil 2000 catatan 21,7 ms; `ListView.builder` sudah *lazy* | tidak diubah |
| Optimasi gambar | aplikasi tidak memuat gambar jaringan | tidak relevan |

## 7. Alat ukur yang sempat salah

Empat kali angka awal salah karena **harness**, bukan aplikasi: stopwatch di luar `watchPerformance` ("hapus 2,3 detik"), `enterText` yang tidak sampai ke `TextField` (pencarian tidak pernah menyaring), run yang terhenti diam-diam karena tile di luar layar, dan leak test yang tidak aktif. Detailnya ada di [`performance-findings.md`](performance-findings.md#catatan-pengukuran-kesalahan-alat-ukur-yang-ditemukan). Semua angka di laporan ini berasal dari harness yang sudah diperbaiki, dan run yang tidak `completed` ditolak otomatis oleh [`tools/summarize.py`](tools/summarize.py).
