import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../../core/services/background_keeper.dart';
import '../../../core/services/media_bridge.dart';
import '../data/ext_youtube.dart';
import 'dns_check.dart';
import 'ext_store.dart';
import 'yt_web_player.dart';

/// Cầu nối cục bộ: trình phát không gửi được Referer/User-Agent nên nhiều máy
/// chủ âm thanh từ chối. Cầu này nhận yêu cầu từ trình phát ở 127.0.0.1, gửi
/// lên máy chủ thật kèm đủ tiêu đề trình duyệt (và Range để tua được).
class ExtAudioProxy {
  ExtAudioProxy._();
  static final ExtAudioProxy instance = ExtAudioProxy._();

  // Giống thư viện lấy luồng YouTube: googlevideo chỉ trả file cho yêu cầu
  // giống trình duyệt máy tính và có tham số range.
  static const _agent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/96.0.4664.18 Safari/537.36';
  static const _chunk = 8 * 1024 * 1024;

  HttpServer? _server;
  final http.Client _client = http.Client();

  /// Lỗi gần nhất của cầu nối (để hiện cho người dùng khi không phát được).
  String lastError = '';

  /// [url] có thể kèm "#n=<tổng byte>&t=<kiểu tệp>" (luồng YouTube): khi đó cầu
  /// nối tự cắt từng đoạn range gửi lên googlevideo như thư viện YouTube.
  Future<String> wrap(String url, String referer) async {
    if (_server == null) {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen(_handle, onError: (_) {});
      _server = server;
    }
    lastError = '';
    final q = Uri(queryParameters: {'u': url, 'r': referer}).query;
    return 'http://127.0.0.1:${_server!.port}/a.mp3?$q';
  }

  Future<void> _handle(HttpRequest req) async {
    try {
      var target = req.uri.queryParameters['u'] ?? '';
      final referer = req.uri.queryParameters['r'] ?? '';
      var total = 0;
      var mime = 'audio/mp4';
      final hash = target.indexOf('#');
      if (hash >= 0) {
        final meta = Uri.splitQueryString(target.substring(hash + 1));
        total = int.tryParse(meta['n'] ?? '') ?? 0;
        mime = meta['t'] ?? mime;
        target = target.substring(0, hash);
      }
      final uri = Uri.parse(target);
      if (uri.host.endsWith('googlevideo.com') && total > 0) {
        await _serveYoutube(req, uri, total, mime);
        return;
      }
      final out = http.Request(
          req.method == 'HEAD' ? 'HEAD' : 'GET', uri)
        ..headers['User-Agent'] =
            'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36'
        ..headers['Accept'] = '*/*'
        ..headers['Accept-Encoding'] = 'identity'
        ..headers['Accept-Language'] = 'vi-VN,vi;q=0.9,en;q=0.8';
      if (referer.isNotEmpty) out.headers['Referer'] = '$referer/';
      final range = req.headers.value(HttpHeaders.rangeHeader);
      if (range != null) out.headers['Range'] = range;
      final res = await _client.send(out).timeout(const Duration(seconds: 25));
      if (res.statusCode >= 400) lastError = 'Máy chủ trả HTTP ${res.statusCode} (${uri.host})';
      req.response.statusCode = res.statusCode;
      final encoded = (res.headers['content-encoding'] ?? '').isNotEmpty;
      for (final k in const [
        'content-type',
        'content-length',
        'content-range',
        'accept-ranges',
      ]) {
        // Nếu thân bị nén thì độ dài gốc không còn đúng: bỏ để khỏi cắt ngang.
        if (encoded && k == 'content-length') continue;
        final v = res.headers[k];
        if (v != null) req.response.headers.set(k, v);
      }
      await req.response.addStream(res.stream);
      await req.response.close();
    } catch (e) {
      lastError = '$e';
      try {
        req.response.statusCode = 502;
        await req.response.close();
      } catch (_) {}
    }
  }

  /// Tải trọn file về [file] (không qua trình phát): dùng khi phát trực tiếp
  /// qua cầu nối bị lỗi. [onProgress] nhận số byte đã tải và tổng (0 nếu chưa rõ).
  Future<void> downloadTo(File file, String url, String referer,
      void Function(int got, int total) onProgress) async {
    var target = url;
    var total = 0;
    final hash = target.indexOf('#');
    if (hash >= 0) {
      total = int.tryParse(
              Uri.splitQueryString(target.substring(hash + 1))['n'] ?? '') ??
          0;
      target = target.substring(0, hash);
    }
    final uri = Uri.parse(target);
    final sink = file.openWrite();
    var got = 0;
    try {
      final lib = ExtYoutube.instance.streamFor(url);
      if (lib != null) {
        // YouTube: dùng bộ tải của thư viện (tự lấy lại link nếu bị từ chối).
        await for (final data in lib.timeout(const Duration(seconds: 40))) {
          sink.add(data);
          got += data.length;
          onProgress(got, total);
        }
      } else if (uri.host.endsWith('googlevideo.com') && total > 0) {
        var errors = 0;
        while (got < total) {
          final end = got + _chunk - 1 > total - 1 ? total - 1 : got + _chunk - 1;
          final http.Request out;
          if (uri.queryParameters['c'] == 'ANDROID') {
            out = http.Request('GET', uri)..headers['Range'] = 'bytes=$got-$end';
          } else {
            out = http.Request(
                'GET',
                uri.replace(queryParameters: {
                  ...uri.queryParameters,
                  'range': '$got-$end',
                }));
          }
          out.headers['User-Agent'] = _agent;
          out.headers['Cookie'] = 'CONSENT=YES+cb';
          try {
            final res =
                await _client.send(out).timeout(const Duration(seconds: 25));
            if (res.statusCode >= 400) throw 'YouTube trả HTTP ${res.statusCode}';
            await for (final data in res.stream.timeout(const Duration(seconds: 30))) {
              sink.add(data);
              got += data.length;
              onProgress(got, total);
            }
            errors = 0;
          } catch (e) {
            if (++errors > 4) rethrow;
            await Future<void>.delayed(const Duration(milliseconds: 500));
          }
        }
      } else {
        final out = http.Request('GET', uri)
          ..headers['User-Agent'] =
              'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36'
          ..headers['Accept'] = '*/*'
          ..headers['Accept-Encoding'] = 'identity'
          ..headers['Accept-Language'] = 'vi-VN,vi;q=0.9,en;q=0.8';
        if (referer.isNotEmpty) out.headers['Referer'] = '$referer/';
        final res = await _client.send(out).timeout(const Duration(seconds: 30));
        if (res.statusCode >= 400) {
          throw 'Máy chủ trả HTTP ${res.statusCode} (${uri.host})';
        }
        final ct = (res.headers['content-type'] ?? '').toLowerCase();
        if (ct.startsWith('text/') || ct.contains('json')) {
          throw 'Máy chủ trả trang chữ ($ct) thay vì âm thanh (${uri.host})';
        }
        final len = res.contentLength ?? 0;
        await for (final data in res.stream.timeout(const Duration(seconds: 30))) {
          sink.add(data);
          got += data.length;
          onProgress(got, len);
        }
        if (got < 20000) throw 'File âm thanh quá nhỏ ($got byte)';
        if (len > 0 && got < len) throw 'Tải thiếu ($got/$len byte)';
      }
    } finally {
      await sink.close();
    }
  }

  /// Phục vụ một luồng googlevideo theo từng đoạn, hỗ trợ tua (Range).
  Future<void> _serveYoutube(
      HttpRequest req, Uri uri, int total, String mime) async {
    var from = 0;
    var to = total - 1;
    final range = req.headers.value(HttpHeaders.rangeHeader);
    final m = range == null
        ? null
        : RegExp(r'bytes=(\d*)-(\d*)').firstMatch(range);
    if (m != null) {
      if (m.group(1)!.isNotEmpty) from = int.parse(m.group(1)!);
      if (m.group(2)!.isNotEmpty) to = int.parse(m.group(2)!);
    }
    if (to > total - 1) to = total - 1;
    if (from > to) {
      req.response.statusCode = 416;
      await req.response.close();
      return;
    }
    req.response.statusCode = m != null ? 206 : 200;
    req.response.headers
      ..set('content-type', mime)
      ..set('accept-ranges', 'bytes')
      ..set('content-length', '${to - from + 1}');
    if (m != null) req.response.headers.set('content-range', 'bytes $from-$to/$total');
    if (req.method == 'HEAD') {
      await req.response.close();
      return;
    }
    var pos = from;
    var errors = 0;
    while (pos <= to) {
      final end = (pos + _chunk - 1) > to ? to : pos + _chunk - 1;
      final http.Request out;
      if (uri.queryParameters['c'] == 'ANDROID') {
        out = http.Request('GET', uri)..headers['Range'] = 'bytes=$pos-$end';
      } else {
        out = http.Request(
            'GET',
            uri.replace(queryParameters: {
              ...uri.queryParameters,
              'range': '$pos-$end',
            }));
      }
      out.headers['User-Agent'] = _agent;
      out.headers['Cookie'] = 'CONSENT=YES+cb';
      try {
        final res = await _client.send(out).timeout(const Duration(seconds: 25));
        if (res.statusCode >= 400) {
          throw 'YouTube trả HTTP ${res.statusCode}';
        }
        await for (final data in res.stream) {
          req.response.add(data);
          pos += data.length;
        }
        errors = 0;
      } catch (e) {
        lastError = '$e';
        if (++errors > 4) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    await req.response.close();
  }
}

/// Trình phát sách nói của Kho mở rộng. Một bộ phát dùng chung cho cả app nên
/// thoát khỏi màn nghe vẫn phát tiếp; tiến độ (chương + giây) lưu vào tủ truyện.
class ExtAudioPlayer extends ChangeNotifier {
  ExtAudioPlayer._() {
    _p.onPositionChanged.listen((d) {
      position = d;
      if (d > _maxPos) _maxPos = d;
      _maybeSave();
      notifyListeners();
    });
    _p.onDurationChanged.listen((d) {
      duration = d;
      notifyListeners();
    });
    _p.onPlayerStateChanged.listen((s) {
      final now = s == PlayerState.playing;
      if (now != playing) {
        playing = now;
        if (!now) unawaited(_save());
        notifyListeners();
      }
    });
    _p.onPlayerComplete.listen((_) => _onComplete());
  }

  /// Trình phát YouTube chính chủ (WebView ẩn) cho nguồn YouTube có sẵn.
  late final YtWebPlayer _yt = YtWebPlayer(
    onTime: (p, d) {
      if (!_ytMode) return;
      position = Duration(milliseconds: (p * 1000).round());
      if (position > _maxPos) _maxPos = position;
      if (d > 0) duration = Duration(milliseconds: (d * 1000).round());
      _maybeSave();
      notifyListeners();
    },
    onState: (st) {
      if (!_ytMode) return;
      final now = st == 1 || st == 3;
      if (st == 0) {
        playing = false;
        _onComplete();
      } else if (st == 1 || st == 2 || st == 3) {
        if (now != playing) {
          playing = now;
          if (!now) unawaited(_save());
        }
        if (st == 1 && loading) loading = false;
      }
      notifyListeners();
    },
    onError: (code) {
      if (!_ytMode) return;
      error = YtWebPlayer.describeError(code);
      playing = false;
      loading = false;
      notifyListeners();
    },
  );
  bool _ytMode = false;

  /// Phát một video YouTube bằng trình phát chính chủ trong WebView ẩn.
  Future<void> _playYoutube(int i, int ms) async {
    try {
      await _p.stop();
      _ytMode = true;
      _via = 'YouTube';
      _linkInfo = 'YouTube · ${chapters[i].url}';
      _setPhase('Đang mở trình phát YouTube…');
      await _yt.load(ExtYoutube.videoId(chapters[i].url),
          startSec: ms ~/ 1000, rate: speed);
    } catch (err) {
      error = err is int ? YtWebPlayer.describeError(err) : '$err';
      playing = false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Chỉ tính là "hết tập" khi đã nghe gần hết thật. Trình phát báo hết tập
  /// ngay giây đầu (file rỗng/hỏng) thì không nhảy tập nữa: thử tải về máy một
  /// lần, vẫn không được thì báo lỗi và dừng.
  void _onComplete() {
    if (loading) return;
    final d = duration;
    final heard = _maxPos;
    final real = heard.inSeconds >= 5 &&
        (d == Duration.zero || heard >= d - const Duration(seconds: 3));
    if (real) {
      if (index + 1 < chapters.length) unawaited(playChapter(index + 1));
      return;
    }
    if (_via == 'cầu nối' && !_retriedFile) {
      unawaited(playChapter(index, ms: heard.inMilliseconds, forceFile: true));
      return;
    }
    playing = false;
    error = 'Phát dừng sớm ở giây ${heard.inSeconds}'
        '${d > Duration.zero ? '/${d.inSeconds}' : ''} (nguồn: $_via), '
        'không tự chuyển tập.\n$_linkInfo';
    notifyListeners();
  }

  static final ExtAudioPlayer instance = ExtAudioPlayer._();

  String _mediaSig = '';

  @override
  void notifyListeners() {
    _syncMedia();
    super.notifyListeners();
  }

  /// Đưa trạng thái nghe lên thanh thông báo và màn khóa, đồng thời giữ app
  /// chạy nền (dịch vụ có thông báo) khi đang nghe hoặc đang tải, để tắt màn
  /// hình hay thoát ra màn hình chính vẫn nghe tiếp.
  void _syncMedia() {
    final it = item;
    final active = it != null && error == null;
    final title = it?.title ?? '';
    final chapter = it != null && index >= 0 && index < chapters.length
        ? chapters[index].title
        : '';
    final sig = '$active|$playing|$loading|$title|$chapter';
    if (sig == _mediaSig) return;
    _mediaSig = sig;
    MediaBridge.update(
      'extaudio',
      active: active,
      playing: playing,
      title: title,
      subtitle: chapter,
      onAction: _onMediaAction,
    );
    BackgroundKeeper.set('extaudio', active && (playing || loading));
  }

  /// Nút trên thông báo, màn khóa và tai nghe.
  void _onMediaAction(String action) {
    switch (action) {
      case 'toggle':
        unawaited(toggle());
      case 'next':
        if (index + 1 < chapters.length) unawaited(playChapter(index + 1));
      case 'prev':
        // Nghe quá vài giây thì về đầu tập, bấm lần nữa mới lùi tập.
        if (position > const Duration(seconds: 5) || index == 0) {
          unawaited(seek(Duration.zero));
        } else {
          unawaited(playChapter(index - 1));
        }
      case 'stop':
        unawaited(stop());
    }
  }

  final AudioPlayer _p = AudioPlayer();
  final ExtStore _store = ExtStore.instance;

  ExtInfo? ext;
  ExtItem? item;
  List<ExtChapter> chapters = const [];
  int index = 0;
  bool loading = false;
  /// Bước đang chờ khi loading, kèm giờ bắt đầu để hiện số giây đã chờ.
  String phase = '';
  int phaseSince = 0;
  bool playing = false;
  String? error;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  double speed = 1.0;
  int _lastSaveMs = 0;
  Duration _maxPos = Duration.zero;
  String _via = '';
  String _linkInfo = '';
  bool _retriedFile = false;

  bool isCurrent(ExtItem i) => item?.key == i.key;

  /// Bắt đầu nghe [i] từ chương [start] (vị trí cũ nếu là chương đang nghe dở).
  Future<void> open(ExtInfo e, ExtItem i, List<ExtChapter> list, int start) async {
    if (isCurrent(i) && index == start && (playing || loading)) return;
    final resume = i.chapterIndex == start ? i.audioMs : 0;
    ext = e;
    item = i;
    chapters = list;
    // Nghe là lưu lên tủ truyện dạng bìa.
    if (i.addedAt == 0) i.addedAt = DateTime.now().millisecondsSinceEpoch;
    i.online = true;
    _store.shelf[i.key] = i;
    unawaited(_store.saveShelf());
    await playChapter(start, ms: resume);
  }

  Future<void> playChapter(int i, {int ms = 0, bool forceFile = false}) async {
    final e = ext, it = item;
    if (e == null || it == null || i < 0 || i >= chapters.length) return;
    index = i;
    it.chapterIndex = i;
    it.audioMs = ms;
    loading = true;
    error = null;
    position = Duration(milliseconds: ms);
    _maxPos = Duration.zero;
    _linkInfo = '';
    if (!forceFile) _retriedFile = false;
    if (forceFile) _retriedFile = true;
    duration = Duration.zero;
    notifyListeners();
    if (e.id == ExtYoutube.id) {
      await _playYoutube(i, ms);
      return;
    }
    if (_ytMode) {
      _ytMode = false;
      unawaited(_yt.dispose());
    }
    try {
      _setPhase('Đang lấy link âm thanh từ trang web…');
      final url = await _store
          .chapterAudioUrl(e, chapters[i])
          .timeout(const Duration(seconds: 40),
              onTimeout: () => throw 'Trang web trả link âm thanh quá chậm.');
      await _p.stop();
      _linkInfo = _describe(url);
      if (forceFile) {
        await _viaFile(url, e);
      } else {
        try {
          _setPhase('Đã có link, đang mở file âm thanh…');
          final local = await ExtAudioProxy.instance.wrap(url, e.source);
          // Máy chủ sách nói mới đôi lúc trả byte đầu chậm (đo được tới ~11 giây),
          // nên cho 30 giây trước khi chuyển sang cách tải cả file về máy.
          await _p.setSourceUrl(local).timeout(const Duration(seconds: 30),
              onTimeout: () => throw 'quá 30 giây');
          _via = 'cầu nối';
        } catch (direct) {
          // Phát trực tiếp lỗi: tải file về máy rồi phát từ bộ nhớ.
          final why = ExtAudioProxy.instance.lastError;
          _setPhase('Phát trực tiếp lỗi (${why.isEmpty ? direct : why}), đang tải file về máy…');
          await _viaFile(url, e);
        }
      }
      await _p.setPlaybackRate(speed);
      if (ms > 0) await _p.seek(Duration(milliseconds: ms));
      await _p.resume();
    } catch (err) {
      final px = ExtAudioProxy.instance.lastError;
      final dns = RegExp(r"Failed host lookup: '([^']+)'")
          .firstMatch('$err $px')
          ?.group(1);
      if (dns != null) {
        // Không tìm được máy chủ: hỏi DNS công cộng để nói rõ lý do.
        _setPhase('Máy không tìm thấy $dns, đang hỏi DNS công cộng…');
        final why = await DnsCheck.explain(dns);
        error = 'Máy không tìm thấy địa chỉ máy chủ âm thanh "$dns" (lỗi DNS).\n'
            '$why'
            '${_linkInfo.isEmpty ? '' : '\n$_linkInfo'}';
      } else {
        error = '$err'
            '${px.isEmpty || '$err'.contains(px) ? '' : '\n(cầu nối: $px)'}'
            '${_linkInfo.isEmpty ? '' : '\n$_linkInfo'}';
      }
      unawaited(_p.stop());
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Tải trọn file về máy rồi phát từ file đó.
  Future<void> _viaFile(String url, ExtInfo e) async {
    final file = await _cacheFile(url);
    await ExtAudioProxy.instance.downloadTo(file, url, e.source, (got, total) {
      final mb = (got / 1048576).toStringAsFixed(1);
      phase = total > 0
          ? 'Đang tải file về máy: $mb / ${(total / 1048576).toStringAsFixed(1)} MB…'
          : 'Đang tải file về máy: $mb MB…';
      notifyListeners();
    });
    await _p.setSource(DeviceFileSource(file.path));
    _via = 'tệp tải về';
  }

  /// Mô tả link (loại + tên máy chủ + đuôi đường dẫn) để hiện khi lỗi, không lộ tham số.
  String _describe(String url) {
    final t = url.contains('#') ? url.substring(0, url.indexOf('#')) : url;
    final u = Uri.tryParse(t);
    if (u == null) return 'link: ?';
    final kind = ExtYoutube.instance.streamFor(url) != null ? 'YouTube' : 'link thường';
    final path = u.path.length > 40 ? '…${u.path.substring(u.path.length - 40)}' : u.path;
    return '$kind · ${u.host}$path';
  }

  /// Tệp tạm cho bản tải về; chỉ giữ vài tệp gần nhất.
  Future<File> _cacheFile(String url) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/ext_audio');
    await dir.create(recursive: true);
    final files = dir.listSync().whereType<File>().toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    for (final f in files.skip(2)) {
      try {
        f.deleteSync();
      } catch (_) {}
    }
    final suffix = url.contains('#') ? (url.contains('webm') ? 'webm' : 'm4a') : 'mp3';
    return File('${dir.path}/${url.hashCode & 0x7fffffff}.$suffix');
  }

  void _setPhase(String v) {
    phase = v;
    phaseSince = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
  }

  Future<void> toggle() async {
    if (_ytMode) {
      if (playing) {
        await _yt.pause();
      } else {
        await _yt.play();
      }
      return;
    }
    if (playing) {
      await _p.pause();
    } else if (item != null) {
      await _p.resume();
    }
  }

  Future<void> seek(Duration d) async {
    if (_ytMode) {
      await _yt.seek(d.inMilliseconds / 1000);
    } else {
      await _p.seek(d);
    }
    position = d;
    notifyListeners();
  }

  Future<void> skip(int seconds) async {
    final t = position + Duration(seconds: seconds);
    await seek(t < Duration.zero
        ? Duration.zero
        : (duration > Duration.zero && t > duration ? duration : t));
  }

  Future<void> setSpeed(double v) async {
    speed = v;
    if (_ytMode) {
      await _yt.setRate(v);
    } else {
      await _p.setPlaybackRate(v);
    }
    notifyListeners();
  }

  /// Dừng hẳn: lưu tiến độ rồi nhả trình phát. Muốn nghe lại phải vào lại truyện.
  Future<void> stop() async {
    await _save();
    await _p.stop();
    if (_ytMode) {
      _ytMode = false;
      await _yt.dispose();
    }
    playing = false;
    item = null;
    ext = null;
    chapters = const [];
    position = Duration.zero;
    duration = Duration.zero;
    notifyListeners();
  }

  void _maybeSave() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastSaveMs < 5000) return;
    _lastSaveMs = now;
    unawaited(_save());
  }

  Future<void> _save() async {
    final it = item;
    if (it == null) return;
    it.chapterIndex = index;
    it.audioMs = position.inMilliseconds;
    it.openedAt = DateTime.now().millisecondsSinceEpoch;
    _store.shelf[it.key] = it;
    await _store.saveShelf();
  }
}
