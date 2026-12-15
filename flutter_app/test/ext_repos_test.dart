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

  test('đổi link người dùng dán thành địa chỉ plugin.json', () {
    const raw = 'https://raw.githubusercontent.com';
    expect(extRepoJsonUrl('https://github.com/dat-bi/ext-vbook'),
        '$raw/dat-bi/ext-vbook/HEAD/plugin.json');
    expect(extRepoJsonUrl('  dat-bi/ext-vbook '),
        '$raw/dat-bi/ext-vbook/HEAD/plugin.json');
    expect(extRepoJsonUrl('https://github.com/a/b.git'),
        '$raw/a/b/HEAD/plugin.json');
    expect(extRepoJsonUrl('https://github.com/a/b/tree/dev'),
        '$raw/a/b/dev/plugin.json');
    expect(extRepoJsonUrl('https://github.com/a/b/blob/main/x/plugin.json'),
        '$raw/a/b/main/x/plugin.json');
    expect(extRepoJsonUrl('$raw/a/b/main/plugin.json'),
        '$raw/a/b/main/plugin.json');
    expect(extRepoJsonUrl('$raw/a/b/main'), '$raw/a/b/main/plugin.json');
    expect(extRepoJsonUrl('https://example.com/kho/plugin.json'),
        'https://example.com/kho/plugin.json');
    expect(extRepoJsonUrl('https://example.com/trang'), isNull);
    expect(extRepoJsonUrl('datbi'), isNull);
    expect(extRepoJsonUrl(''), isNull);
    expect(extRepoJsonUrl('ftp://github.com/a/b'), isNull);
  });

  test('truyện trong tủ giữ tiến độ và cờ mất link khi lưu rồi đọc lại', () {
    final item = ExtItem(
      extId: 'khotruyen_cuutruyen',
      url: 'https://cuutruyen.net/manga/1',
      title: 'Truyện thử',
      chapterIndex: 7,
      chapterCount: 40,
      favorite: true,
      linkLost: true,
    );
    final back = ExtItem.fromJson(item.toJson());
    expect(back.key, item.key);
    expect(back.chapterIndex, 7);
    expect(back.chapterCount, 40);
    expect(back.favorite, isTrue);
    expect(back.linkLost, isTrue);
    expect(ExtItem.fromJson({...item.toJson()}..remove('linkLost')).linkLost,
        isFalse);
  });
}
