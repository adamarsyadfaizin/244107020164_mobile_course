import 'package:flutter/material.dart';

import '../features/assistant/presentation/pages/assistant_page.dart';
import '../features/notes/presentation/pages/notes_page.dart';
import '../features/posts/presentation/pages/cached_posts_page.dart';
import '../features/settings/presentation/pages/settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  var _index = 0;

  /// Tab yang pernah dibuka. Tab lain belum dibangun, sehingga Bacaan tidak
  /// membaca DB dan memanggil API saat start. Setelah dibuka, IndexedStack
  /// tetap menyimpan state-nya (posisi scroll, percakapan).
  final _visited = <int>{0};

  static const _pages = [
    NotesPage(),
    AssistantPage(),
    CachedPostsPage(),
    SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _index,
      children: [
        for (var i = 0; i < _pages.length; i++)
          _visited.contains(i) ? _pages[i] : const SizedBox.shrink(),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _index,
      onDestinationSelected: (value) => setState(() {
        _index = value;
        _visited.add(value);
      }),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.note_alt_outlined),
          selectedIcon: Icon(Icons.note_alt),
          label: 'Catatan',
        ),
        NavigationDestination(
          icon: Icon(Icons.auto_awesome_outlined),
          selectedIcon: Icon(Icons.auto_awesome),
          label: 'Asisten',
        ),
        NavigationDestination(
          icon: Icon(Icons.article_outlined),
          selectedIcon: Icon(Icons.article),
          label: 'Bacaan',
        ),
        NavigationDestination(
          icon: Icon(Icons.settings_outlined),
          selectedIcon: Icon(Icons.settings),
          label: 'Pengaturan',
        ),
      ],
    ),
  );
}
