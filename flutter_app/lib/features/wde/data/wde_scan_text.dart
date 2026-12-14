/// Xử lý chữ quét được và đoạn JS tìm nút sang chương.
library;

final _chapterLine = RegExp(r'^(chương|chapter|hồi)\s*\d+', caseSensitive: false);

String _key(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Một dòng OCR, vị trí tính theo tỉ lệ chiều cao màn hình (0 = đỉnh, 1 = đáy).
class ScanLine {
  const ScanLine(this.text, this.y);
  final String text;
  final double y;
}

bool isChapterHeading(String line) =>
    line.length < 90 && _chapterLine.hasMatch(line.trim());

/// Khóa so sánh tên chương: "Chương 12: ..." -> "chương 12".
String chapterKey(String heading) =>
    _chapterLine.firstMatch(heading.trim())?.group(0)?.toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ') ??
    '';

final _pageMark = RegExp(
    r'^(trang\s*)?\d{1,4}(\s*/\s*\d{1,4})?$|^\d{1,3}([.,]\d+)?\s*%$|trang cuối của chương',
    caseSensitive: false);

bool isLastPageOfChapter(List<ScanLine> page) => page
    .any((l) => l.text.toLowerCase().contains('trang cuối của chương'));

/// Trang lật tới đã mở đầu chương khác chưa (tiêu đề nằm ở nửa trên).
bool startsAnotherChapter(List<ScanLine> page, String currentKey) =>
    currentKey.isNotEmpty &&
    page.any((l) =>
        l.y > 0.08 &&
        l.y < 0.5 &&
        isChapterHeading(l.text) &&
        chapterKey(l.text) != currentKey);

/// Bỏ header/footer lặp lại giữa các màn hình, số trang và phần trăm.
List<List<String>> stripRepeatedEdges(List<List<ScanLine>> pages) {
  bool edge(ScanLine l) => l.y < 0.12 || l.y > 0.9;
  String norm(String s) => _key(s).replaceAll(RegExp(r'\d+'), '#');
  final count = <String, int>{};
  for (final page in pages) {
    for (final k in {for (final l in page.where(edge)) norm(l.text)}) {
      count[k] = (count[k] ?? 0) + 1;
    }
  }
  final keptHeadings = <String>{};
  return [
    for (final page in pages)
      [
        for (final l in page)
          if (!(edge(l) && _pageMark.hasMatch(l.text.trim())) &&
              (!edge(l) ||
                  (count[norm(l.text)] ?? 0) < 2 ||
                  (count[norm(l.text)] ?? 0) * 2 < pages.length ||
                  // Tên chương vẫn giữ lại một lần
                  (isChapterHeading(l.text) && keptHeadings.add(_key(l.text)))))
            l.text,
      ],
  ];
}

/// Hai dòng OCR coi là một (cho phép sai vài chữ).
bool _sameLine(String a, String b) {
  final x = _key(a).split(' '), y = _key(b).split(' ');
  if (x.join(' ') == y.join(' ')) return true;
  if (x.length < 4 || y.length < 4) return false;
  final common = x.toSet().intersection(y.toSet()).length;
  return common / (x.length > y.length ? x.length : y.length) >= 0.8;
}

/// Ghép các màn hình quét liên tiếp: bỏ phần chồng nhau giữa hai lần cuộn.
/// Cho phép tối đa 2 dòng cuối bị cắt nửa ở mép màn hình trước.
void appendScreen(List<String> all, List<String> screen) {
  for (var drop = 0; drop <= 2 && drop < all.length; drop++) {
    final end = all.length - drop;
    final max = screen.length < end ? screen.length : end;
    // Khi phải bỏ dòng cuối thì cần khớp ít nhất 2 dòng để khỏi ghép nhầm
    for (var n = max; n >= (drop == 0 ? 1 : 2); n--) {
      var same = true;
      for (var i = 0; i < n && same; i++) {
        same = _sameLine(all[end - n + i], screen[i]);
      }
      if (same) {
        all.removeRange(end, all.length);
        all.addAll(screen.skip(n));
        return;
      }
    }
  }
  all.addAll(screen);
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

/// Các cách lật trang ngang, thử lần lượt đến khi chữ trên màn hình đổi.
const List<String> kTurnPageJs = [
  // Vuốt từ phải sang trái
  r'''
(function () {
  var y = innerHeight / 2;
  var el = document.elementFromPoint(innerWidth * 0.8, y) || document.body;
  function send(type, x, end) {
    var t = new Touch({identifier: 1, target: el, clientX: x, clientY: y});
    el.dispatchEvent(new TouchEvent(type, {bubbles: true, cancelable: true,
      touches: end ? [] : [t], changedTouches: [t]}));
  }
  try {
    send('touchstart', innerWidth * 0.85);
    send('touchmove', innerWidth * 0.5);
    send('touchmove', innerWidth * 0.15);
    send('touchend', innerWidth * 0.15, true);
  } catch (e) {}
})();
''',
  // Phím mũi tên phải
  r'''
document.dispatchEvent(new KeyboardEvent('keydown',
  {key: 'ArrowRight', code: 'ArrowRight', keyCode: 39, which: 39, bubbles: true}));
''',
  // Chạm mép phải
  r'''
(function () {
  var el = document.elementFromPoint(innerWidth * 0.93, innerHeight / 2);
  if (el) el.click();
})();
''',
  // Trang chia cột cuộn ngang
  r'''window.scrollBy(innerWidth, 0);''',
];

/// Ghi nhớ nút sang chương do người dùng tự chạm (một lần).
const String kPickNextButtonJs = r'''
(function () {
  function path(e) {
    var parts = [];
    while (e && e.nodeType === 1 && e !== document.body) {
      if (e.id && !/\d{3,}/.test(e.id)) {
        parts.unshift('#' + CSS.escape(e.id));
        return parts.join(' > ');
      }
      var i = 1, s = e;
      while ((s = s.previousElementSibling)) if (s.tagName === e.tagName) i++;
      parts.unshift(e.tagName.toLowerCase() + ':nth-of-type(' + i + ')');
      e = e.parentElement;
    }
    return 'body > ' + parts.join(' > ');
  }
  function pick(ev) {
    ev.preventDefault();
    ev.stopPropagation();
    document.removeEventListener('click', pick, true);
    var t = ev.target.closest('a,button,[role="button"]') || ev.target;
    window.flutter_inappwebview.callHandler('pickNext', path(t));
  }
  document.addEventListener('click', pick, true);
})();
''';
