/// Sửa địa chỉ âm thanh của những nguồn đã chuyển máy chủ.
///
/// Kênh Sách Nói (kenhsachnoi.com) vẫn trả về link cũ
/// `https://s1.phatphapungdung.com/media2/bookspeak/...`, nhưng máy chủ `s1`
/// đã ngừng (tên miền con không còn nên điện thoại báo "Failed host lookup").
/// File vẫn còn, nay nằm ở `https://media.phatphapungdung.com/data/sach-noi/...`
/// với phần đường dẫn phía sau giữ nguyên.
class ExtLinkFix {
  ExtLinkFix._();

  /// Mỗi luật: mẫu link cũ (không phân biệt hoa thường, http hay https) và
  /// tiền tố mới thay vào. Thêm một dòng ở đây khi nguồn khác đổi máy chủ.
  static final Map<RegExp, String> _moves = {
    RegExp(r'^https?://s1\.phatphapungdung\.com/media2/bookspeak/',
        caseSensitive: false): 'https://media.phatphapungdung.com/data/sach-noi/',
  };

  /// Trả về link đã sửa nếu [url] thuộc máy chủ đã chuyển; không thì giữ nguyên.
  static String apply(String url) {
    for (final e in _moves.entries) {
      if (e.key.hasMatch(url)) return url.replaceFirst(e.key, e.value);
    }
    return url;
  }
}
