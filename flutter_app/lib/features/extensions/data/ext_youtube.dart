import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../state/ext_store.dart';

/// Nguồn có sẵn trong app: tìm và nghe âm thanh YouTube trực tiếp trên máy
/// (không qua máy chủ trung gian). Trả dữ liệu cùng dạng với macro để dùng
/// chung giao diện Kho mở rộng.
class ExtYoutube {
  ExtYoutube._();
  static final ExtYoutube instance = ExtYoutube._();

  static const id = 'builtin_youtube';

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

  final YoutubeExplode _yt = YoutubeExplode();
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

  /// Các "máy khách" YouTube thử lần lượt (giống app Catweb đang chạy được):
  /// loại mặc định của thư viện hay bị YouTube từ chối (HTTP 403).
  static final List<YoutubeApiClient> _clients = [
    YoutubeApiClient.androidVr,
    YoutubeApiClient.ios,
    YoutubeApiClient.tvSimplyEmbedded,
  ];

  /// Luồng đã chọn theo link, để lúc phải tải về máy thì dùng đúng bộ tải của
  /// thư viện (tự lấy lại link khi YouTube từ chối giữa chừng).
  final Map<String, AudioOnlyStreamInfo> _picked = {};

  /// Bộ tải của thư viện cho link [url] do [_audio] trả; null nếu không phải link YouTube.
  Stream<List<int>>? streamFor(String url) {
    final info = _picked[url];
    return info == null ? null : _yt.videos.streamsClient.get(info);
  }

  /// Link luồng chỉ có âm thanh. Ưu tiên m4a (phát được trên mọi máy Android),
  /// chọn mức bitrate vừa phải để mở nhanh.
  Future<String> _audio(String url) async {
    final errs = <String>{};
    for (final c in _clients) {
      try {
        final manifest = await _yt.videos.streamsClient
            .getManifest(VideoId(url), ytClients: [c])
            .timeout(const Duration(seconds: 15));
        final all = manifest.audioOnly.toList();
        if (all.isEmpty) {
          errs.add('không có luồng âm thanh');
          continue;
        }
        final mp4 = all.where((s) => s.container == StreamContainer.mp4).toList();
        final pool = mp4.isNotEmpty ? mp4 : all;
        pool.sort((a, b) =>
            a.bitrate.bitsPerSecond.compareTo(b.bitrate.bitsPerSecond));
        var pick = pool.first;
        for (final s in pool) {
          if (s.bitrate.bitsPerSecond <= 160000) pick = s;
        }
        // Kèm tổng dung lượng + kiểu tệp sau dấu # để cầu nối cắt đoạn range đúng.
        final mime =
            pick.container == StreamContainer.mp4 ? 'audio/mp4' : 'audio/webm';
        final out =
            '${pick.url}#n=${pick.size.totalBytes}&t=${Uri.encodeQueryComponent(mime)}';
        if (_picked.length > 20) _picked.clear();
        _picked[out] = pick;
        return out;
      } catch (e) {
        errs.add(e.toString().split('\n').first);
      }
    }
    throw 'YouTube không trả link âm thanh (${errs.join(' | ')})';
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
