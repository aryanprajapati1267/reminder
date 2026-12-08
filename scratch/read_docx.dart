import 'dart:io';
import 'dart:convert';
import 'package:archive/archive.dart';

void main() {
  final bytes = File('Flutter_Lib_Folder_Code_Explanation.docx').readAsBytesSync();
  final archive = ZipDecoder().decodeBytes(bytes);
  for (final file in archive) {
    if (file.name == 'word/document.xml') {
      final xml = utf8.decode(file.content as List<int>);
      final text = xml.replaceAll(RegExp(r'<[^>]+>'), ' ');
      File('scratch/docx_extracted.txt').writeAsStringSync(text);
      print('Extracted length: ${text.length}');
      print('First 1000 chars:');
      print(text.substring(0, text.length > 1000 ? 1000 : text.length));
      break;
    }
  }
}
