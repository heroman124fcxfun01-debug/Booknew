import 'package:booknew/features/extensions/data/ext_youtube.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tên bộ truyện đoán từ tên video: bỏ số tập và phần trong ngoặc', () {
    expect(
      ExtYoutube.seriesParts('Phàm Nhân Tu Tiên - Tập 132 | Truyện Audio').first,
      'Phàm Nhân Tu Tiên',
    );
    expect(
      ExtYoutube.seriesParts('[Full] ĐẤU LA ĐẠI LỤC TẬP 134-135').first,
      'ĐẤU LA ĐẠI LỤC',
    );
    expect(ExtYoutube.seriesParts('132. Ma Thổi Đèn (bản đọc mới)').first,
        'Ma Thổi Đèn');
  });
}
