import 'dart:io';

/// The text of a Dart library: its main file plus every `part` file beside it.
///
/// A large file is split into parts under a directory named like the file
/// (`widgets/deen/deen_widgets.dart` and `widgets/deen/deen_widgets/*.dart`). A test that
/// asserts on source text reads the whole library through this, so a split does not break it.
String readLibrarySource(String path) {
  final main = File(path);
  final buffer = StringBuffer(main.readAsStringSync());
  final partsDir = Directory(path.replaceFirst(RegExp(r'\.dart$'), ''));
  if (partsDir.existsSync()) {
    final parts = partsDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final part in parts) {
      buffer
        ..writeln()
        ..write(part.readAsStringSync());
    }
  }
  return buffer.toString();
}
