import 'package:booknew/features/library/data/title_list_export.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('liệt kê theo mục, đánh số theo thứ tự tên', () {
    final text = buildTitleList([
      (
        name: 'Thư viện chung',
        groups: {
          'Sách chữ': [titleLine('B', 'x'), titleLine('A\n một', '')],
          'Truyện tranh': <String>[],
        },
      ),
    ], DateTime(2026, 12, 5));
    expect(text, contains('Xuất ngày 05/12/2026'));
    expect(text, contains('THƯ VIỆN CHUNG (2)'));
    expect(text, contains('1. A một\n2. B - x'));
    expect(text, contains('Truyện tranh (0) ---\n(chưa có)'));
  });
}
