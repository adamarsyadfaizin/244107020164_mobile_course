// Driver untuk menjalankan integration_test/app_test.dart lewat flutter drive
// agar screenshot dari binding.takeScreenshot tersimpan di build/screenshots.
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() => integrationDriver(
  onScreenshot: (name, bytes, [args]) async {
    final file = File('build/screenshots/$name.png');
    await file.create(recursive: true);
    await file.writeAsBytes(bytes);
    return true;
  },
);
