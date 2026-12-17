import 'dart:async';

import 'package:http/http.dart' as http;

import '../../wde/data/wde_html_scraper.dart';
import '../state/ext_store.dart';

/// Quét thử từng nguồn đã cài bằng cách đọc thật:
/// danh sách truyện -> mục lục -> chương đầu.
class ExtHealth {
  ExtHealth(this.store);

  final ExtStore store;

  static const _agent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36';

  /// Kiểm tra máy còn mạng, để mất mạng không làm mọi nguồn bị đánh dấu đỏ.
  Future<bool> online() async {
    try {
      await http
          .head(Uri.parse(ExtStore.instance.repos.isEmpty
              ? 'https://github.com'
              : ExtStore.instance.repos.first.url))
          .timeout(const Duration(seconds: 10));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Trả về null nếu nguồn dùng được, ngược lại là lý do lỗi.
  Future<String?> check(ExtInfo ext, bool Function() stop) async {
    final List<ExtItem> items;
    try {
      items = await _sample(ext);
    } catch (e) {
      return await _siteProblem(ext) ?? 'Không tải được danh sách: $e';
    }
    if (items.isEmpty) {
      return await _siteProblem(ext) ?? 'Không tải được truyện nào';
    }

    // Một truyện đầu có thể là thông báo hoặc bị khóa nên thử thêm truyện nữa.
    Object? failure;
    for (final item in items.take(2)) {
      if (stop()) return null;
      try {
        var found = false;
        final chapters = await store.toc(ext, item,
            onPage: (_, __, count) => found = count > 0,
            stop: () => found || stop());
        if (chapters.isEmpty) throw const ExtError('Không lấy được mục lục');
        if (ext.isComic) {
          final images = await store.chapterImages(ext, chapters.first);
          final problem =
              await _linkProblem(images.first, referer: ext.source);
          if (problem != null) throw ExtError('Ảnh không tải được ($problem)');
        } else {
          await store.chapterText(ext, chapters.first);
        }
        return null;
      } catch (e) {
        failure = e;
      }
    }
    return 'Không đọc được chương: $failure';
  }

  Future<List<ExtItem>> _sample(ExtInfo ext) async {
    Object? failure;
    for (final key in const ['home', 'genre']) {
      if (ext.scripts[key] == null) continue;
      try {
        for (final tab in (await store.tabs(ext, key)).take(2)) {
          final page = await store.list(ext, tab, '');
          if (page.items.isNotEmpty) return page.items;
        }
      } catch (e) {
        failure = e;
      }
    }
    if (ext.scripts['search'] != null) {
      final page = await store.search(ext, 'a', '');
      if (page.items.isNotEmpty) return page.items;
    }
    if (failure != null) throw failure;
    return const [];
  }

  /// Lỗi ở chính trang web của nguồn (HTTP, mất kết nối), nếu có.
  Future<String?> _siteProblem(ExtInfo ext) async {
    final custom = ext.userConfig['DOMAIN'] ??
        '${(ext.config['DOMAIN'] as Map?)?['default'] ?? ''}';
    final site = custom.isNotEmpty ? custom : ext.source;
    if (site.startsWith('http://')) {
      return 'Trang dùng http:// (không bảo mật), app đang chặn';
    }
    final problem = await _linkProblem(site);
    return problem == null ? null : 'Trang nguồn lỗi: $problem';
  }

  Future<String?> _linkProblem(String url, {String referer = ''}) async {
    try {
      final res = await http.get(
          WdeHtmlScraper.validateSafePublicHttpUrl(url),
          headers: {
            'User-Agent': _agent,
            if (referer.isNotEmpty) 'Referer': '$referer/',
          }).timeout(const Duration(seconds: 20));
      return res.statusCode >= 400 ? 'HTTP ${res.statusCode}' : null;
    } on TimeoutException {
      return 'quá 20 giây không phản hồi';
    } catch (_) {
      return 'không kết nối được';
    }
  }
}
