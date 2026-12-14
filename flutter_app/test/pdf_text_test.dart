import 'package:booknew/features/library/data/pdf_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ghép dòng, bỏ header/số trang, chia chương', () {
    final chapters = pdfPagesToChapters([
      'Tên Sách\nChương 1\nTrời đã tối và gió\nthổi rất mạnh.\n1',
      'Tên Sách\nAnh ấy về nhà.\n2',
      'Tên Sách\nChương 2\nSáng hôm sau.\n3',
    ], 'Sách');
    expect(chapters.map((c) => c.title), ['Chương 1', 'Chương 2']);
    expect(chapters[0].paragraphs,
        ['Trời đã tối và gió thổi rất mạnh.', 'Anh ấy về nhà.']);
    expect(chapters[1].paragraphs, ['Sáng hôm sau.']);
  });

  test('PDF ảnh quét không có chữ', () {
    expect(pdfPagesToChapters(['', ''], 'Sách'), isEmpty);
  });
}
