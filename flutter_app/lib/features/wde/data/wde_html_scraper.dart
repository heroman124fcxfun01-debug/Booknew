import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import '../models/wde_models.dart';

/// Pure-HTML Web Novel Scraper with built-in URL safety validation:
/// - Restricts outbound fetches strictly to public `http:` / `https:` URLs
/// - Blocks loopback, link-local metadata, and private RFC1918 addresses
/// - Strips `<script>`, `<style>`, `<iframe>`, ads, and junk watermark lines
class WdeHtmlScraper {
  static const _maxBytes = 5 * 1024 * 1024; // 5 MB safety cap
  static const _timeout = Duration(seconds: 15);
  static const _userAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36';

  /// Validates that [rawUrl] is a safe, public HTTP/HTTPS URL.
  static Uri validateSafePublicHttpUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Đường dẫn URL không được để trống.');
    }
    final normalized = trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const FormatException('Chỉ hỗ trợ đường dẫn http:// hoặc https:// hợp lệ.');
    }

    final host = uri.host.toLowerCase();
    if (host == 'localhost' ||
        host.endsWith('.local') ||
        host.endsWith('.internal') ||
        host == '::1' ||
        host == '0.0.0.0') {
      throw const FormatException('Không cho phép truy cập địa chỉ nội bộ.');
    }

    // Block IPv4 loopback, link-local, and RFC1918 private ranges
    final ipv4 = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$')
        .firstMatch(host);
    if (ipv4 != null) {
      final a = int.parse(ipv4.group(1)!);
      final b = int.parse(ipv4.group(2)!);
      if (a == 127 ||
          a == 10 ||
          a == 0 ||
          (a == 169 && b == 254) ||
          (a == 172 && b >= 16 && b <= 31) ||
          (a == 192 && b == 168)) {
        throw const FormatException(
            'Không cho phép quét địa chỉ mạng riêng tư / loopback.');
      }
    }
    return uri;
  }

  static const _maxTocPages = 200;
  static const _maxSplitPages = 20;

  /// Tải trang: tự đi theo chuyển hướng (kiểm tra từng chặng), thử lại 3 lần.
  Future<_Page> _fetch(Uri uri) async {
    for (var attempt = 1;; attempt++) {
      try {
        return await _fetchOnce(uri);
      } on _Blocked {
        rethrow;
      } catch (e) {
        if (attempt >= 3) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 1500 * attempt));
      }
    }
  }

  Future<_Page> _fetchOnce(Uri start) async {
    final client = http.Client();
    try {
      var uri = start;
      for (var hop = 0; hop < 6; hop++) {
        final req = http.Request('GET', uri)
          ..followRedirects = false
          ..headers['User-Agent'] = _userAgent
          ..headers['Accept'] = 'text/html,application/xhtml+xml;q=0.9,*/*;q=0.8'
          ..headers['Accept-Language'] = 'vi-VN,vi;q=0.9,en-US;q=0.8';
        final res = await client.send(req).timeout(_timeout);
        final location = res.headers['location'];
        if (res.statusCode >= 300 && res.statusCode < 400 && location != null) {
          await res.stream.drain<void>();
          uri = validateSafePublicHttpUrl(uri.resolve(location).toString());
          continue;
        }
        final bytes = <int>[];
        await for (final chunk in res.stream.timeout(_timeout)) {
          bytes.addAll(chunk);
          if (bytes.length > _maxBytes) {
            throw Exception('Trang HTML vượt quá giới hạn an toàn 5 MB.');
          }
        }
        // Phải giải mã UTF-8, không thì chữ tiếng Việt vỡ và mất chữ "Chương".
        final text = utf8.decode(bytes, allowMalformed: true);
        final sample = text.substring(0, text.length < 3200 ? text.length : 3200)
            .toLowerCase();
        if (sample.contains('cf-browser-verification') ||
            sample.contains('just a moment...') ||
            sample.contains('verify you are human')) {
          throw const _Blocked(
              'Trang bật chống bot (Cloudflare), hãy dùng "Duyệt web" để quét.');
        }
        if (res.statusCode == 401 || res.statusCode == 403) {
          throw _Blocked('Trang từ chối truy cập (HTTP ${res.statusCode}), '
              'hãy dùng "Duyệt web" để quét.');
        }
        if (res.statusCode >= 400) {
          throw Exception('Máy chủ phản hồi mã lỗi HTTP ${res.statusCode}');
        }
        return _Page(uri, text);
      }
      throw Exception('Trang chuyển hướng quá nhiều lần.');
    } finally {
      client.close();
    }
  }

  // ------------------------------------------------------------- mục lục

  static const _tocSelectors = [
    '#list-chapter a[href]', '.list-chapter a[href]', '#chapter-list a[href]',
    '.chapter-list a[href]', '.list-chap a[href]', '.chapters a[href]',
    '.book-chapters a[href]', '.panel-chapters a[href]',
    '.list-chapters a[href]', '#chapters a[href]', '.l-chapters a[href]',
  ];

  static const _nextTocSelectors = [
    '.pagination li.active + li a[href]',
    'a[rel=next]',
    '.pagination a[title*="Trang tiếp"]',
    '.pagination a[title*="Trang sau"]',
    '.page-nav a.next',
  ];

  static final _chapterUrlRe = RegExp(
      r'(chuong|chapter|chap|hoi|quyen|tap)[-_/=]?\d+',
      caseSensitive: false);
  static final _chapterTitleRe = RegExp(
      r'^(chương|chuong|chapter|chap|hồi|tập|quyển|tiết|phần|ngoại\s*truyện|vĩ\s*thanh|mở\s*đầu)',
      caseSensitive: false);
  static final _titleNumberRe = RegExp(
      r'(?:chương|chuong|chapter|chap|hồi)\s*[:.#\-]?\s*(\d{1,5})',
      caseSensitive: false);
  static final _urlNumberRe = RegExp(
      r'(?:chuong|chapter|chap|hoi)[-_/=]?(\d{1,5})',
      caseSensitive: false);
  static final _tocPageRe = RegExp(
      r'(?:/(?:trang-|page/)?(\d{1,4})(?:\.html?)?/?|[?&](?:page|trang|p)=(\d{1,4}))$',
      caseSensitive: false);
  static final _explicitPageRe = RegExp(
      r'(?:/(?:trang-|page/)\d{1,4}(?:\.html?)?/?|[?&](?:page|trang)=\d{1,4})$',
      caseSensitive: false);

  static final _pagerRe = RegExp(
      r'^(\d+|[»›>«‹<]+|(trang\s*)?(sau|trước|tiếp|cuối|đầu)(\s*[»›>])?|next|last)$',
      caseSensitive: false);

  static String _noFragment(String url) => url.split('#').first;

  static String _norm(String url) =>
      _noFragment(url).replaceAll(RegExp(r'/+$'), '').toLowerCase();

  static Uri? _abs(Uri base, String? href) {
    final h = href?.trim() ?? '';
    if (h.isEmpty || h.startsWith('#')) return null;
    try {
      final u = base.resolve(h);
      return u.scheme == 'http' || u.scheme == 'https' ? u : null;
    } catch (_) {
      return null;
    }
  }

  static String _host(Uri u) => u.host.toLowerCase().replaceFirst('www.', '');

  static List<dom.Element> _select(dom.Document doc, String selector) {
    try {
      return doc.querySelectorAll(selector);
    } catch (_) {
      return const [];
    }
  }

  static String _label(dom.Element a) =>
      a.text.replaceAll(RegExp(r'\s+'), ' ').trim();

  static int? _number(String title, String url) {
    final m = _titleNumberRe.firstMatch(title) ?? _urlNumberRe.firstMatch(url);
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  List<WdeChapterLink> _links(_Page page) {
    final base = _norm(page.uri.toString());
    final seen = <String>{};
    final links = <WdeChapterLink>[];
    void collect(List<dom.Element> anchors, {required bool strict}) {
      for (final a in anchors) {
        final u = _abs(page.uri, a.attributes['href']);
        if (u == null || _host(u) != _host(page.uri)) continue;
        final url = u.toString();
        final key = _norm(url);
        if (key == base || seen.contains(key)) continue;
        final label = _label(a);
        if (label.length < 2 || label.length > 160) continue;
        // Nút phân trang (2, », Trang sau…) không phải là chương.
        if (_tocPageRe.hasMatch(_noFragment(url)) && _pagerRe.hasMatch(label)) {
          continue;
        }
        if (strict &&
            !_chapterUrlRe.hasMatch(url) &&
            !_chapterTitleRe.hasMatch(label)) {
          continue;
        }
        seen.add(key);
        links.add(WdeChapterLink(index: links.length, title: label, url: url));
      }
    }

    for (final selector in _tocSelectors) {
      final found = _select(page.doc, selector);
      if (found.length >= 3) {
        collect(found, strict: false);
        if (links.length >= 3) break;
      }
    }
    if (links.length < 3) {
      collect(_select(page.doc, 'a[href]'), strict: true);
    }
    return links;
  }

  /// Web chỉ cho link theo số (1, 2 … 161): lấy số lớn nhất rồi tự ghép đủ.
  List<String> _numberedPages(_Page page, String tocUrl) {
    final base = _noFragment(tocUrl)
        .replaceFirst(_tocPageRe, '')
        .replaceAll(RegExp(r'/+$'), '')
        .toLowerCase();
    String? template;
    var last = 1;
    for (final a in _select(page.doc, 'a[href]')) {
      final u = _abs(page.uri, a.attributes['href']);
      if (u == null) continue;
      final href = _noFragment(u.toString());
      final m = _tocPageRe.firstMatch(href);
      if (m == null) continue;
      final before =
          href.substring(0, m.start).replaceAll(RegExp(r'/+$'), '').toLowerCase();
      if (before != base) continue;
      final number = int.parse((m.group(1) ?? m.group(2))!);
      if (number > last) {
        last = number;
        template = href;
      }
    }
    if (template == null) return const [];
    final m = _tocPageRe.firstMatch(template)!;
    final digits = (m.group(1) ?? m.group(2))!;
    final at = m.start + m.group(0)!.lastIndexOf(digits);
    return [
      for (var n = 2; n <= last && n <= _maxTocPages; n++)
        template.replaceRange(at, at + digits.length, '$n'),
    ];
  }

  String? _nextTocPage(_Page page, Set<String> visited) {
    String? valid(dom.Element a) {
      final u = _abs(page.uri, a.attributes['href']);
      if (u == null || _host(u) != _host(page.uri)) return null;
      return visited.contains(_norm(u.toString())) ? null : u.toString();
    }

    for (final selector in _nextTocSelectors) {
      for (final a in _select(page.doc, selector)) {
        final next = valid(a);
        if (next != null) return next;
      }
    }
    const arrows = {'>', '»', '›', 'Next', 'Tiếp', 'Sau', 'Trang sau', 'Trang tiếp'};
    for (final a in _select(page.doc, '.pagination a[href], .page-nav a[href]')) {
      if (arrows.contains(_label(a))) {
        final next = valid(a);
        if (next != null) return next;
      }
    }
    final active = _select(page.doc,
        '.pagination li.active, .pagination .current, .page-numbers.current');
    final now = active.isEmpty
        ? null
        : int.tryParse(RegExp(r'\d+').stringMatch(active.first.text) ?? '');
    if (now != null) {
      for (final a in _select(page.doc,
          '.pagination a[href], .page-nav a[href], .nav-links a[href]')) {
        if (_label(a) == '${now + 1}') {
          final next = valid(a);
          if (next != null) return next;
        }
      }
    }
    return null;
  }

  Future<List<WdeChapterLink>> _allTocPages(
      _Page first, void Function(String)? onProgress) async {
    final raw = <WdeChapterLink>[];
    final seen = <String>{};
    final firstUrl = first.uri.toString();
    final visited = {_norm(firstUrl)};
    var numbered = _numberedPages(first, firstUrl);
    var page = first;
    var index = 1;
    while (true) {
      final links = _links(page);
      var added = 0;
      for (final l in links) {
        if (seen.add(_norm(l.url))) added++;
      }
      raw.addAll(links);
      onProgress?.call('Mục lục trang $index · ${seen.length} chương');
      if ((index > 1 && added == 0) || index >= _maxTocPages) break;
      if (index > 1) {
        final more = _numberedPages(page, firstUrl);
        if (more.length > numbered.length) numbered = more;
      }
      final next = index - 1 < numbered.length
          ? numbered[index - 1]
          : _nextTocPage(page, visited);
      if (next == null) break;
      visited.add(_norm(next));
      await Future<void>.delayed(const Duration(milliseconds: 250));
      // Lỗi một trang thì báo luôn, không âm thầm cắt cụt danh sách.
      page = await _fetch(validateSafePublicHttpUrl(next));
      index++;
    }
    return raw;
  }

  /// Mục lục do JavaScript nạp: mở bằng WebView ẩn, đi qua từng trang.
  Future<(_Page, List<WdeChapterLink>)?> _renderedToc(
      String url, void Function(String)? onProgress) async {
    final browser = _HiddenBrowser();
    try {
      final first = await browser.load(url);
      if (first == null) return null;
      final raw = <WdeChapterLink>[];
      final seen = <String>{};
      var numbered = _numberedPages(first, url);
      var page = first;
      var index = 1;
      while (true) {
        final links = _links(page);
        var added = 0;
        for (final l in links) {
          if (seen.add(_norm(l.url))) added++;
        }
        raw.addAll(links);
        onProgress?.call('Mục lục (JavaScript) trang $index · ${seen.length} chương');
        if (added == 0 || index >= _maxTocPages) break;
        if (index > 1) {
          final more = _numberedPages(page, url);
          if (more.length > numbered.length) numbered = more;
        }
        final next = index - 1 < numbered.length
            ? await browser.load(numbered[index - 1])
            : await browser.clickNextPage();
        if (next == null) break;
        page = next;
        index++;
      }
      return (first, raw);
    } catch (_) {
      return null;
    } finally {
      await browser.close();
    }
  }

  /// Bỏ link trùng (giữ vị trí cuối để khối "chương mới nhất" không làm lệch)
  /// rồi sắp theo số chương.
  List<WdeChapterLink> _organize(List<WdeChapterLink> raw) {
    final lastAt = <String, int>{};
    for (var i = 0; i < raw.length; i++) {
      lastAt[_norm(raw[i].url)] = i;
    }
    final unique = [
      for (var i = 0; i < raw.length; i++)
        if (lastAt[_norm(raw[i].url)] == i) raw[i],
    ];
    final numbers = [for (final l in unique) _number(l.title, l.url)];
    final known = numbers.whereType<int>().toList();
    final numbered = known.length >= 2 && known.length >= unique.length * 0.8;
    var ordered = unique;
    if (numbered && known.where((n) => n == 1).length > 1) {
      var falling = 0;
      for (var i = 1; i < known.length; i++) {
        if (known[i] < known[i - 1]) falling++;
      }
      if (falling > known.length ~/ 2) ordered = unique.reversed.toList();
    } else if (numbered) {
      var previous = 0;
      final keyed = <(int, int, WdeChapterLink)>[];
      for (var i = 0; i < unique.length; i++) {
        previous = numbers[i] ?? previous;
        keyed.add((previous, i, unique[i]));
      }
      keyed.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
      ordered = [for (final k in keyed) k.$3];
    }
    return [
      for (var i = 0; i < ordered.length; i++)
        WdeChapterLink(index: i, title: ordered[i].title, url: ordered[i].url),
    ];
  }

  String? _tocLinkOf(_Page page) {
    final wanted = RegExp(
        r'^[^\p{L}\p{N}]*(mục\s*lục|danh\s*sách\s*chương|ds\s*chương|table of contents|toc)[^\p{L}\p{N}]*$',
        caseSensitive: false,
        unicode: true);
    for (final a in _select(page.doc, 'a[href]')) {
      var label = _label(a);
      if (label.isEmpty) label = a.attributes['title']?.trim() ?? '';
      final u = _abs(page.uri, a.attributes['href']);
      if (u != null &&
          wanted.hasMatch(label) &&
          _host(u) == _host(page.uri) &&
          _norm(u.toString()) != _norm(page.uri.toString())) {
        return u.toString();
      }
    }
    return null;
  }

  /// Ảnh bìa của trang truyện (thẻ og:image), tải về tệp tạm.
  Future<String?> fetchCoverImage(String pageUrl) async {
    final page = await _fetch(validateSafePublicHttpUrl(pageUrl));
    final source = page.doc
            .querySelector('meta[property="og:image"]')
            ?.attributes['content'] ??
        page.doc
            .querySelector('.book img, .book-cover img, .cover img')
            ?.attributes['src'];
    if (source == null || source.trim().isEmpty) return null;
    final uri = validateSafePublicHttpUrl(
        page.uri.resolve(source.trim()).toString());
    final response = await http.get(uri, headers: {
      'User-Agent': _userAgent,
      'Referer': page.uri.toString(),
    }).timeout(_timeout);
    final bytes = response.bodyBytes;
    if (response.statusCode != 200 ||
        bytes.length < 1024 ||
        bytes.length > _maxBytes ||
        !(response.headers['content-type'] ?? '').startsWith('image/')) {
      return null;
    }
    final file =
        File('${Directory.systemTemp.path}/wde_cover_${uri.hashCode}.img');
    await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Đọc thông tin truyện và TOÀN BỘ mục lục (mọi trang phân trang).
  Future<WdeScannedToc> scanToc(String rawUrl,
      {void Function(String)? onProgress}) async {
    var start = validateSafePublicHttpUrl(rawUrl).toString();
    // Dán link trang 3 của mục lục thì quay về trang đầu.
    if (_explicitPageRe.hasMatch(_noFragment(start))) {
      start = _noFragment(start).replaceFirst(_explicitPageRe, '');
    }
    onProgress?.call('Đang tải trang truyện…');
    var page = await _fetch(validateSafePublicHttpUrl(start));
    var chapterWithoutToc = false;

    // Người dùng dán link một chương: tìm đường về mục lục.
    if (_urlNumberRe.hasMatch(page.uri.toString())) {
      final link = _tocLinkOf(page);
      _Page? toc;
      if (link != null) {
        try {
          toc = await _fetch(validateSafePublicHttpUrl(link));
        } catch (_) {}
      }
      if (toc != null && _links(toc).length >= 3) {
        page = toc;
      } else {
        chapterWithoutToc = true;
      }
    }

    var raw = chapterWithoutToc
        ? <WdeChapterLink>[]
        : await _allTocPages(page, onProgress);
    final declared = _declaredCount(page.doc);
    final found = _organize(raw).length;
    if (found < 3 || (declared != null && found < declared / 2)) {
      onProgress?.call('Đang mở trang để đọc mục lục JavaScript…');
      final rendered = await _renderedToc(page.uri.toString(), onProgress);
      if (rendered != null &&
          _organize(rendered.$2).length > (found > 2 ? found : 2)) {
        page = rendered.$1;
        raw = rendered.$2;
        chapterWithoutToc = false;
      }
    }

    final doc = page.doc;
    final uri = page.uri;
    // Không có mục lục (dán link chương 1): đi theo nút "Chương sau".
    final listed = chapterWithoutToc ? <WdeChapterLink>[] : _organize(raw);
    final chain = listed.length < 2;

    final rawTitle = (chain
            ? doc.querySelector('.truyen-title, .story-title, .book-title')?.text.trim()
            : null) ??
        doc.querySelector('h1.title, h1[itemprop=name], h3.title, h1')?.text.trim() ??
        doc.querySelector('meta[property="og:title"]')?.attributes['content']?.trim() ??
        doc.querySelector('title')?.text.trim() ??
        uri.host;
    final cleanTitle = rawTitle
        .replaceAll(RegExp(r'\s*[-|–—]\s*(Truyện Full|Mê Truyện|Sstruyen|Tàng Thư Viện).*$', caseSensitive: false), '')
        .replaceAll(
            chain
                ? RegExp(r'\s*[-|–—:,]?\s*(chương|chuong|chapter)\s*\d+.*$',
                    caseSensitive: false)
                : RegExp(r'$^'),
            '')
        .trim();
    final author = doc
            .querySelector('a[itemprop=author], .author a, .info a[href*="tac-gia"]')
            ?.text
            .trim() ??
        doc.querySelector('meta[name=author]')?.attributes['content']?.trim() ??
        'Sưu tầm Web';

    final links = chain
        ? [WdeChapterLink(index: 0, title: '', url: uri.toString())]
        : listed;

    return WdeScannedToc(
      sourceUrl: uri.toString(),
      title: cleanTitle.isEmpty ? uri.host : cleanTitle,
      author: author.isEmpty ? 'Sưu tầm Web' : author,
      genre: 'Truyện Web',
      chapters: links,
      chain: chain,
    );
  }

  int? _declaredCount(dom.Document doc) {
    final text = doc.body?.text ?? '';
    final m = RegExp(r'(?:số chương|tổng số chương|tổng cộng)\s*[:：]?\s*(\d{1,5})',
                caseSensitive: false)
            .firstMatch(text) ??
        RegExp(r'(\d{2,5})\s+chương(?!\p{L})', caseSensitive: false, unicode: true)
            .firstMatch(text);
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  // ------------------------------------------------------------- nội dung chương

  static final _splitSuffixes = [
    RegExp(r'[?&](?:page|trang)=(\d{1,3})$', caseSensitive: false),
    RegExp(r'(?:/|-)(?:trang|page)-?(\d{1,3})(?:\.html?)?/?$', caseSensitive: false),
    RegExp(r'(?<=(?:chuong|chapter|chap)-\d{1,5})/(\d{1,3})/?$', caseSensitive: false),
  ];

  static (String, int) _splitPage(String url) {
    final clean = _noFragment(url);
    final ext = RegExp(r'\.html?/?$', caseSensitive: false);
    for (final re in _splitSuffixes) {
      final m = re.firstMatch(clean);
      if (m == null) continue;
      final rest = clean.replaceRange(m.start, m.end, '').replaceFirst(ext, '');
      return (_norm(rest), int.parse(m.group(1)!));
    }
    return (_norm(clean.replaceFirst(ext, '')), 1);
  }

  List<String> _paragraphs(dom.Document doc) {
    for (final noisy in _select(doc,
        'script, style, iframe, noscript, nav, header, footer, .ads, .advertisement, [class^="ads"], [id^="ads"]')) {
      noisy.remove();
    }
    dom.Element? container = doc.querySelector(
      '#chapter-c, .chapter-c, .chapter-content, #chapter-content, .box-chap, #content, .reading-content, article',
    );
    if (container == null) {
      dom.Element? best;
      var bestLen = 0;
      for (final div in doc.querySelectorAll('div')) {
        // Chữ nằm trực tiếp trong khối, để không chọn nhầm khối bọc cả trang.
        var len = 0;
        for (final node in div.nodes) {
          if (node is dom.Text) len += node.text.trim().length;
          if (node is dom.Element && node.localName == 'p') {
            len += node.text.trim().length;
          }
        }
        if (len > bestLen) {
          bestLen = len;
          best = div;
        }
      }
      container = best ?? doc.body;
    }
    if (container == null) return [];
    final out = <String>[];
    if (container.querySelectorAll('p').length >= 2) {
      for (final p in container.querySelectorAll('p')) {
        final text = _sanitizeLine(p.text);
        if (text.isNotEmpty) out.add(text);
      }
    } else {
      final html = container.innerHtml
          .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'</(p|div|li|h[1-6])>', caseSensitive: false), '\n');
      final stripped = html_parser.parseFragment(html).text ?? '';
      for (final line in stripped.split('\n')) {
        final text = _sanitizeLine(line);
        if (text.isNotEmpty) out.add(text);
      }
    }
    return out;
  }

  static int _size(List<String> p) => p.fold(0, (sum, line) => sum + line.length);

  static const _nextSelectors = [
    'a[rel=next]', '#next_chap', '#next-chap', '#nextChap', 'a#btn-next',
    'a.btn-next', 'a.next-chap', 'a.next_chap', 'a.chap-next',
    'a.next-chapter', '#next_chapter', 'a[title*="Chương sau"]',
    'a[title*="Chương tiếp"]', 'a[title*="Next"]',
  ];

  static final _nextLabelRe = RegExp(
      r'^(chương\s*(sau|tiếp(\s*theo)?|kế(\s*tiếp)?)|chuong\s*(sau|tiep)|next(\s*chapter)?|tiếp\s*theo|sau|tiếp|»|→|>>)$',
      caseSensitive: false);

  /// Link "Chương sau" thật trên trang; null nếu không có.
  String? _nextChapterHref(_Page page) {
    final here = _norm(page.uri.toString());
    String? valid(dom.Element a) {
      final css = a.attributes['class'] ?? '';
      if (RegExp(r'\b(disabled|btn-disabled|is-disabled|inactive)\b')
          .hasMatch(css)) {
        return null;
      }
      final u = _abs(page.uri, a.attributes['href']);
      if (u == null || _host(u) != _host(page.uri)) return null;
      final url = u.toString();
      if (_norm(url) == here) return null;
      // Đang ở trang chương thì link sau cũng phải là chương (không quay về giới thiệu).
      if (_urlNumberRe.hasMatch(page.uri.toString()) &&
          !_urlNumberRe.hasMatch(url)) {
        return null;
      }
      return url;
    }

    for (final selector in _nextSelectors) {
      for (final a in _select(page.doc, selector)) {
        final url = valid(a);
        if (url != null) return url;
      }
    }
    for (final a in _select(page.doc, 'a[href]')) {
      final text = _label(a);
      if (text.length > 32) continue;
      var core = text.replaceAll(RegExp(r'^[\s»→>›]+|[\s»→>›]+$'), '');
      if (core.isEmpty) core = text;
      if (_nextLabelRe.hasMatch(core)) {
        final url = valid(a);
        if (url != null) return url;
      }
    }
    return null;
  }

  /// `.../chuong-5` -> `.../chuong-6`.
  static String? _guessNext(String url) {
    final matches = _urlNumberRe.allMatches(_noFragment(url)).toList();
    if (matches.isEmpty) return null;
    final m = matches.last;
    final digits = m.group(1)!;
    final next = '${int.parse(digits) + 1}'.padLeft(digits.length, '0');
    return _noFragment(url).replaceRange(m.end - digits.length, m.end, next);
  }

  /// Tên chương lấy từ tiêu đề trong trang (dùng khi không có mục lục).
  String _heading(_Page page) {
    for (final selector in const ['.chapter-title', '.chapter h2', 'h2', 'h1', 'h3']) {
      for (final e in _select(page.doc, selector)) {
        final text = _label(e);
        if (text.length <= 160 && _chapterTitleRe.hasMatch(text)) return text;
      }
    }
    return '';
  }

  String? _continuation(_Page page, String url) {
    final here = _splitPage(url);
    for (final a in _select(page.doc, 'a[href]')) {
      final u = _abs(page.uri, a.attributes['href']);
      if (u == null) continue;
      final there = _splitPage(u.toString());
      if (there.$1 == here.$1 && there.$2 == here.$2 + 1) return u.toString();
    }
    return null;
  }

  Future<WdeScrapedChapter> scrapeChapter(WdeChapterLink link) async =>
      (await scrapeChapterAndNext(link)).$1;

  /// Tải một chương (gộp các trang nếu bị chia nhỏ, dựng trang nếu cần
  /// JavaScript) và tìm link chương kế tiếp.
  Future<(WdeScrapedChapter, WdeChapterLink?)> scrapeChapterAndNext(
      WdeChapterLink link) async {
    var page = await _fetch(validateSafePublicHttpUrl(link.url));
    var url = link.url;
    // Đoán địa chỉ mà bị đẩy sang trang khác nghĩa là đã hết truyện.
    if (link.guessed && _norm(page.uri.toString()) != _norm(url)) {
      return (
        WdeScrapedChapter(index: link.index, title: '', paragraphs: const []),
        null
      );
    }
    final heading = _heading(page);
    // Tìm link trước khi lọc rác, vì nút chuyển chương hay nằm trong <nav>.
    var next = _nextChapterHref(page);
    var part = _continuation(page, url);
    final hasScript = page.doc.querySelector('script') != null;
    var paragraphs = _paragraphs(page.doc);

    if (_size(paragraphs) < 300 && hasScript) {
      final browser = _HiddenBrowser();
      try {
        final rendered = await browser.load(url);
        if (rendered != null) {
          next ??= _nextChapterHref(rendered);
          part ??= _continuation(rendered, url);
          final again = _paragraphs(rendered.doc);
          if (_size(again) > _size(paragraphs)) paragraphs = again;
        }
      } catch (_) {
      } finally {
        await browser.close();
      }
    }

    for (var i = 1; i < _maxSplitPages && part != null; i++) {
      page = await _fetch(validateSafePublicHttpUrl(part));
      url = part;
      final found = _nextChapterHref(page);
      part = _continuation(page, url);
      final more = _paragraphs(page.doc);
      if (more.isEmpty || more.every(paragraphs.contains)) break;
      paragraphs.addAll(more);
      next = found ?? next;
    }
    // Nút "sau" trỏ sang trang chia nhỏ thì không phải chương mới.
    if (next != null && _splitPage(next).$1 == _splitPage(link.url).$1) {
      next = null;
    }

    var guessed = false;
    if (next == null) {
      next = _guessNext(link.url);
      guessed = next != null;
    }
    if (link.guessed && _size(paragraphs) < 300) paragraphs = [];

    final number = _number('', link.url);
    final title = link.title.isNotEmpty
        ? link.title
        : heading.isNotEmpty
            ? heading
            : 'Chương ${number ?? link.index + 1}';
    if (paragraphs.isEmpty && !link.guessed) {
      paragraphs.add('(Trang này không trích xuất được văn bản thuần HTML — có thể trang yêu cầu JavaScript.)');
    }
    return (
      WdeScrapedChapter(
          index: link.index, title: title, paragraphs: paragraphs),
      next == null
          ? null
          : WdeChapterLink(
              index: link.index + 1, title: '', url: next, guessed: guessed)
    );
  }

  /// Trang đọc được thật, không phải trang lỗi hay trang khóa.
  static bool isReadable(WdeScrapedChapter chapter) =>
      _size(chapter.paragraphs) >= 200;

  static final _junkLineRe = RegExp(
    r'(truyenfull|metruyencv|tangthuvien|sstruyen|wikidich|đọc truyện tại|nguồn truyện|bạn đang đọc truyện tại)',
    caseSensitive: false,
  );

  String _sanitizeLine(String raw) {
    final cleaned = raw.replaceAll('\u00A0', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.length < 2) return '';
    if (cleaned.length < 110 && _junkLineRe.hasMatch(cleaned)) return '';
    return cleaned;
  }
}

class _Page {
  _Page(this.uri, String html) : doc = html_parser.parse(html);
  final Uri uri;
  final dom.Document doc;
}

/// Trang chặn truy cập tự động: không thử lại, không tìm cách lách.
class _Blocked implements Exception {
  const _Blocked(this.message);
  final String message;
  @override
  String toString() => message;
}

/// WebView ẩn cho trang chỉ hiện mục lục/nội dung sau khi chạy JavaScript.
class _HiddenBrowser {
  HeadlessInAppWebView? _view;

  static const _signature =
      "(function(){if(location.href==='about:blank')return '';"
      'window.scrollTo(0,document.body?document.body.scrollHeight:0);'
      "var a=document.querySelectorAll('a[href]');"
      "return document.readyState+'|'+a.length+'|'+(document.body?document.body.innerText.length:0);})()";

  static const _clickNext =
      "(function(){var boxes=document.querySelectorAll('.pagination,[class*=paginat],[class*=page-nav],[class*=paging]');"
      "var words=['>','»','›','sau','tiếp','trang sau','trang tiếp','next'];"
      "function off(e){return !e||e.disabled||/disabled/.test((e.className||'')+' '+((e.parentElement||{}).className||''))}"
      'for(var i=0;i<boxes.length;i++){var b=boxes[i];'
      "var t=b.querySelector('li.active + li a, li.active + li button, .active + a, .active + button, a[rel=next], [aria-label=Next]');"
      'if(!off(t)){t.click();return true}'
      "var all=b.querySelectorAll('a,button');for(var j=0;j<all.length;j++){"
      "var label=(all[j].textContent||'').trim().toLowerCase();"
      'if(words.indexOf(label)>=0&&!off(all[j])){all[j].click();return true}}}'
      'return false})()';

  InAppWebViewController? get _web => _view?.webViewController;

  Future<_Page?> load(String url) async {
    if (_view == null) {
      _view = HeadlessInAppWebView(
        initialSize: const Size(393, 850),
        initialUrlRequest: URLRequest(url: WebUri(url)),
        initialSettings: InAppWebViewSettings(blockNetworkImage: true),
      );
      await _view!.run();
    } else {
      await _web?.loadUrl(urlRequest: URLRequest(url: WebUri('about:blank')));
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await _web?.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
    }
    await _waitStable();
    return _snapshot(url);
  }

  /// Bấm nút sang trang của mục lục phân trang bằng script.
  Future<_Page?> clickNextPage() async {
    final url = (await _web?.getUrl())?.toString() ?? '';
    if (await _web?.evaluateJavascript(source: _clickNext) != true) return null;
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await _waitStable();
    return _snapshot(url);
  }

  /// Đợi số link và lượng chữ không đổi nữa (tối đa ~20 giây).
  Future<void> _waitStable() async {
    var last = '';
    var same = 0;
    for (var round = 0; round < 40; round++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final now = '${await _web?.evaluateJavascript(source: _signature) ?? ''}';
      same = now.isNotEmpty && now == last ? same + 1 : 0;
      last = now;
      if (round >= 5 && same >= 3) return;
    }
  }

  Future<_Page?> _snapshot(String url) async {
    final html = await _web?.evaluateJavascript(
        source: 'document.documentElement.outerHTML');
    if (html is! String || html.isEmpty) return null;
    final now = (await _web?.getUrl())?.toString() ?? url;
    final uri = Uri.tryParse(now.startsWith('http') ? now : url);
    return uri == null ? null : _Page(uri, html);
  }

  Future<void> close() async {
    await _view?.dispose();
    _view = null;
  }
}
