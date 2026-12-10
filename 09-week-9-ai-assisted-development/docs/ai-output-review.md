# Review: fitur cari judul catatan

Tidak ada blocker. Logika filter benar, arah dependensi sudah sesuai (`presentation -> domain`, fungsi filter murni di domain), dan pemisahan `total` dari hasil filter menyelesaikan masalah "belum ada catatan" lawan "tidak ada hasil". Ketiga temuan di bawah semuanya saran.

## 1. Sinkronisasi kolom cari hanya satu arah, dan query tidak pernah direset (Saran, arsitektur/kebenaran)

- `_controller` hanya membaca `notesQueryProvider` sekali, saat pembuatan. Perubahan query dari luar widget tidak akan sampai ke kolom. Contohnya tombol "hapus pencarian", reset setelah sinkronisasi, atau deep link. Hasilnya daftar bisa kosong atau tersaring sementara kolom tampak kosong.
- `notesQueryProvider` bukan `autoDispose`, jadi query bertahan selama `ProviderScope` hidup. Setelah pengguna keluar dari halaman dan kembali, daftar masih tersaring. Tes keempat menjadikan perilaku ini sebagai kontrak, tetapi belum ada keputusan eksplisit bahwa memang itu yang diinginkan.
- `onChanged: ref.read(...notifier).set` menangkap tear-off saat `build`. Ini aman selama provider tidak `autoDispose`. Kalau nanti diubah ke `autoDispose`, notifier lama bisa tertinggal dan tear-off ini menjadi bug.
- Perbaikan yang disarankan:
  - Tambahkan `ref.listen(notesQueryProvider, ...)` yang menyamakan `_controller.text` saat nilainya berbeda.
  - Tambahkan tombol clear pada kolom.
  - Putuskan dan dokumentasikan apakah query harus bertahan atau direset saat halaman ditutup.

## 2. Aksi daftar saat difilter: empty state tanpa pull-to-refresh, dan `ref` dipakai setelah `await` (Saran, kebenaran)

- Cabang `view.total == 0` dan `view.notes.isEmpty` mengembalikan `Center(Text)` biasa, tanpa `RefreshIndicator`. Pengguna yang terjebak di "Tidak ada hasil" atau "Belum ada catatan" tidak bisa tarik-untuk-muat-ulang. Pencarian membuat kondisi ini lebih sering muncul. Bungkus empty state dengan `ListView` yang bisa di-scroll di dalam `RefreshIndicator`.
- Pada `_NotesList`, `onDelete` memanggil `ref.invalidate(notesSyncProvider)` setelah `await delete(...)`. Jika yang dihapus adalah hasil filter terakhir, `_NotesList` diganti empty state dan elemennya bisa sudah di-dispose. Memakai `ref` pada widget yang sudah di-dispose melempar error di Riverpod.
  - Saya tidak melihat isi `delete()`, jadi risikonya bergantung pada kapan `state` diperbarui. Pastikan dengan tes.
  - Cara yang lebih aman adalah memindahkan `invalidate(notesSyncProvider)` ke dalam `NotesNotifier.delete`, atau memakai `ref` dari widget induk yang tetap hidup.
- `onDelete: () {}` untuk `id == null` mengabaikan aksi tanpa umpan balik. Ini bukan bagian dari fitur cari, tetapi ikut terlihat di sini.

## 3. Tes belum mencakup interaksi yang paling berisiko (Saran, test)

Tes yang ada bersih dan fokus, tetapi celahnya ada di tempat yang berisiko:

- **Provider:** `visibleNotesProvider` hanya diuji pada jalur `AsyncData`. Belum ada tes bahwa `loading` dan `error` diteruskan oleh `whenData`. Tidak ada juga tes bahwa `query` di record sudah di-`trim` (hanya tercakup lewat teks widget), atau bahwa query tetap berlaku setelah `refresh()`.
- **Interaksi filter dan aksi:** tidak ada tes hapus catatan saat daftar tersaring, termasuk menghapus hasil terakhir (lihat temuan 2). Tidak ada juga tes refresh yang mempertahankan query.
- **Sinkronisasi kolom:** tes keempat bernama "tetap sinkron", tetapi hanya memeriksa teks awal setelah rebuild. Perubahan query dari luar belum diuji. Tambahkan tes `container.read(notesQueryProvider.notifier).set('x')` lalu cek `TextField`, yang akan gagal sampai temuan 1 diperbaiki.
- **Unit `filterNotesByTitle`:** tambahkan kasus daftar kosong dan judul dengan karakter non-ASCII (misalnya "É"). Pastikan juga urutan asli dipertahankan dan list input tidak dimutasi.
- **Asersi lemah:** `expect(find.text('Rapat Tim'), findsOneWidget)` bisa lolos walau kolom cari ikut memuat teks yang sama. Lebih tegas dengan `find.descendant(of: find.byType(ListView), ...)` atau `find.byType(NoteTile)` dengan jumlah tertentu.
