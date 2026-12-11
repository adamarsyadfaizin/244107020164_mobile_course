| Metrik | before (median 3 run) | after (median 3 run) |
| --- | ---: | ---: |
| Waktu start → daftar tampil (ms) | **108** (234, 108, 72) | **111** (160, 91, 111) |
| Load data Bacaan saat start (tab belum dibuka) | **1** (1, 1, 1) | **0** (0, 0, 0) |
| Ambil 2000 catatan dari SQLite (ms) | **21.6667** (74, 21.6667, 21.6667) | **23** (77, 21.3333, 23) |
| Buka DB per panggilan (ms) | **0.0069** (0.0237, 0.0041, 0.0069) | **0.0076** (0.0076, 0.005, 0.0104) |
| Scroll: frame build rata-rata (ms) | **2.334** (2.334, 2.387, 2.298) | **2.64** (2.64, 2.417, 2.728) |
| Scroll: frame build p90 (ms) | **4.36** (4.191, 4.655, 4.36) | **5.092** (5.092, 4.389, 5.33) |
| Scroll: frame build terburuk (ms) | **12.054** (17.986, 10.845, 12.054) | **20.747** (36.268, 20.747, 18.127) |
| Scroll: frame build > 16 ms (jank UI) | **0** (1, 0, 0) | **2** (3, 1, 2) |
| Scroll: raster rata-rata (ms) | **5.656** (5.656, 5.625, 8.677) | **5.5** (5.135, 6.974, 5.5) |
| Scroll: frame raster > 16 ms | **92** (83, 92, 214) | **68** (61, 143, 68) |
| Scroll: jumlah frame | **1115** (1115, 1111, 1116) | **1114** (1113, 1114, 1117) |
| Search: frame build rata-rata (ms) | **1.307** (1.307, 1.457, 1.228) | **1.255** (1.168, 1.255, 1.459) |
| Search: frame build terburuk (ms) | **15.847** (14.748, 29.773, 15.847) | **15.599** (10.993, 15.599, 24.513) |
| Search: frame build > 16 ms | **0** (0, 1, 0) | **0** (0, 0, 1) |
| Hapus: sampai daftar diperbarui (ms) | **88** (117, 88, 78) | **79** (79, 79, 115) |
| Hapus: posisi scroll sebelum (px) | **1480** (1480, 1480, 1480) | **1480** (1480, 1480, 1480) |
| Hapus: posisi scroll sesudah (px) | **0** (0, 0, 0) | **1480** (1480, 1480, 1480) |
| Hapus: spinner muncul (1 = ya) | **1** (1, 1, 1) | **0** (0, 0, 0) |
| Hapus: frame build terburuk (ms) | **7.523** (7.523, 7.422, 8.491) | **7.635** (8.362, 5.78, 7.635) |
| Detail ×5: frame build terburuk (ms) | **7.273** (6.242, 7.982, 7.273) | **8.122** (6.021, 10.585, 8.122) |
| Detail ×5: frame build > 16 ms | **0** (0, 0, 0) | **0** (0, 0, 0) |
| RSS awal (MB) | **159** (159, 159, 159) | **159** (159, 159, 160) |
| RSS setelah scroll (MB) | **194** (196, 193, 194) | **188** (189, 186, 188) |
| RSS setelah detail ×5 (MB) | **193** (194, 191, 193) | **189** (190, 186, 189) |
| RSS akhir (MB) | **282** (282, 286, 279) | **283** (283, 282, 288) |

Build widget (timeline, mode profile), median:

timeline_search_builds:
| Widget | before | after |
| --- | ---: | ---: |
| `NoteTile` | 83 | 102 |
| `_NotesBody` | 10 | 7 |
| `_NotesList` | 10 | 7 |

timeline_delete_builds:
| Widget | before | after |
| --- | ---: | ---: |
| `NoteTile` | 9 | 13 |
| `NotesPage` | 0 | 0 |
| `_NotesBody` | 2 | 1 |
| `_NotesList` | 1 | 1 |

timeline_assistant_builds:
| Widget | before | after |
| --- | ---: | ---: |
| `AssistantPage` | 30 | 1 |
| `ChatBubble` | 60 | 62 |
| `_Composer` | 30 | 2 |
| `_MessageList` | 30 | 1 |

before-1 search: tiles=5 first="Catatan 1900 resep masakan" errors=['Bad state: Using "ref" when a widget is about to or has been unmounted is unsafe.', 'Bad state: Using "ref" when a widget is about to or has been unmounted is unsafe.']
before-2 search: tiles=5 first="Catatan 1900 resep masakan" errors=['Bad state: Using "ref" when a widget is about to or has been unmounted is unsafe.']
before-3 search: tiles=5 first="Catatan 1900 resep masakan" errors=['Bad state: Using "ref" when a widget is about to or has been unmounted is unsafe.', 'Bad state: Using "ref" when a widget is about to or has been unmounted is unsafe.']
after-1 search: tiles=5 first="Catatan 1900 resep masakan" errors=[]
after-2 search: tiles=5 first="Catatan 1900 resep masakan" errors=[]
after-3 search: tiles=5 first="Catatan 1900 resep masakan" errors=[]

Total build widget (semua widget di dalam fase BUILD), median:
| Skenario | before: frame BUILD / widget / per frame | after: frame BUILD / widget / per frame |
| --- | ---: | ---: |
| search | 34 / **8561** / 251.8 (8561, 8561, 8561) | 20 / **8800** / 440.0 (8800, 8800, 8800) |
| delete | 11 / **924** / 84.0 (924, 1265, 920) | 4 / **1333** / 333.2 (1333, 1288, 1333) |
| assistant | 74 / **11292** / 152.6 (11292, 11292, 11264) | 177 / **5079** / 28.7 (5047, 5107, 5079) |
