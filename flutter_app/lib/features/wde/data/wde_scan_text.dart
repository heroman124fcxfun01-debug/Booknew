/// Xử lý chữ quét được và đoạn JS tìm nút sang chương.
library;

final _chapterLine = RegExp(r'^(chương|chapter|hồi)\s*\d+', caseSensitive: false);

String _key(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Ghép các màn hình quét liên tiếp: bỏ phần chồng nhau giữa hai lần cuộn.
void appendScreen(List<String> all, List<String> screen) {
  var overlap = 0;
  final max = screen.length < all.length ? screen.length : all.length;
  for (var n = max; n > 0; n--) {
    var same = true;
    for (var i = 0; i < n; i++) {
      if (_key(all[all.length - n + i]) != _key(screen[i])) {
        same = false;
        break;
      }
    }
    if (same) {
      overlap = n;
      break;
    }
  }
  all.addAll(screen.skip(overlap));
}

/// Nối dòng thành đoạn (xuống dòng mà chưa có dấu kết câu thì nối tiếp),
/// bỏ link và tên chương lặp lại.
List<String> linesToParagraphs(List<String> lines) {
  final out = <String>[];
  final headings = <String>{};
  var buffer = '';
  void flush() {
    if (buffer.isNotEmpty) out.add(buffer);
    buffer = '';
  }

  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty || RegExp(r'https?://|www\.').hasMatch(line)) continue;
    if (_chapterLine.hasMatch(line) && line.length < 90) {
      flush();
      if (headings.add(_key(line))) out.add(line);
      continue;
    }
    buffer = buffer.isEmpty ? line : '$buffer $line';
    if (RegExp(r'''[.!?…:"”'’»]$''').hasMatch(line)) flush();
  }
  flush();
  return out;
}

/// Bấm nút/link sang chương sau. Trả về true nếu tìm thấy.
/// Ưu tiên rel=next, rồi chữ "chương sau/tiếp/next/mũi tên"; lấy nút nằm thấp
/// nhất trang để tránh mũi tên lật trang ở phía trên.
const String kClickNextChapterJs = r'''
(function () {
  var bad = /(trước|prev|back|lùi|‹|«|←)/i;
  var good = /(chương sau|chương tiếp|chap sau|tiếp theo|trang sau|next|下一|^\s*(sau|tiếp)\s*$|^[\s›»→>]+$|sau\s*[›»→>]+)/i;
  var els = Array.prototype.slice.call(
    document.querySelectorAll('a,button,[role="button"],input[type="button"]'));
  var best = null, bestScore = 0;
  els.forEach(function (e) {
    var r = e.getBoundingClientRect();
    if (r.width < 4 || r.height < 4 || e.disabled) return;
    var label = (e.innerText || e.value || '').trim();
    var meta = [e.id, e.className, e.title, e.getAttribute('aria-label'),
      e.getAttribute('rel')].join(' ');
    if (label.length > 40 || bad.test(label) ||
        /(^|[\s_-])prev/i.test(meta)) return;
    var score = 0;
    if (/(^|\s)next(\s|$)/i.test(e.getAttribute('rel') || '')) score = 4;
    else if (/next[_-]?chap|chap[_-]?next/i.test(meta)) score = 4;
    else if (good.test(label)) score = 3;
    else if (/(^|[\s_-])next([\s_-]|$)/i.test(meta)) score = 2;
    if (score === 0) return;
    if (score > bestScore || (score === bestScore &&
        r.top + window.scrollY >
        best.getBoundingClientRect().top + window.scrollY)) {
      best = e; bestScore = score;
    }
  });
  if (!best) return false;
  best.click();
  return true;
})();
''';
