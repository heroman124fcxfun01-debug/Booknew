import 'package:booknew/features/wde/data/wde_scan_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
