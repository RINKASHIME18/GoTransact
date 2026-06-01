import 'dart:io';

void main() {
  final dir = Directory('lib');
  final files = dir.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
  for (var file in files) {
    try {
      var content = file.readAsStringSync();
      if (content.contains('Future.microtask(() {')) {
        content = content.replaceAll(
          'Future.microtask(() {', 
          'Future.delayed(const Duration(milliseconds: 50), () {'
        );
        file.writeAsStringSync(content);
        print('Updated \${file.path}');
      }
    } catch(e) {}
  }
}
