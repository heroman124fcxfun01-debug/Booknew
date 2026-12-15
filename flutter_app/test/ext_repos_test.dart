import 'package:booknew/features/extensions/state/ext_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('danh sách kho tiện ích: khóa không trùng, địa chỉ là plugin.json', () {
    final keys = kExtRepos.map((r) => r.key).toList();
    expect(keys.toSet().length, keys.length);
    for (final r in kExtRepos) {
      expect(r.url.startsWith('https://raw.githubusercontent.com/'), isTrue,
          reason: r.name);
      expect(r.url.endsWith('/plugin.json'), isTrue, reason: r.name);
      // Mã tiện ích ghép từ khóa kho + "_", nên khóa không được chứa "_".
      expect(r.key.contains('_'), isFalse, reason: r.key);
    }
  });
}
