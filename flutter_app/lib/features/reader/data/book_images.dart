import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show compute;

import '../../library/models/library_models.dart';

class BookImage {
  const BookImage(this.bytes, this.caption, this.chapterIndex);
  final Uint8List bytes;
  final String caption;
  final int chapterIndex;
}

final _imageName = RegExp(r'\.(jpe?g|png|gif|webp|bmp)$', caseSensitive: false);
final _imageRef = RegExp(
  r'''<(?:img|image)\b[^>]*?\b(?:src|xlink:href|href)\s*=\s*["']([^"']+)["']''',
  caseSensitive: false,
);

/// Ảnh bìa và toàn bộ ảnh minh họa trong tệp EPUB gốc của sách.
/// Việc giải nén và quét nặng chạy ở luồng nền nên không làm đứng màn hình.
Future<List<BookImage>> loadBookImages(
  LibraryBook book,
  List<LibraryChapterContent> chapters,
) async {
  String titleAt(int i) {
    if (chapters.isEmpty) return book.title;
    final list = chapters as Object;
    return list is ChapterTitles
        ? (list as ChapterTitles).titleAt(i)
        : chapters[i].title;
  }

  final raw = await compute(_scanBookImages, <String, Object?>{
    'cover': book.coverPath,
    'source': book.sourceFilePath,
    'last': chapters.isEmpty ? 0 : chapters.length - 1,
  });
  return [
    for (final r in raw)
      BookImage(r[0] as Uint8List, titleAt(r[1] as int), r[1] as int),
  ];
}

/// Chạy ở luồng nền: trả về [byte ảnh, số chương] cho từng ảnh.
Future<List<List<Object>>> _scanBookImages(Map<String, Object?> args) async {
  final out = <List<Object>>[];
  final cover = args['cover'] as String?;
  if (cover != null && await File(cover).exists()) {
    out.add([await File(cover).readAsBytes(), 0]);
  }

  final source = args['source'] as String?;
  if (source == null ||
      !source.toLowerCase().endsWith('.epub') ||
      !await File(source).exists()) {
    return out;
  }
  try {
    final archive = ZipDecoder().decodeBytes(await File(source).readAsBytes());
    final files = {
      for (final f in archive)
        if (f.isFile) f.name: f,
    };
    final pages = files.keys
        .where((n) => RegExp(r'\.(x?html?)$', caseSensitive: false).hasMatch(n))
        .toList()
      ..sort();
    final used = <String>{};
    final last = args['last'] as int;
    void add(String name, int chapter) {
      final file = files[name];
      if (file == null || !used.add(name)) return;
      out.add([Uint8List.fromList(file.content as List<int>), chapter]);
    }

    var index = 0;
    for (final page in pages) {
      final html =
          utf8.decode(files[page]!.content as List<int>, allowMalformed: true);
      final chapter = index.clamp(0, last);
      for (final m in _imageRef.allMatches(html)) {
        try {
          final path = Uri.parse('/$page').resolve(m.group(1)!).path;
          add(Uri.decodeFull(path.substring(1)), chapter);
        } catch (_) {}
      }
      // Đếm chương giống lúc nhập sách: trang không có chữ thì không tính.
      final text = html
          .replaceAll(RegExp(r'<(script|style|head)[\s\S]*?</\1>'), '')
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .replaceAll('&nbsp;', '')
          .trim();
      if (text.isNotEmpty) index++;
    }
    // Ảnh nằm trong sách nhưng không trang nào trỏ tới.
    for (final name in files.keys.where(_imageName.hasMatch).toList()..sort()) {
      add(name, 0);
    }
  } catch (_) {}
  return out;
}
