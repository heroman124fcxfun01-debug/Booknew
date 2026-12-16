import 'dart:convert';
import 'dart:io';

import 'package:booknew/features/library/data/chapter_store.dart';
import 'package:booknew/features/library/models/library_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('lazy_chapters');
    for (var i = 0; i < 30; i++) {
      File('${dir.path}/chap_${(i + 1).toString().padLeft(4, '0')}.json')
          .writeAsStringSync(jsonEncode(LibraryChapterContent(
                  index: i, title: 'Chương ${i + 1}', paragraphs: ['a$i', 'b$i'])
              .toJson()));
    }
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('mở sách chỉ lập danh sách tên, đọc từng chương khi cần', () async {
    final list = await LazyChapters.open(dir.path);
    expect(list.length, 30);
    expect(list.titleAt(4), 'Chương 5');
    // Lập mục lục lần đầu thì lưu lại để lần sau khỏi đọc nội dung.
    expect(File('${dir.path}/$kChapterTitlesFile').existsSync(), isTrue);
    list.focus(10);
    final c = list[10];
    expect(c.paragraphs, ['a10', 'b10']);
    expect(identical(list[10], c), isTrue);
    expect(list.indexOfParagraphs(c.paragraphs), 10);
  });

  test('chương xa chỗ đang đọc không giữ trong bộ nhớ', () async {
    final list = await LazyChapters.open(dir.path);
    list.focus(2);
    final far = list[25];
    expect(far.paragraphs, ['a25', 'b25']);
    expect(identical(list[25], far), isFalse);
    expect(list.indexOfParagraphs(far.paragraphs), -1);
  });

  test('đọc cả cuốn khi cần', () async {
    final list = await LazyChapters.open(dir.path);
    final all = await list.loadAll();
    expect(all.length, 30);
    expect(all.last.title, 'Chương 30');
  });
}
