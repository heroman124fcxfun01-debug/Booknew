import 'package:pdfrx/pdfrx.dart';

/// Một chương lấy ra từ PDF.
class PdfChapter {
  const PdfChapter(this.title, this.paragraphs);
  final String title;
  final List<String> paragraphs;
}

/// Đọc lớp chữ của từng trang PDF. PDF dạng ảnh quét sẽ cho chuỗi rỗng.
Future<List<String>> extractPdfPages(String path) async {
  final doc = await PdfDocument.openFile(path);
  try {
    final pages = <String>[];
    for (final page in doc.pages) {
      final text = await page.loadText();
      pages.add(text?.fullText ?? '');
    }
    return pages;
  } finally {
    await doc.dispose();
  }
}

/// Lấy mẫu vài trang xem PDF có chữ thật hay chỉ là ảnh.
Future<bool> pdfHasText(String path) async {
  final doc = await PdfDocument.openFile(path);
  try {
    final count = doc.pages.length;
    final step = count <= 8 ? 1 : count ~/ 8;
    for (var i = 0; i < count; i += step) {
      final text = await doc.pages[i].loadText();
      // Vài chữ đóng dấu trên trang ảnh không tính là sách chữ.
      if ((text?.fullText.trim().length ?? 0) > 80) return true;
    }
    return false;
  } finally {
    await doc.dispose();
  }
}

Future<List<PdfChapter>> readPdfChapters(
    String path, String fallbackTitle) async {
  return pdfPagesToChapters(await extractPdfPages(path), fallbackTitle);
}

final _heading = RegExp(
  r'^(chương|chapter|hồi|quyển)\s+(\d+|[ivxlc]+)\b',
  caseSensitive: false,
);
final _pageNumber = RegExp(
  r'^[\-–—\s]*(trang|page)?\s*\d+(\s*/\s*\d+)?[\-–—\s]*$',
  caseSensitive: false,
);
final _sentenceEnd = RegExp(r'[.!?…:]["”’»\)\]]*$');

/// Ghép các dòng bị ngắt cứng thành đoạn văn, bỏ số trang và
/// đầu/chân trang lặp lại, rồi chia chương theo tiêu đề "Chương N".
List<PdfChapter> pdfPagesToChapters(List<String> pages, String fallbackTitle) {
  final lines = [
    for (final page in pages)
      page
          .split(RegExp(r'\r\n|\r|\n'))
          .map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim())
          .where((l) => l.isNotEmpty)
          .toList(),
  ];

  // Dòng đầu/cuối trang xuất hiện ở nhiều trang là header/footer.
  String key(String l) => l.replaceAll(RegExp(r'\d+'), '#').toLowerCase();
  final seen = <String, int>{};
  for (final page in lines) {
    if (page.isEmpty) continue;
    for (final k in {key(page.first), key(page.last)}) {
      seen[k] = (seen[k] ?? 0) + 1;
    }
  }
  final repeated = <String>{
    for (final e in seen.entries)
      if (e.value >= 3 && e.value * 2 >= lines.length) e.key,
  };

  final chapters = <PdfChapter>[];
  var title = fallbackTitle;
  var paragraphs = <String>[];
  var buffer = '';
  var hasHeading = false;

  void flushParagraph() {
    if (buffer.isNotEmpty) paragraphs.add(buffer);
    buffer = '';
  }

  void flushChapter() {
    flushParagraph();
    if (paragraphs.isNotEmpty) chapters.add(PdfChapter(title, paragraphs));
    paragraphs = <String>[];
  }

  for (var p = 0; p < lines.length; p++) {
    final page = lines[p];
    for (var i = 0; i < page.length; i++) {
      final line = page[i];
      final edge = i == 0 || i == page.length - 1;
      if (edge && _pageNumber.hasMatch(line)) continue;
      final isHeading = line.length <= 90 && _heading.hasMatch(line);
      // Tiêu đề chương lặp ở đầu mỗi trang chỉ tính một lần.
      if (isHeading && hasHeading && key(line) == key(title) && edge) {
        if (line.toLowerCase() == title.toLowerCase()) continue;
      }
      if (edge && !isHeading && repeated.contains(key(line))) continue;
      if (isHeading) {
        flushChapter();
        title = line;
        hasHeading = true;
        continue;
      }
      if (buffer.isEmpty) {
        buffer = line;
      } else if (buffer.endsWith('-') && line.startsWith(RegExp(r'[a-z]'))) {
        buffer = buffer.substring(0, buffer.length - 1) + line;
      } else {
        buffer = '$buffer $line';
      }
      if (_sentenceEnd.hasMatch(line)) flushParagraph();
    }
    // Không có tiêu đề chương thì chia mỗi 20 trang cho dễ đọc.
    if (!hasHeading && (p + 1) % 20 == 0 && p + 1 < lines.length) {
      flushChapter();
      title = '$fallbackTitle (từ trang ${p + 2})';
    }
  }
  flushChapter();
  return chapters;
}
