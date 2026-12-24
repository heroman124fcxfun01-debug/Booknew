import 'dart:async';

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

  Future<Map<String, dynamic>> _detail(String url) async {
    if (url.contains('/playlist')) {
      final p = await _yt.playlists.get(PlaylistId(url));
      return {
        'name': p.title,
        'author': p.author,
        'cover': p.thumbnails.highResUrl,
        'description': p.description,
        'url': url,
        'type': 'audio',
      };
    }
    final v = await _yt.videos.get(VideoId(url));
    return {
      'name': v.title,
      'author': v.author,
      'cover': v.thumbnails.highResUrl,
      'description': v.description,
      'url': url,
      'type': 'audio',
    };
  }

  Future<List<Map<String, dynamic>>> _toc(String url) async {
    if (url.contains('/playlist')) {
      final vids =
          await _yt.playlists.getVideos(PlaylistId(url)).take(500).toList();
      return [
        for (final v in vids)
          {
            'name': v.title,
            'url': 'https://www.youtube.com/watch?v=${v.id.value}',
            'description': _fmt(v.duration),
          },
      ];
    }
    final v = await _yt.videos.get(VideoId(url));
    return [
      {'name': v.title, 'url': url, 'description': _fmt(v.duration)},
    ];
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

  String _fmt(Object? d) {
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
