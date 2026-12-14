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

  Future<String> _fetchHtml(Uri uri) async {
    final client = http.Client();
    try {
      final req = http.Request('GET', uri)
        ..headers['User-Agent'] = _userAgent
        ..headers['Accept'] = 'text/html,application/xhtml+xml;q=0.9,*/*;q=0.8'
        ..headers['Accept-Language'] = 'vi-VN,vi;q=0.9,en-US;q=0.8';
      final streamed = await client.send(req).timeout(_timeout);
      if (streamed.statusCode < 200 || streamed.statusCode >= 400) {
        throw Exception('Máy chủ phản hồi mã lỗi HTTP ${streamed.statusCode}');
      }
      final bytes = <int>[];
      await for (final chunk in streamed.stream.timeout(_timeout)) {
        bytes.addAll(chunk);
        if (bytes.length > _maxBytes) {
          throw Exception('Trang HTML vượt quá giới hạn an toàn 5 MB.');
        }
      }
      return String.fromCharCodes(bytes);
    } finally {
      client.close();
    }
  }

  /// Scans a web novel TOC page (or single chapter page) to detect metadata & chapter links.
  Future<WdeScannedToc> scanToc(String rawUrl) async {
    final uri = validateSafePublicHttpUrl(rawUrl);
    final html = await _fetchHtml(uri);
    final doc = html_parser.parse(html);

    // Strip unsafe / non-content tags
    for (final tag in doc.querySelectorAll('script, style, iframe, noscript')) {
      tag.remove();
    }

    // 1. Extract book title
    final rawTitle = doc.querySelector('h1.title, h1[itemprop=name], h1')?.text.trim() ??
        doc.querySelector('meta[property="og:title"]')?.attributes['content']?.trim() ??
        doc.querySelector('title')?.text.trim() ??
        uri.host;
    final cleanTitle = rawTitle
        .replaceAll(RegExp(r'\s*[-|–—]\s*(Truyện Full|Mê Truyện|Sstruyen|Tàng Thư Viện).*$', caseSensitive: false), '')
        .trim();

    // 2. Extract author
    final author = doc
            .querySelector('a[itemprop=author], .author a, .info a[href*="tac-gia"], meta[name=author]')
            ?.text
            .trim() ??
        doc.querySelector('meta[name=author]')?.attributes['content']?.trim() ??
        'Sưu tầm Web';

    // 3. Extract chapter links from common TOC containers or pattern matching
    final links = <WdeChapterLink>[];
    final seenUrls = <String>{};

    final tocAnchors = doc.querySelectorAll(
      '#list-chapter a[href], .list-chapter a[href], .chapter-list a[href], ul.chapters a[href], .l-chapters a[href]',
    );
    final candidateAnchors =
        tocAnchors.isNotEmpty ? tocAnchors : doc.querySelectorAll('a[href]');

    final chapterPattern = RegExp(
      r'(chương|chuong|chapter|hồi|quyển|tập)\s*\d+|/chuong-\d+|/chapter-\d+',
      caseSensitive: false,
    );

    for (final a in candidateAnchors) {
      final href = (a.attributes['href'] ?? '').trim();
      final label = a.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (href.isEmpty || label.isEmpty) continue;
      if (href.startsWith('#') ||
          href.toLowerCase().startsWith('javascript:') ||
          href.toLowerCase().startsWith('mailto:')) {
        continue;
      }

      if (tocAnchors.isEmpty &&
          !chapterPattern.hasMatch(label) &&
          !chapterPattern.hasMatch(href)) {
        continue;
      }

      final resolved = uri.resolve(href);
      if (resolved.scheme != 'http' && resolved.scheme != 'https') continue;
      if (resolved.host.toLowerCase() != uri.host.toLowerCase()) continue;

      final fullUrl = resolved.toString();
      if (seenUrls.add(fullUrl)) {
        links.add(WdeChapterLink(
          index: links.length,
          title: label.length > 100 ? '${label.substring(0, 100)}…' : label,
          url: fullUrl,
        ));
      }
      if (links.length >= 2000) break;
    }

    // Fallback: if user pasted a direct chapter/article page with no TOC links,
    // treat the pasted URL itself as a single-chapter document.
    if (links.isEmpty) {
      links.add(WdeChapterLink(
        index: 0,
        title: cleanTitle.isEmpty ? 'Chương 1' : cleanTitle,
        url: uri.toString(),
      ));
    }

    return WdeScannedToc(
      sourceUrl: uri.toString(),
      title: cleanTitle.isEmpty ? uri.host : cleanTitle,
      author: author.isEmpty ? 'Sưu tầm Web' : author,
      genre: 'Truyện Web',
      chapters: links,
    );
  }

  /// Fetches and extracts clean paragraphs from a single chapter URL.
  Future<WdeScrapedChapter> scrapeChapter(WdeChapterLink link) async {
    final uri = validateSafePublicHttpUrl(link.url);
    final html = await _fetchHtml(uri);
    final doc = html_parser.parse(html);

    for (final noisy in doc.querySelectorAll(
      'script, style, iframe, noscript, nav, header, footer, .ads, .advertisement, [class*="ads"], [id*="ads"]',
    )) {
      noisy.remove();
    }

    // Locate main chapter text node
    dom.Element? container = doc.querySelector(
      '#chapter-c, .chapter-c, .chapter-content, #chapter-content, #content, .reading-content, article',
    );

    if (container == null) {
      // Heuristic: pick the <div> with the longest cleaned text content
      dom.Element? best;
      int bestLen = 0;
      for (final div in doc.querySelectorAll('div')) {
        final len = div.text.trim().length;
        if (len > bestLen) {
          bestLen = len;
          best = div;
        }
      }
      container = best ?? doc.body;
    }

    final paragraphs = <String>[];
    if (container != null) {
      final pNodes = container.querySelectorAll('p');
      if (pNodes.length >= 2) {
        for (final p in pNodes) {
          final text = _sanitizeLine(p.text);
          if (text.isNotEmpty) paragraphs.add(text);
        }
      } else {
        // Handle <br>-delimited novel bodies
        final rawHtml = container.innerHtml
            .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
            .replaceAll(RegExp(r'</(p|div|li|h[1-6])>', caseSensitive: false), '\n');
        final stripped = html_parser.parseFragment(rawHtml).text ?? '';
        for (final line in stripped.split('\n')) {
          final text = _sanitizeLine(line);
          if (text.isNotEmpty) paragraphs.add(text);
        }
      }
    }

    if (paragraphs.isEmpty) {
      paragraphs.add('(Trang này không trích xuất được văn bản thuần HTML — có thể trang yêu cầu JavaScript.)');
    }

    return WdeScrapedChapter(
      index: link.index,
      title: link.title,
      paragraphs: paragraphs,
    );
  }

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
