import 'package:booknew/features/wde/data/wde_scan_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  edgeTests();
  test('bỏ phần chồng giữa hai màn hình', () {
    final all = ['một', 'hai', 'ba'];
    appendScreen(all, ['hai', 'ba', 'bốn']);
    expect(all, ['một', 'hai', 'ba', 'bốn']);
  });

  test('nối dòng, bỏ link và tên chương lặp', () {
    expect(
      linesToParagraphs([
        'Chương 2: Mở đầu',
        'Chương 2: Mở đầu',
        'Hắn bước vào',
        'căn phòng.',
        'www.truyen.vn',
      ]),
      ['Chương 2: Mở đầu', 'Hắn bước vào căn phòng.'],
    );
  });
}

// Header lặp, số trang và ranh giới chương
void edgeTests() {
  test('bỏ header lặp và số trang', () {
    final pages = [
      const [ScanLine('Truyện A', 0.03), ScanLine('dòng một', 0.5), ScanLine('1/9', 0.95)],
      const [ScanLine('Truyện A', 0.03), ScanLine('dòng hai', 0.5), ScanLine('2/9', 0.95)],
    ];
    expect(stripRepeatedEdges(pages), [
      ['dòng một'],
      ['dòng hai'],
    ]);
  });

  test('nhận ra trang mở đầu chương khác', () {
    expect(
      startsAnotherChapter(
          const [ScanLine('Chương 3: Gặp lại', 0.2)], 'chương 2'),
      isTrue,
    );
  });
}
