import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../state/ext_store.dart';

/// Nguồn có sẵn trong app: tìm và nghe âm thanh YouTube trực tiếp trên máy
/// (không qua máy chủ trung gian). Trả dữ liệu cùng dạng với macro để dùng
/// chung giao diện Kho mở rộng.
class ExtYoutube {
  ExtYoutube._();
  static final ExtYoutube instance = ExtYoutube._();

  static const id = 'builtin_youtube';

  /// Mã video 11 ký tự từ link hoặc mã.
  static String videoId(String urlOrId) => VideoId(urlOrId).value;

  static ExtInfo info() => ExtInfo(
        id: id,
        name: 'YouTube (nghe)',
        author: 'Booknew',
        version: 1,
        source: 'https://www.youtube.com',
        icon: '',
        type: 'audio',
        locale: 'vi_VN',
        nsfw: false,
        zipUrl: '',
        scripts: const {
          'home': 'home',
          'search': 'search',
          'detail': 'detail',
          'toc': 'toc',
          'chap': 'chap',
        },
      );

  final YoutubeExplode _yt = YoutubeExplode(httpClient: _ProbeClient());
  final Map<String, SearchList> _lists = {};

  Future<Map<String, dynamic>> run(String script, List<String> args) async {
    try {
      switch (script) {
        case 'home':
          return _ok([
            for (final (t, q) in const [
              ('Sách nói', 'sách nói'),
              ('Truyện audio', 'truyện audio full'),
              ('Truyện ngắn', 'truyện ngắn sách nói'),
              ('Podcast', 'podcast tiếng việt'),
            ])
              {'title': t, 'input': q, 'script': 'search'},
          ]);
        case 'search':
          return await _search(args.isNotEmpty ? args[0] : '',
              args.length > 1 ? args[1] : '');
        case 'detail':
          return _ok(await _detail(args[0]));
        case 'toc':
          return _ok(await _toc(args[0]));
        case 'chap':
          return _ok(await _audio(args[0]));
      }
      return {'code': 1, 'data': 'Nguồn YouTube không có chức năng "$script".'};
    } catch (e) {
      return {'code': 1, 'data': 'YouTube: $e'};
    }
  }

  Map<String, dynamic> _ok(Object data, [String next = '']) =>
      {'code': 0, 'data': data, 'data2': next};

  Future<Map<String, dynamic>> _search(String key, String page) async {
    SearchList? list;
    var q = key;
    if (page.startsWith('yt:')) {
      q = page.substring(3);
      list = await _lists[q]?.nextPage();
    } else {
      list = await _yt.search.searchContent(key);
    }
    if (list == null) return _ok(const []);
    _lists[q] = list;
    final items = <Map<String, dynamic>>[];
    for (final r in list) {
      if (r is SearchVideo) {
        final vid = r.id.value;
        items.add({
          'name': r.title,
          'link': 'https://www.youtube.com/watch?v=$vid',
          'cover': 'https://i.ytimg.com/vi/$vid/hqdefault.jpg',
          'description': [r.author, _fmt(r.duration)]
              .where((s) => s.isNotEmpty)
              .join(' · '),
        });
      } else if (r is SearchPlaylist) {
        items.add({
          'name': r.title,
          'link': 'https://www.youtube.com/playlist?list=${r.id.value}',
          'cover': r.thumbnails.isEmpty ? '' : r.thumbnails.first.url.toString(),
          'description': 'Danh sách phát · ${r.videoCount} video',
        });
      }
    }
    return _ok(items, 'yt:$q');
  }

  // --------------------------------------------- tìm playlist chứa một video

  /// Tên bộ truyện đoán từ tên video: bỏ phần trong ngoặc, số tập và các số.
  /// Trả từng khúc tên (cắt ở `|` và gạch ngang), khúc đầu thường là tên truyện.
  static List<String> seriesParts(String title) {
    var t = title.replaceAll(RegExp(r'[\[\(【][^\]\)】]*[\]\)】]'), ' | ');
    t = t.replaceAll(
        RegExp(
            r'(tập|phần|chương|hồi|kỳ|quyển|số|episode|ep|part)\s*[.:#-]?\s*\d+(\s*[-–~]\s*\d+)?',
            caseSensitive: false,
            unicode: true),
        ' | ');
    t = t.replaceAll(RegExp(r'#?\d+(\s*[-–~/]\s*\d+)*'), ' ');
    final edge = RegExp(r'^[\s.,;_–—-]+|[\s.,;_–—-]+$');
    final letter = RegExp(r'\p{L}', unicode: true);
    return [
      for (final s in t.split(RegExp(r'\s*[|•:]\s*|\s+[-–—]\s+')))
        if (letter.hasMatch(s))
          s.replaceAll(RegExp(r'\s+'), ' ').replaceAll(edge, ''),
    ];
  }

  static Set<String> _words(String s) => s
      .toLowerCase()
      .split(RegExp(r'[\s.,!?;:"“”|()\[\]-]+'))
      .where((w) => w.length > 1)
      .toSet();

  /// Tìm các danh sách phát có chứa video [url]. YouTube không cho biết sẵn video
  /// thuộc playlist nào, nên tìm theo tên bộ truyện và link trong phần mô tả rồi
  /// mở từng danh sách ra kiểm tra. Mỗi kết quả: `name`, `link`, `count`,
  /// `index` (vị trí video trong danh sách, -1 nếu chỉ là tên giống).
  Future<List<Map<String, dynamic>>> findPlaylists(
      String url, String title, String author) async {
    final vid = videoId(url);
    var name = title;
    var channel = author;
    final found = <String, String>{}; // mã playlist -> tên
    try {
      final v = await _yt.videos
          .get(VideoId(vid))
          .timeout(const Duration(seconds: 15));
      name = v.title;
      channel = v.author;
      for (final m in RegExp(r'[?&]list=((?:PL|OL|FL)[\w-]{10,})')
          .allMatches(v.description)
          .take(3)) {
        found[m.group(1)!] = '';
      }
    } catch (_) {
      // Không lấy được mô tả thì vẫn tìm theo tên.
    }
    final parts = seriesParts(name);
    final series = parts.isEmpty ? name : parts.first;
    final queries = <String>{
      '$series $channel'.trim(),
      series,
      if (parts.length > 1) parts.take(3).join(' '),
    };
    for (final q in queries) {
      try {
        final list = await _yt.search
            .searchContent(q, filter: TypeFilters.playlist)
            .timeout(const Duration(seconds: 15));
        for (final r in list.whereType<SearchPlaylist>().take(6)) {
          final old = found[r.id.value];
          if (old == null || old.isEmpty) found[r.id.value] = r.title;
        }
      } catch (_) {
        // Một lần tìm lỗi thì bỏ qua, còn lần khác.
      }
      if (found.length >= 10) break;
    }
    final want = _words(series);
    final checked = await Future.wait([
      for (final e in found.entries.take(10))
        () async {
          try {
            final link = 'https://www.youtube.com/playlist?list=${e.key}';
            final toc = await _playlistToc(link)
                .timeout(const Duration(seconds: 40));
            final index = toc.indexWhere((c) => '${c['url']}'.endsWith(vid));
            var label = e.value;
            if (label.isEmpty) {
              label = '${(await _detail(link))['name'] ?? 'Danh sách phát'}';
            }
            final same = want.isNotEmpty &&
                _words(label).intersection(want).length >= want.length * 0.6;
            if (index < 0 && !same) return null;
            return <String, dynamic>{
              'name': label,
              'link': link,
              'count': toc.length,
              'index': index,
            };
          } catch (_) {
            return null;
          }
        }(),
    ]);
    final out = checked.whereType<Map<String, dynamic>>().toList();
    // Chắc chắn chứa video thì xếp trước, rồi tới danh sách dài hơn.
    out.sort((a, b) {
      final ha = (a['index'] as int) >= 0 ? 0 : 1;
      final hb = (b['index'] as int) >= 0 ? 0 : 1;
      if (ha != hb) return ha - hb;
      return (b['count'] as int) - (a['count'] as int);
    });
    return out;
  }

  Future<Map<String, dynamic>> _detail(String url) async {
    // Thiếu thông tin phụ (tên, ảnh, mô tả) không được làm hỏng cả mục lục:
    // lỗi thì trả bản tối thiểu, app giữ tên và ảnh từ kết quả tìm kiếm.
    final base = <String, dynamic>{'url': url, 'type': 'audio'};
    try {
      if (url.contains('/playlist')) {
        final p = await _yt.playlists
            .get(PlaylistId(url))
            .timeout(const Duration(seconds: 20));
        return {
          ...base,
          'name': p.title,
          'author': p.author,
          'cover': p.thumbnails.highResUrl,
          'description': p.description,
        };
      }
      final v = await _yt.videos
          .get(VideoId(url))
          .timeout(const Duration(seconds: 20));
      return {
        ...base,
        'name': v.title,
        'author': v.author,
        'cover': v.thumbnails.highResUrl,
        'description': v.description,
      };
    } catch (_) {
      return base;
    }
  }

  Future<List<Map<String, dynamic>>> _toc(String url) async {
    if (url.contains('/playlist')) return _playlistToc(url);
    var name = 'Phát video';
    var dur = '';
    try {
      final v = await _yt.videos
          .get(VideoId(url))
          .timeout(const Duration(seconds: 20));
      name = v.title;
      dur = _fmt(v.duration);
    } catch (_) {
      // Không lấy được tên thì vẫn cho phát: trình phát YouTube tự xử lý.
    }
    return [
      {'name': name, 'url': url, 'description': dur},
    ];
  }

  // ------------------------------------------------------------- playlist

  /// Danh sách video của playlist. Từ tháng 6/2026 YouTube đổi cách trả dữ liệu
  /// playlist nên thư viện có thể trả rỗng mà không báo lỗi: khi đó tự đọc trang
  /// playlist của YouTube (hiểu cả kiểu cũ lẫn kiểu mới).
  Future<List<Map<String, dynamic>>> _playlistToc(String url) async {
    var libWhy = '';
    try {
      final vids = await _yt.playlists
          .getVideos(PlaylistId(url))
          .take(500)
          .toList()
          .timeout(const Duration(seconds: 30));
      if (vids.isNotEmpty) {
        return [
          for (final v in vids)
            {
              'name': v.title,
              'url': 'https://www.youtube.com/watch?v=${v.id.value}',
              'description': _fmt(v.duration),
            },
        ];
      }
      libWhy = 'trả rỗng';
    } catch (e) {
      libWhy = _short(e);
    }
    try {
      final list = await _playlistFromWeb(url);
      if (list.isNotEmpty) return list;
      throw 'không thấy video nào';
    } catch (e) {
      throw 'Không lấy được danh sách video của playlist '
          '(thư viện: $libWhy; đọc trang: ${_short(e)}).';
    }
  }

  static const _webUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';
  static const _webKey = 'AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8';
  static const _webVer = '2.20260601.00.00';
  static const _webHeaders = <String, String>{
    'User-Agent': _webUa,
    'Accept-Language': 'vi-VN,vi;q=0.9,en;q=0.8',
    // Bỏ qua trang "đồng ý cookie" của YouTube (khu vực châu Âu).
    'Cookie': 'SOCS=CAI; CONSENT=YES+1',
  };

  /// Đọc playlist thẳng từ YouTube: trang web trước, không được thì gọi dữ liệu
  /// (browse), rồi lật tiếp các trang sau bằng mã trang kế.
  Future<List<Map<String, dynamic>>> _playlistFromWeb(String url) async {
    final id = _listId(url);
    if (id == null) throw 'link không có mã danh sách phát';
    final out = <Map<String, dynamic>>[];
    final seen = <String>{};
    var key = _webKey;
    var ver = _webVer;
    String? token;
    String? pageWhy;
    try {
      final res = await http
          .get(Uri.parse('https://www.youtube.com/playlist?list=$id&hl=vi'),
              headers: _webHeaders)
          .timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) throw 'HTTP ${res.statusCode}';
      final html = utf8.decode(res.bodyBytes, allowMalformed: true);
      key = RegExp(r'"INNERTUBE_API_KEY"\s*:\s*"([^"]+)"')
              .firstMatch(html)
              ?.group(1) ??
          key;
      ver = RegExp(r'"INNERTUBE_CLIENT_VERSION"\s*:\s*"([\d.]+)"')
              .firstMatch(html)
              ?.group(1) ??
          ver;
      final data = jsonAfter(html, 'ytInitialData');
      if (data == null) throw 'trang không có dữ liệu';
      token = collectPlaylist(data, out, seen);
    } catch (e) {
      pageWhy = _short(e);
    }
    if (out.isEmpty) {
      try {
        final j = await _browse(key, ver, {'browseId': 'VL$id'});
        token = collectPlaylist(j, out, seen) ?? token;
      } catch (e) {
        throw 'trang: ${pageWhy ?? 'không có video'}; api: ${_short(e)}';
      }
    }
    for (var page = 0; token != null && page < 8; page++) {
      final before = out.length;
      final old = token;
      try {
        final j = await _browse(key, ver, {'continuation': token});
        token = collectPlaylist(j, out, seen);
      } catch (_) {
        break; // Giữ phần đã lấy được.
      }
      // Không thêm được video nào mà mã trang cũng không đổi thì dừng, khỏi lặp.
      if (out.length == before && token == old) break;
    }
    return out;
  }

  Future<Object?> _browse(
      String key, String ver, Map<String, Object?> extra) async {
    final r = await http
        .post(
          Uri.parse(
              'https://www.youtube.com/youtubei/v1/browse?key=$key&prettyPrint=false'),
          headers: {
            ..._webHeaders,
            'Content-Type': 'application/json',
            'Origin': 'https://www.youtube.com',
            'X-Youtube-Client-Name': '1',
            'X-Youtube-Client-Version': ver,
          },
          body: jsonEncode({
            'context': {
              'client': {
                'clientName': 'WEB',
                'clientVersion': ver,
                'hl': 'vi',
                'gl': 'VN',
              },
            },
            ...extra,
          }),
        )
        .timeout(const Duration(seconds: 25));
    if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
    return jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
  }

  /// Mã danh sách phát lấy thẳng từ link (thư viện hay từ chối mã có tiền tố lạ).
  static String? _listId(String url) {
    final m = RegExp(r'[?&]list=([\w-]+)').firstMatch(url);
    if (m != null) return m.group(1);
    return RegExp(r'^[\w-]{10,}$').hasMatch(url) ? url : null;
  }

  /// Đối tượng JSON đứng sau `name = ` trong mã trang (ví dụ `ytInitialData`).
  static Object? jsonAfter(String html, String name) {
    final m = RegExp(name + r'["\]\s]*=\s*\{').firstMatch(html);
    if (m == null) return null;
    final start = m.end - 1;
    var depth = 0;
    var inStr = false;
    var esc = false;
    for (var i = start; i < html.length; i++) {
      final c = html.codeUnitAt(i);
      if (inStr) {
        if (esc) {
          esc = false;
        } else if (c == 0x5C) {
          esc = true;
        } else if (c == 0x22) {
          inStr = false;
        }
      } else if (c == 0x22) {
        inStr = true;
      } else if (c == 0x7B) {
        depth++;
      } else if (c == 0x7D) {
        depth--;
        if (depth == 0) return jsonDecode(html.substring(start, i + 1));
      }
    }
    return null;
  }

  /// Gom video trong dữ liệu playlist của YouTube vào [out] (kiểu cũ
  /// `playlistVideoRenderer` và kiểu mới `lockupViewModel`) và trả mã trang kế
  /// tiếp nếu có (nằm trong `continuationItemRenderer` / `continuationItemViewModel`).
  static String? collectPlaylist(
      Object? root, List<Map<String, dynamic>> out, Set<String> seen) {
    String? next;
    void walk(Object? x) {
      if (x is List) {
        for (final e in x) {
          walk(e);
        }
      } else if (x is Map) {
        final old = x['playlistVideoRenderer'];
        if (old is Map) {
          _addOld(old, out, seen);
          return;
        }
        final lock = x['lockupViewModel'];
        if (lock is Map) {
          _addLockup(lock, out, seen);
          return;
        }
        for (final e in x.entries) {
          if (e.key == 'continuationItemRenderer' ||
              e.key == 'continuationItemViewModel') {
            next = _token(e.value) ?? next;
          } else {
            walk(e.value);
          }
        }
      }
    }

    // Trang đầu: chỉ đọc cột chính (bỏ cột bên) để khỏi lẫn video gợi ý.
    Object? main;
    if (root is Map) {
      final c = root['contents'];
      final two = c is Map ? c['twoColumnBrowseResultsRenderer'] : null;
      main = two is Map ? two['tabs'] : null;
    }
    final before = out.length;
    walk(main ?? root);
    if (main != null && out.length == before) walk(root);
    return next;
  }

  static void _addOld(Map pv, List<Map<String, dynamic>> out, Set<String> seen) {
    final id = pv['videoId'];
    if (id is! String || pv['isPlayable'] == false) return;
    final secs = int.tryParse('${pv['lengthSeconds'] ?? ''}');
    _push(out, seen, id, _text(pv['title']),
        secs == null ? _text(pv['lengthText']) : _fmt(Duration(seconds: secs)));
  }

  static void _addLockup(
      Map lock, List<Map<String, dynamic>> out, Set<String> seen) {
    final id = lock['contentId'];
    if (id is! String) return;
    final meta = lock['metadata'];
    final lm = meta is Map ? meta['lockupMetadataViewModel'] : null;
    final t = lm is Map ? lm['title'] : null;
    final title = t is Map ? '${t['content'] ?? ''}'.trim() : '';
    _push(out, seen, id, title, _findTime(lock['contentImage']));
  }

  static void _push(List<Map<String, dynamic>> out, Set<String> seen, String id,
      String title, String dur) {
    if (id.length != 11 || !seen.add(id)) return;
    // "[Video riêng tư]", "[Private video]"…: video đã bị ẩn hoặc xóa, không phát được.
    if (dur.isEmpty && RegExp(r'^\[[^\]]+\]$').hasMatch(title)) return;
    out.add({
      'name': title.isEmpty ? id : title,
      'url': 'https://www.youtube.com/watch?v=$id',
      'description': dur,
    });
  }

  /// Chữ của một ô văn bản YouTube (`simpleText` hoặc ghép các `runs`).
  static String _text(Object? t) {
    if (t is Map) {
      final s = t['simpleText'];
      if (s is String) return s.trim();
      final runs = t['runs'];
      if (runs is List) {
        return runs.map((r) => r is Map ? '${r['text'] ?? ''}' : '').join().trim();
      }
    }
    return '';
  }

  static final _timeRe = RegExp(r'^\d{1,2}(:\d{2}){1,2}$');

  /// Chuỗi thời lượng ("12:34", "1:02:03") nằm đâu đó trong [x]; không có thì "".
  static String _findTime(Object? x) {
    if (x is String) return _timeRe.hasMatch(x.trim()) ? x.trim() : '';
    final children = x is Map ? x.values : (x is List ? x : const []);
    for (final e in children) {
      final t = _findTime(e);
      if (t.isNotEmpty) return t;
    }
    return '';
  }

  /// Mã trang kế (`continuationCommand.token`) nằm đâu đó trong [x].
  static String? _token(Object? x) {
    if (x is Map) {
      final c = x['continuationCommand'];
      if (c is Map && c['token'] is String) return c['token'] as String;
    }
    final children = x is Map ? x.values : (x is List ? x : const []);
    for (final e in children) {
      final t = _token(e);
      if (t != null) return t;
    }
    return null;
  }

  /// Các "máy khách" YouTube, hỏi song song, cái nào có link dùng được trước thì dùng.
  /// Loại mặc định của thư viện hay bị YouTube từ chối (HTTP 403).
  static final Map<String, YoutubeApiClient> _clients = {
    'androidSdkless': YoutubeApiClient.androidSdkless,
    'androidVr': YoutubeApiClient.androidVr,
    'ios': YoutubeApiClient.ios,
    'tv': YoutubeApiClient.tv,
    'tvSimplyEmbedded': YoutubeApiClient.tvSimplyEmbedded,
  };

  /// Luồng đã chọn theo link, để lúc phải tải về máy thì dùng đúng bộ tải của
  /// thư viện (tự lấy lại link khi YouTube từ chối giữa chừng).
  final Map<String, AudioOnlyStreamInfo> _picked = {};

  /// Bộ tải của thư viện cho link [url] do [_audio] trả; null nếu không phải link YouTube.
  Stream<List<int>>? streamFor(String url) {
    final info = _picked[url];
    return info == null ? null : _yt.videos.streamsClient.get(info);
  }

  /// Luồng âm thanh tốt nhất trong [manifest]: ưu tiên m4a (phát được trên mọi
  /// máy Android), bitrate vừa phải để mở nhanh.
  AudioOnlyStreamInfo? _pickAudio(StreamManifest manifest) {
    final all = manifest.audioOnly.toList();
    if (all.isEmpty) return null;
    final mp4 = all.where((s) => s.container == StreamContainer.mp4).toList();
    final pool = mp4.isNotEmpty ? mp4 : all;
    pool.sort((a, b) =>
        a.bitrate.bitsPerSecond.compareTo(b.bitrate.bitsPerSecond));
    var pick = pool.first;
    for (final s in pool) {
      if (s.bitrate.bitsPerSecond <= 160000) pick = s;
    }
    return pick;
  }

  String _short(Object e) {
    if (e is TimeoutException) return 'quá thời gian';
    if (e is FatalFailureException) return 'YouTube trả HTTP ${e.statusCode}';
    if (e is VideoUnplayableException) return 'video bị khóa hoặc hạn chế';
    var t = e.toString().split('\n').first;
    t = t.replaceFirst(RegExp(r'^\w*Exception: '), '');
    return t.length > 70 ? '${t.substring(0, 70)}…' : t;
  }

  /// Link luồng chỉ có âm thanh. Màn nghe hiện dùng trình phát YouTube chính chủ
  /// ([YtWebPlayer]) nên không gọi hàm này; giữ lại làm đường dự phòng.
  Future<String> _audio(String url) async {
    final done = Completer<AudioOnlyStreamInfo>();
    final errs = <String, String>{};
    var left = _clients.length;
    _clients.forEach((name, c) async {
      try {
        final manifest = await _yt.videos.streamsClient
            .getManifest(VideoId(url), ytClients: [c])
            .timeout(const Duration(seconds: 20));
        final pick = _pickAudio(manifest);
        if (pick == null) throw 'không có luồng âm thanh';
        if (!done.isCompleted) done.complete(pick);
      } catch (e) {
        errs[name] = _short(e);
      } finally {
        if (--left == 0 && !done.isCompleted) {
          done.completeError(
              'YouTube không trả link âm thanh nghe được. ${errs.entries.map((e) => '${e.key}: ${e.value}').join(' | ')}');
        }
      }
    });
    final pick = await done.future;
    // Kèm tổng dung lượng + kiểu tệp sau dấu # để cầu nối cắt đoạn range đúng.
    final mime =
        pick.container == StreamContainer.mp4 ? 'audio/mp4' : 'audio/webm';
    final out =
        '${pick.url}#n=${pick.size.totalBytes}&t=${Uri.encodeQueryComponent(mime)}';
    if (_picked.length > 20) _picked.clear();
    _picked[out] = pick;
    return out;
  }

  static String _fmt(Object? d) {
    if (d == null) return '';
    if (d is Duration) {
      String two(int n) => n.toString().padLeft(2, '0');
      final h = d.inHours;
      return h > 0
          ? '$h:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}'
          : '${d.inMinutes}:${two(d.inSeconds % 60)}';
    }
    return '$d';
  }
}

/// Thư viện dò link bằng yêu cầu HEAD rồi coi 403 là hỏng cả "máy khách", nhưng
/// googlevideo hay từ chối riêng HEAD. Ta dò bằng đúng kiểu tải thật (GET hai
/// byte có range): link tải được thì dùng, bị từ chối thật thì vẫn báo hỏng.
class _ProbeClient extends YoutubeHttpClient {
  @override
  Future<http.Response> head(Uri url, {Map<String, String>? headers}) async {
    final android = url.queryParameters['c'] == 'ANDROID';
    final req = http.Request(
        'GET',
        android
            ? url
            : url.replace(queryParameters: {...url.queryParameters, 'range': '0-1'}));
    if (android) req.headers['Range'] = 'bytes=0-1';
    return http.Response.fromStream(await send(req));
  }
}
