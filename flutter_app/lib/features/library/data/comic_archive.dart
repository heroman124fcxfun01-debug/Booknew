import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';

import 'pdf_text.dart';

/// Đuôi tệp được phép nhập thành sách.
const kBookImportExtensions = {
  'epub', 'pdf', 'txt', 'mobi', 'azw3', 'fb2', 'cbz', 'cbr', 'zip',
};

const _comicExtensions = {'cbz', 'cbr', 'zip'};

/// Loại tệp nhập vào, quyết định có cần hỏi chuyển sang EPUB không.
enum ImportKind { epub, text, scannedPdf, comic }

/// Sắp xếp "trang2" đứng trước "trang10".
String _naturalKey(String name) => name
    .toLowerCase()
    .replaceAllMapped(RegExp(r'\d+'), (m) => m[0]!.padLeft(8, '0'));

/// Mở tệp truyện tranh, trả về các trang ảnh đúng thứ tự. Nhớ đóng [input].
/// Đọc theo luồng để tệp vài trăm MB không phải nạp hết vào bộ nhớ.
Future<
    ({
      InputFileStream input,
      List<ArchiveFile> pages,
      List<({String title, int page})> toc,
    })> openComic(String path) async {
  final head = await File(path).openRead(0, 4).expand((b) => b).toList();
  if (String.fromCharCodes(head) == 'Rar!') {
    throw const FormatException(
        'Tệp CBR nén kiểu RAR chưa đọc được. Hãy đổi sang CBZ (ZIP).');
  }
  final input = InputFileStream(path);
  try {
    final archive = ZipDecoder().decodeStream(input);
    final pages = archive
        .where((f) =>
            f.isFile &&
            RegExp(r'\.(jpe?g|png|webp|gif|bmp)$', caseSensitive: false)
                .hasMatch(f.name) &&
            !f.name.contains('__MACOSX'))
        .toList()
      ..sort((a, b) => _naturalKey(a.name).compareTo(_naturalKey(b.name)));
    if (pages.isEmpty) {
      throw const FormatException('Không thấy trang ảnh nào trong tệp.');
    }
    return (input: input, pages: pages, toc: _toc(archive, pages.length));
  } catch (_) {
    await input.close();
    rethrow;
  }
}

/// Mục lục do app ghi vào CBZ khi tải truyện tranh; tệp ngoài thì không có.
List<({String title, int page})> _toc(Archive archive, int pages) {
  try {
    final file = archive.findFile('chapters.json');
    if (file == null) return const [];
    final list = jsonDecode(utf8.decode(file.content as List<int>)) as List;
    return [
      for (final c in list.whereType<Map>())
        if ((c['page'] as num).toInt() < pages)
          (title: '${c['title']}', page: (c['page'] as num).toInt()),
    ];
  } catch (_) {
    return const [];
  }
}

/// Phân loại tệp trước khi nhập. Ném [FormatException] nếu không nhập được.
Future<ImportKind> classifyImport(String path, String extension) async {
  final ext = extension.toLowerCase();
  if (!kBookImportExtensions.contains(ext)) {
    throw const FormatException('Định dạng này chưa hỗ trợ.');
  }
  if (_comicExtensions.contains(ext)) {
    final comic = await openComic(path);
    await comic.input.close();
    return ImportKind.comic;
  }
  if (ext == 'epub') return ImportKind.epub;
  if (ext == 'pdf') {
    // PDF không có lớp chữ là ảnh quét / truyện tranh: khỏi hỏi.
    try {
      if (!await pdfHasText(path)) return ImportKind.scannedPdf;
    } catch (_) {
      return ImportKind.scannedPdf;
    }
  }
  return ImportKind.text;
}
