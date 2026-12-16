/// Thư viện cộng đồng đặt trên Internet Archive (archive.org): tìm theo tag
/// (subject) chung, tải về và đăng sách lên bằng khóa S3 của người dùng.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tag chung, luôn gắn khi đăng và luôn có trong ô tìm kiếm.
const String kCommunityTag = 'ThuvienbooknewVN';

const List<String> kCommunityGenres = [
  'Tiên hiệp',
  'Sách kỹ năng',
  'Sách lịch sử',
  'Sách tâm lý học',
  'Sách văn học',
  'Sách chữa lành',
  'Truyện trinh thám',
  'Truyện tranh',
  'Tình cảm',
  'Khoa học huyền huyễn',
  'Khám phá',
  'Đạo',
  'Phiêu lưu',
  'Kinh dị',
];

enum CommunitySort {
  newest('Mới nhất', 'addeddate desc'),
  downloads('Tải nhiều nhất', 'downloads desc'),
  title('Tên A → Z', 'titleSorter asc');

  const CommunitySort(this.label, this.query);
  final String label;
  final String query;
}

class CommunityBook {
  const CommunityBook({
    required this.id,
    required this.title,
    required this.genres,
    required this.downloads,
  });

  final String id;
  final String title;
  final List<String> genres;
  final int downloads;
}

class ArchiveException implements Exception {
  ArchiveException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ArchiveKeys {
  const ArchiveKeys(this.access, this.secret);
  final String access;
  final String secret;
}

class ArchiveOrg {
  ArchiveOrg._();

  static const _hiddenKey = 'booknew_community_hidden_v1';

  /// Sách người dùng đã báo cáo: ẩn trên máy này.
  static Future<Set<String>> hiddenIds() async =>
      ((await SharedPreferences.getInstance()).getStringList(_hiddenKey) ??
              const [])
          .toSet();

  static Future<void> hide(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = (prefs.getStringList(_hiddenKey) ?? const []).toSet()..add(id);
    await prefs.setStringList(_hiddenKey, ids.toList());
  }

  /// Trang sách trên archive.org (có nút báo cáo/gắn cờ chính thức).
  static String pageUrl(String id) => 'https://archive.org/details/$id';

  static const _prefsKey = 'booknew_archive_keys_v1';
  static const _timeout = Duration(seconds: 30);

  static const _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  /// Khóa đã lưu trong kho khóa mã hóa của hệ điều hành (chỉ khóa S3, không
  /// lưu mật khẩu). Bản cũ lưu chữ thường thì chuyển sang kho mã hóa rồi xóa.
  static Future<ArchiveKeys?> savedKeys() async {
    String? raw;
    try {
      raw = await _secure.read(key: _prefsKey);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    if (raw == null) {
      final old = prefs.getString(_prefsKey);
      if (old != null) {
        try {
          await _secure.write(key: _prefsKey, value: old);
          await prefs.remove(_prefsKey);
          raw = old;
        } catch (_) {
          raw = old;
        }
      }
    }
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return ArchiveKeys(j['a'] as String, j['s'] as String);
    } catch (_) {
      return null;
    }
  }

  static Future<void> signOut() async {
    try {
      await _secure.delete(key: _prefsKey);
    } catch (_) {}
    await (await SharedPreferences.getInstance()).remove(_prefsKey);
  }

  /// Đăng nhập archive.org bằng email + mật khẩu để lấy khóa S3; mật khẩu
  /// không được lưu lại.
  static Future<ArchiveKeys> signIn(String email, String password) async {
    final http.Response res;
    try {
      res = await http
          .post(
            Uri.parse('https://archive.org/services/xauthn/?op=authenticate'),
            body: {'email': email.trim(), 'password': password},
          )
          .timeout(_timeout);
    } catch (_) {
      throw ArchiveException('Không kết nối được archive.org, kiểm tra mạng.');
    }
    Map<String, dynamic> j;
    try {
      j = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw ArchiveException('archive.org trả về dữ liệu lạ, thử lại sau.');
    }
    if (j['success'] != true) {
      final values = j['values'];
      final reason = values is Map ? values['reason'] : null;
      throw ArchiveException(
          reason == 'account_not_found' || reason == 'account_bad_password'
              ? 'Sai email hoặc mật khẩu archive.org.'
              : 'Đăng nhập archive.org không thành công.');
    }
    final s3 = (j['values'] as Map)['s3'] as Map?;
    final access = s3?['access'] as String?;
    final secret = s3?['secret'] as String?;
    if (access == null || secret == null) {
      throw ArchiveException(
          'Tài khoản này chưa có khóa tải lên. Hãy xác nhận email archive.org.');
    }
    final keys = ArchiveKeys(access, secret);
    try {
      await _secure.write(
          key: _prefsKey, value: jsonEncode({'a': access, 's': secret}));
    } catch (_) {
      throw ArchiveException('Không lưu được khóa vào kho bảo mật của máy.');
    }
    return keys;
  }

  static String _escape(String s) =>
      s.replaceAll('\\', ' ').replaceAll('"', ' ').trim();

  /// Tìm trong tag chung; [genre] và [text] là tùy chọn.
  static Future<List<CommunityBook>> search({
    String text = '',
    String? genre,
    CommunitySort sort = CommunitySort.newest,
    int page = 1,
    int rows = 10,
  }) async {
    final q = StringBuffer('subject:"$kCommunityTag"');
    if (genre != null && genre.isNotEmpty) {
      q.write(' AND subject:"${_escape(genre)}"');
    }
    final words = _escape(text)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    for (final w in words) {
      q.write(' AND title:($w*)');
    }
    final uri = Uri.https('archive.org', '/advancedsearch.php', {
      'q': q.toString(),
      'fl[]': ['identifier', 'title', 'subject', 'downloads'],
      'sort[]': sort.query,
      'rows': '$rows',
      'page': '$page',
      'output': 'json',
    });
    final http.Response res;
    try {
      res = await http.get(uri).timeout(_timeout);
    } catch (_) {
      throw ArchiveException('Không kết nối được archive.org, kiểm tra mạng.');
    }
    if (res.statusCode != 200) {
      throw ArchiveException('archive.org đang bận (${res.statusCode}).');
    }
    final docs = ((jsonDecode(utf8.decode(res.bodyBytes))
            as Map<String, dynamic>)['response']?['docs'] as List?) ??
        const [];
    return [
      for (final d in docs)
        CommunityBook(
          id: d['identifier'] as String,
          title: _first(d['title']) ?? d['identifier'] as String,
          genres: [
            for (final s in _list(d['subject']))
              if (s != kCommunityTag && kCommunityGenres.contains(s)) s,
          ],
          downloads: (d['downloads'] as num?)?.toInt() ?? 0,
        ),
    ];
  }

  static String? _first(Object? v) =>
      v is List ? (v.isEmpty ? null : '${v.first}') : v as String?;

  static List<String> _list(Object? v) => v == null
      ? const []
      : v is List
          ? [for (final e in v) '$e']
          : ['$v'];

  /// Tải tệp sách (EPUB ưu tiên) về thư mục tạm, trả đường dẫn.
  static Future<File> download(CommunityBook book,
      {void Function(double)? onProgress}) async {
    final http.Response meta;
    try {
      meta = await http
          .get(Uri.parse('https://archive.org/metadata/${book.id}'))
          .timeout(_timeout);
    } catch (_) {
      throw ArchiveException('Không kết nối được archive.org, kiểm tra mạng.');
    }
    final files = ((jsonDecode(utf8.decode(meta.bodyBytes))
            as Map<String, dynamic>)['files'] as List?) ??
        const [];
    String? pick(bool Function(String) test) {
      for (final f in files) {
        final name = f['name'] as String? ?? '';
        if (f['source'] == 'original' && test(name.toLowerCase())) return name;
      }
      return null;
    }

    final name = pick((n) => n.endsWith('.epub')) ??
        pick((n) =>
            n.endsWith('.pdf') ||
            n.endsWith('.txt') ||
            n.endsWith('.cbz') ||
            n.endsWith('.mobi') ||
            n.endsWith('.azw3') ||
            n.endsWith('.fb2'));
    if (name == null) throw ArchiveException('Không tìm thấy tệp sách.');
    final url = Uri.parse(
        'https://archive.org/download/${book.id}/${Uri.encodeComponent(name)}');
    final req = http.Request('GET', url);
    final client = http.Client();
    try {
      final res = await client.send(req).timeout(_timeout);
      if (res.statusCode != 200) {
        throw ArchiveException('Tải sách lỗi (${res.statusCode}).');
      }
      final dir = await getTemporaryDirectory();
      final ext = name.contains('.') ? name.substring(name.lastIndexOf('.')) : '';
      final out = File('${dir.path}/community_${book.id}$ext');
      final sink = out.openWrite();
      var got = 0;
      final total = res.contentLength ?? 0;
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress?.call(got / total);
      }
      await sink.close();
      return out;
    } on ArchiveException {
      rethrow;
    } catch (_) {
      throw ArchiveException('Tải sách bị gián đoạn, thử lại.');
    } finally {
      client.close();
    }
  }

  static String _slug(String s) {
    final ascii = s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return ascii.length > 30 ? ascii.substring(0, 30) : ascii;
  }

  /// Đăng sách lên archive.org với tag chung + các thể loại đã chọn.
  static Future<String> upload({
    required ArchiveKeys keys,
    required File file,
    required String title,
    required List<String> genres,
  }) async {
    final ext = file.path.contains('.')
        ? file.path.substring(file.path.lastIndexOf('.')).toLowerCase()
        : '.epub';
    final stamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final id = 'booknew-${_slug(title).isEmpty ? 'sach' : _slug(title)}-$stamp';
    // Tiêu đề tiếng Việt có dấu: archive.org nhận dạng uri(...) trong header.
    String meta(String v) => 'uri(${Uri.encodeComponent(v)})';
    final headers = <String, String>{
      'authorization': 'LOW ${keys.access}:${keys.secret}',
      'x-archive-auto-make-bucket': '1',
      'x-archive-queue-derive': '0',
      'x-archive-meta-mediatype': 'texts',
      'x-archive-meta01-collection': 'opensource',
      'x-archive-meta-title': meta(title),
      'x-archive-meta-language': 'vie',
      'x-archive-meta-description': meta('Đăng từ ứng dụng Booknew'),
      'x-archive-meta01-subject': kCommunityTag,
      for (var i = 0; i < genres.length; i++)
        'x-archive-meta${(i + 2).toString().padLeft(2, '0')}-subject':
            meta(genres[i]),
      'content-type': 'application/octet-stream',
    };
    final http.Response res;
    try {
      res = await http
          .put(Uri.parse('https://s3.us.archive.org/$id/book$ext'),
              headers: headers, body: await file.readAsBytes())
          .timeout(const Duration(minutes: 10));
    } catch (_) {
      throw ArchiveException('Tải lên bị gián đoạn, kiểm tra mạng rồi thử lại.');
    }
    if (res.statusCode == 403) {
      throw ArchiveException(
          'archive.org từ chối khóa. Hãy đăng nhập lại archive.org.');
    }
    if (res.statusCode >= 300) {
      throw ArchiveException('Đăng sách lỗi (${res.statusCode}).');
    }
    return id;
  }
}
