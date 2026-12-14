import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../vieneu/engine.dart';
import '../vieneu/model_store.dart';
import '../vieneu/text_frontend.dart';

class VieNeuVoiceInfo {
  const VieNeuVoiceInfo({
    required this.name,
    required this.tag,
    required this.description,
    required this.isCustom,
  });

  final String name;
  final String tag;
  final String description;
  final bool isCustom;
}

/// Giọng VieNeu v3 Turbo viết bằng Dart, dùng chung cho Android và iOS.
class VieNeuBridge {
  VieNeuBridge._();

  static const String prefVoiceKey = 'booknew_vieneu_voice';
  static const String defaultVoice = 'Hải Đăng';
  static const String notReady = 'Không khởi động được giọng VieNeu';
  static const String _cloneLater =
      'Nhân bản giọng bản Dart chưa làm xong (phần 4)';

  static final StreamController<Map<Object?, Object?>> _events =
      StreamController.broadcast();
  static Stream<Map<Object?, Object?>> get events => _events.stream;

  static final ModelStore _store = ModelStore();
  static VieNeuEngine? _engine;
  static Phonemizer? _phonemizer;
  static Map<String, dynamic>? _presets;
  static AudioPlayer? _player;
  static Completer<void>? _playing;
  static int _generation = 0;
  static Future<void> _queue = Future.value();

  static void _emit(String type, [Map<String, Object?> data = const {}]) =>
      _events.add({'type': type, ...data});

  static Map<Object?, Object?> _model(String phase, double progress,
          String text) =>
      {'phase': phase, 'progress': progress, 'text': text};

  static Future<Map<Object?, Object?>> _status() async => await _store.isReady()
      ? _model('ready', 1, 'VieNeu v3 Turbo đã sẵn sàng')
      : _model('notDownloaded', 0, 'Chưa tải mô hình VieNeu v3 Turbo');

  static Future<T?> call<T>(String method,
      [Map<String, Object?>? args]) async {
    final a = args ?? const <String, Object?>{};
    switch (method) {
      case 'status':
        return await _status() as T;
      case 'download':
        if (!_store.isDownloading) unawaited(_download());
      case 'cancelDownload':
        _store.cancel();
        _emit('model', {'model': await _status()});
      case 'deleteModels':
        await _stop();
        await _queue;
        await _engine?.close();
        _engine = null;
        await _store.delete();
        _emit('model', {'model': await _status()});
      case 'stop':
        await _stop();
      case 'preview':
      case 'speak':
        if (a['draft'] == true) _fail(_cloneLater);
        if (!await _store.isReady()) {
          _fail('Hãy tải mô hình VieNeu trong mục Studio trước');
        }
        await _stop();
        final generation = _generation;
        // Chạy nối tiếp để hai lượt đọc không dùng mô hình cùng lúc.
        _queue = _queue.then((_) => method == 'preview'
            ? _preview(a, generation)
            : _speak(a, generation));
      default:
        _fail(_cloneLater);
    }
    return null;
  }

  static Never _fail(String message) =>
      throw PlatformException(code: 'vieneu', message: message);

  static Future<void> _download() async {
    try {
      _emit('model',
          {'model': _model('downloading', 0, 'Đang kết nối máy chủ…')});
      await _store.download((p, text) =>
          _emit('model', {'model': _model('downloading', p, text)}));
      _emit('model', {'model': await _status()});
    } catch (e) {
      // Bấm "Hủy tải" cũng làm đứt kết nối: khi đó không báo lỗi.
      _emit('model', {
        'model': await _store.isReady() || e is! HttpException
            ? await _status()
            : _model('error', 0, e.message)
      });
    }
  }

  static Future<Map<String, dynamic>> _voicePresets() async {
    if (_presets != null) return _presets!;
    final text = await rootBundle
        .loadString('assets/vieneu_turbo/voices_v3_turbo.json');
    return _presets = (jsonDecode(text) as Map<String, dynamic>)['presets']
        as Map<String, dynamic>;
  }

  static Future<List<VieNeuVoiceInfo>> voices() async {
    final presets = await _voicePresets();
    final names = presets.keys.toList()
      ..sort((a, b) => ((presets[a]['featured'] as int?) ?? 99)
          .compareTo((presets[b]['featured'] as int?) ?? 99));
    return [
      for (final n in names)
        VieNeuVoiceInfo(
          name: n,
          tag: presets[n]['gender'] == 'female' ? 'Nữ' : 'Nam',
          description: (presets[n]['description'] as String?) ?? '',
          isCustom: false,
        ),
    ];
  }

  static Future<VoiceData> _voice(String? name) async {
    final presets = await _voicePresets();
    final v = (presets[name] ?? presets[defaultVoice]) as Map<String, dynamic>;
    final rows = (v['ref_codes'] ?? v['codes']) as List<dynamic>;
    final codes = <int>[];
    for (final row in rows) {
      if (row is List) {
        codes.addAll(row.cast<int>());
      } else {
        codes.add(row as int);
      }
    }
    return VoiceData(
      Float32List.fromList([
        for (final x in v['speaker_emb'] as List<dynamic>) (x as num).toDouble()
      ]),
      codes,
      codes.length ~/ 16,
    );
  }

  static Future<void> _prepare() async {
    _phonemizer ??= Phonemizer(Phonemizer.parseEnglish(
        await rootBundle.loadString('assets/vieneu_turbo/eng_us.txt')));
    _engine ??= await VieNeuEngine.load((await _store.directory()).path);
  }

  /// Tạo một file WAV cho một cụm chữ; null nếu đã bị dừng.
  static Future<File?> _render(
      String chunk, VoiceData voice, int generation, int index) async {
    bool cancelled() => generation != _generation;
    final phonemes = _phonemizer!.phonemize(chunk);
    if (phonemes.isEmpty || cancelled()) return null;
    final wave = await _engine!
        .synthesize(phonemes, voice, seed: 42 + index, cancelled: cancelled);
    if (wave.isEmpty || cancelled()) return null;
    final pause = RegExp(r'[.!?]$').hasMatch(chunk) ? 280 : 140;
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/vieneu_${generation}_$index.wav');
    return file.writeAsBytes(encodeWav(wave, pauseMs: pause));
  }

  static Future<void> _play(File file, double speed, int generation) async {
    if (generation != _generation) return;
    final player = _player ??= AudioPlayer();
    final done = _playing = Completer<void>();
    final sub = player.onPlayerComplete.listen((_) {
      if (!done.isCompleted) done.complete();
    });
    try {
      await player.play(DeviceFileSource(file.path));
      await player.setPlaybackRate(speed.clamp(0.6, 1.6).toDouble());
      await done.future;
    } finally {
      await sub.cancel();
      if (await file.exists()) await file.delete();
    }
  }

  static Future<void> _stop() async {
    _generation++;
    final done = _playing;
    if (done != null && !done.isCompleted) done.complete();
    await _player?.stop();
  }

  static Future<void> _preview(Map<String, Object?> a, int generation) async {
    try {
      _emit('synthesizing', {'value': true});
      await _prepare();
      final name = a['voice'] as String? ?? defaultVoice;
      final text = (a['text'] as String?) ??
          'Xin chào, đây là giọng đọc sách chạy hoàn toàn trên máy của bạn.';
      final voice = await _voice(name);
      final speed = (a['speed'] as num?)?.toDouble() ?? 1.0;
      var i = 0;
      for (final chunk in splitIntoChunks(normalizeText(text))) {
        final watch = Stopwatch()..start();
        final file = await _render(chunk, voice, generation, i++);
        if (file == null) continue;
        final audio = (await file.length() - 44) / 96000;
        _emit('info', {
          'message': 'Tạo ${audio.toStringAsFixed(1)} giây âm thanh mất '
              '${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} giây'
        });
        await _play(file, speed, generation);
      }
      if (generation == _generation) _emit('previewDone');
    } catch (e) {
      _emit('error', {'message': 'Lỗi giọng VieNeu: $e'});
    } finally {
      _emit('synthesizing', {'value': false});
    }
  }

  static Future<void> _speak(Map<String, Object?> a, int generation) async {
    final token = a['token'];
    try {
      await _prepare();
      final voice = await _voice(a['voice'] as String?);
      final speed = (a['speed'] as num?)?.toDouble() ?? 1.0;
      final paragraphs = (a['paragraphs'] as List<Object?>).cast<String>();
      final jobs = <(int, String)>[
        for (var p = (a['start'] as int?) ?? 0; p < paragraphs.length; p++)
          for (final c in splitIntoChunks(normalizeText(paragraphs[p])))
            (p, c),
      ];
      var announced = -1;
      Future<File?>? next;
      for (var i = 0; i < jobs.length && generation == _generation; i++) {
        final file =
            await (next ?? _render(jobs[i].$2, voice, generation, i));
        // Tạo sẵn cụm kế tiếp trong lúc đang phát cụm này.
        next = i + 1 < jobs.length
            ? _render(jobs[i + 1].$2, voice, generation, i + 1)
            : null;
        next?.ignore();
        if (file == null) continue;
        if (jobs[i].$1 != announced) {
          announced = jobs[i].$1;
          _emit('paragraph', {'index': announced, 'token': token});
        }
        await _play(file, speed, generation);
      }
      await next?.catchError((Object _) => null);
      if (generation == _generation) _emit('chapterDone', {'token': token});
    } catch (e) {
      _emit('error', {'message': 'Lỗi giọng VieNeu: $e', 'token': token});
    }
  }
}
