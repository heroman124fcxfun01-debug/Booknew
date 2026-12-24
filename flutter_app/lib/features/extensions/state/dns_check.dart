import 'dart:async';
import 'dart:convert';
import 'dart:io';

class _DnsAnswer {
  const _DnsAnswer(this.status, this.ips);

  /// Mã DNS: 0 bình thường, 3 tên miền không tồn tại.
  final int status;
  final List<String> ips;
}

/// Khi máy báo "Failed host lookup" (không tìm được địa chỉ máy chủ), hỏi thẳng
/// DNS công cộng của Cloudflare và Google qua HTTPS (gọi bằng địa chỉ số nên
/// không cần DNS của mạng) để biết: tên miền còn tồn tại không, hay chỉ DNS của
/// mạng đang chặn/lỗi.
class DnsCheck {
  DnsCheck._();

  static Future<_DnsAnswer?> _ask(String server, String path, String host) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await client
          .getUrl(Uri.parse('https://$server$path?name=$host&type=A'))
          .timeout(const Duration(seconds: 8));
      req.headers.set('accept', 'application/dns-json');
      final res = await req.close().timeout(const Duration(seconds: 8));
      final body = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      final j = jsonDecode(body);
      if (j is! Map) return null;
      final status = (j['Status'] as num?)?.toInt() ?? -1;
      final answers = j['Answer'];
      final ips = <String>[
        if (answers is List)
          for (final a in answers)
            if (a is Map && a['type'] == 1) '${a['data']}',
      ];
      return _DnsAnswer(status, ips);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Hỏi cả hai máy chủ DNS, trả về địa chỉ tìm được (rỗng nếu không có) và
  /// cho biết có ít nhất một máy chủ trả lời được hay không.
  static Future<({bool answered, List<String> ips})> _lookup(String host) async {
    final r = await Future.wait([
      _ask('1.1.1.1', '/dns-query', host),
      _ask('8.8.8.8', '/resolve', host),
    ]);
    final ok = r.whereType<_DnsAnswer>().toList();
    final ips = <String>{for (final a in ok) ...a.ips}.toList();
    return (answered: ok.isNotEmpty, ips: ips);
  }

  static String _root(String host) {
    final parts = host.split('.');
    return parts.length > 2 ? parts.sublist(parts.length - 2).join('.') : host;
  }

  /// Câu giải thích bằng tiếng Việt vì sao không tìm được [host].
  static Future<String> explain(String host) async {
    final main = await _lookup(host);
    if (!main.answered) {
      return 'Không hỏi được DNS công cộng (1.1.1.1, 8.8.8.8) nên chưa biết '
          'lý do. Kiểm tra mạng rồi thử lại.';
    }
    if (main.ips.isNotEmpty) {
      return 'Tên miền này vẫn còn (DNS công cộng trả về ${main.ips.first}) '
          'nhưng DNS của mạng bạn không tìm ra, thường do nhà mạng chặn. '
          'Thử: Cài đặt > Kết nối > Cài đặt kết nối khác > DNS riêng tư > '
          'nhập dns.google, hoặc đổi sang 4G/VPN rồi nghe lại.';
    }
    final root = _root(host);
    var rootNote = '';
    if (root != host) {
      final r = await _lookup(root);
      if (r.answered && r.ips.isNotEmpty) {
        rootNote = ' Trang chính $root vẫn chạy, chỉ riêng máy chủ con này mất.';
      }
    }
    return 'Tên miền này không còn tồn tại theo DNS công cộng '
        '(Cloudflare, Google): máy chủ âm thanh đã ngừng hoặc đổi tên, không '
        'phải lỗi mạng của bạn.$rootNote';
  }
}
