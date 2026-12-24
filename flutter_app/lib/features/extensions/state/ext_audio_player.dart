import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'ext_store.dart';

/// Cầu nối cục bộ: trình phát không gửi được Referer/User-Agent nên nhiều máy
/// chủ âm thanh từ chối. Cầu này nhận yêu cầu từ trình phát ở 127.0.0.1, gửi
/// lên máy chủ thật kèm đủ tiêu đề trình duyệt (và Range để tua được).
class ExtAudioProxy {
  ExtAudioProxy._();
  static final ExtAudioProxy instance = ExtAudioProxy._();

  static const _agent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36';

  HttpServer? _server;
  final http.Client _client = http.Client();

  Future<String> wrap(String url, String referer) async {
    if (_server == null) {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen(_handle, onError: (_) {});
      _server = server;
    }
    final q = Uri(queryParameters: {'u': url, 'r': referer}).query;
    return 'http://127.0.0.1:${_server!.port}/a.mp3?$q';
  }

  Future<void> _handle(HttpRequest req) async {
    try {
      final target = req.uri.queryParameters['u'] ?? '';
      final referer = req.uri.queryParameters['r'] ?? '';
      final out = http.Request(req.method == 'HEAD' ? 'HEAD' : 'GET', Uri.parse(target))
        ..headers['User-Agent'] = _agent
        ..headers['Accept'] = '*/*'
        ..headers['Accept-Language'] = 'vi-VN,vi;q=0.9,en;q=0.8';
      if (referer.isNotEmpty && !Uri.parse(target).host.endsWith('googlevideo.com')) {
        out.headers['Referer'] = '$referer/';
      }
      final range = req.headers.value(HttpHeaders.rangeHeader);
      if (range != null) out.headers['Range'] = range;
      final res = await _client.send(out).timeout(const Duration(seconds: 25));
      req.response.statusCode = res.statusCode;
      for (final k in const [
        'content-type',
        'content-length',
        'content-range',
        'accept-ranges',
      ]) {
        final v = res.headers[k];
        if (v != null) req.response.headers.set(k, v);
      }
      await req.response.addStream(res.stream);
      await req.response.close();
    } catch (_) {
      try {
        req.response.statusCode = 502;
        await req.response.close();
      } catch (_) {}
    }
  }
}

/// Trình phát sách nói của Kho mở rộng. Một bộ phát dùng chung cho cả app nên
/// thoát khỏi màn nghe vẫn phát tiếp; tiến độ (chương + giây) lưu vào tủ truyện.
class ExtAudioPlayer extends ChangeNotifier {
  ExtAudioPlayer._() {
    _p.onPositionChanged.listen((d) {
      position = d;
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
    _p.onPlayerComplete.listen((_) {
      if (index + 1 < chapters.length) {
        unawaited(playChapter(index + 1));
      }
    });
  }

  static final ExtAudioPlayer instance = ExtAudioPlayer._();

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

  Future<void> playChapter(int i, {int ms = 0}) async {
    final e = ext, it = item;
    if (e == null || it == null || i < 0 || i >= chapters.length) return;
    index = i;
    it.chapterIndex = i;
    it.audioMs = ms;
    loading = true;
    error = null;
    position = Duration(milliseconds: ms);
    duration = Duration.zero;
    notifyListeners();
    try {
      _setPhase('Đang lấy link âm thanh từ trang web…');
      final url = await _store
          .chapterAudioUrl(e, chapters[i])
          .timeout(const Duration(seconds: 40),
              onTimeout: () => throw 'Trang web trả link âm thanh quá chậm.');
      _setPhase('Đã có link, đang mở file âm thanh…');
      await _p.stop();
      final local = await ExtAudioProxy.instance.wrap(url, e.source);
      await _p.setSourceUrl(local).timeout(const Duration(seconds: 30),
          onTimeout: () => throw 'Không mở được file âm thanh (quá 30 giây): $url');
      await _p.setPlaybackRate(speed);
      if (ms > 0) await _p.seek(Duration(milliseconds: ms));
      await _p.resume();
    } catch (err) {
      error = '$err';
      unawaited(_p.stop());
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void _setPhase(String v) {
    phase = v;
    phaseSince = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
  }

  Future<void> toggle() async {
    if (playing) {
      await _p.pause();
    } else if (item != null) {
      await _p.resume();
    }
  }

  Future<void> seek(Duration d) async {
    await _p.seek(d);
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
    await _p.setPlaybackRate(v);
    notifyListeners();
  }

  /// Dừng hẳn: lưu tiến độ rồi nhả trình phát. Muốn nghe lại phải vào lại truyện.
  Future<void> stop() async {
    await _save();
    await _p.stop();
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
