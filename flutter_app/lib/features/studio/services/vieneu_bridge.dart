import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../vieneu/cloner.dart';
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
  /// Giọng nhân bản vừa tạo, chưa bấm lưu.
  static Map<String, dynamic>? _draft;
  static TextNormalizer? _normalizer;
  static Completer<void>? _wake;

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
        if (a['draft'] == true && _draft == null) _fail('Chưa có bản nháp');
        if (!await _store.isReady()) {
          _fail('Hãy tải mô hình VieNeu trong mục Studio trước');
        }
        await _stop();
        final generation = _generation;
        // Chạy nối tiếp để hai lượt đọc không dùng mô hình cùng lúc.
        _queue = _queue.then((_) => method == 'preview'
            ? _preview(a, generation)
            : _speak(a, generation));
      case 'clone':
        await _clone(a);
      case 'saveClone':
        return await _saveClone(a) as T;
      case 'deleteVoice':
        final store = await _customStore();
        final all = await store.load()
          ..remove(a['name']);
        await store.save(all);
    }
    return null;
  }

  static Future<CustomVoices> _customStore() async {
    final dir = await getApplicationSupportDirectory();
    return CustomVoices(File('${dir.path}/vieneu_custom_voices.json'));
  }

  static Future<void> _clone(Map<String, Object?> a) async {
    try {
      if (!await _store.isReady()) {
        _fail('Hãy tải mô hình VieNeu trước khi nhân bản giọng');
      }
      final dir = (await _store.directory()).path;
      var missing = false;
      for (final name in kCloneFiles.keys) {
        if (!await File('$dir/$name').exists()) missing = true;
      }
      if (missing) {
        if (_store.isDownloading) _fail('Đang tải mô hình, chờ một chút');
        await _store.download(
            (_, text) => _emit('clone', {'text': text}), kCloneFiles);
      }
      _emit('clone', {'text': 'Đang phân tích giọng…'});
      await _stop();
      final job = _queue
          .then((_) => cloneVoice(dir, a['path'] as String, a['denoise'] == true));
      _queue = job.then((_) {}, onError: (Object _) {});
      _draft = await job;
    } on PlatformException {
      rethrow;
    } on FormatException catch (e) {
      _fail(e.message);
    } catch (e) {
      _fail('Không nhân bản được giọng: $e');
    }
  }

  static Future<String> _saveClone(Map<String, Object?> a) async {
    final draft = _draft;
    if (draft == null) _fail('Chưa có bản nháp để lưu');
    final store = await _customStore();
    final all = await store.load();
    final presets = await _voicePresets();
    var base = (a['name'] as String? ?? '').trim();
    if (base.isEmpty) base = 'Giọng của tôi';
    var name = base;
    for (var i = 2; presets.containsKey(name) || all.containsKey(name); i++) {
      name = '$base $i';
    }
    all[name] = {
      ...draft,
      'description': (a['description'] as String?) ?? 'Giọng nhân bản',
    };
    await store.save(all);
    _draft = null;
    return name;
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
      for (final e in (await (await _customStore()).load()).entries)
        VieNeuVoiceInfo(
          name: e.key,
          tag: 'Tự tạo',
          description: (e.value['description'] as String?) ?? '',
          isCustom: true,
        ),
    ];
  }

  static Future<VoiceData> _voice(String? name, {bool draft = false}) async {
    final presets = await _voicePresets();
    final custom = await (await _customStore()).load();
    final v = (draft ? _draft : null) ??
        (custom[name] ?? presets[name] ?? presets[defaultVoice])
            as Map<String, dynamic>;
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
    _normalizer ??= TextNormalizer(
        await rootBundle.loadString('assets/vieneu_turbo/brands.tsv'));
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

  static Future<void> _play(File file, double speed, int generation,
      {bool delete = true}) async {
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
      if (delete && await file.exists()) await file.delete();
    }
  }

  static Future<void> _stop() async {
    _generation++;
    final done = _playing;
    if (done != null && !done.isCompleted) done.complete();
    _signal();
    await _player?.stop();
  }

  static void _signal() {
    _wake?.complete();
    _wake = null;
  }

  static Future<void> _changed() => (_wake ??= Completer<void>()).future;

  static Future<void> _preview(Map<String, Object?> a, int generation) async {
    try {
      _emit('synthesizing', {'value': true});
      await _prepare();
      final draft = a['draft'] == true;
      final name = a['voice'] as String? ?? defaultVoice;
      final text = (a['text'] as String?) ??
          'Xin chào, đây là giọng đọc sách chạy hoàn toàn trên máy của bạn.';
      final speed = (a['speed'] as num?)?.toDouble() ?? 1.0;
      // Câu nghe thử mặc định được giữ lại: lần bấm sau phát ngay.
      final temp = await getTemporaryDirectory();
      final keep = !draft &&
          a['text'] == null &&
          (await _voicePresets()).containsKey(name);
      final cache = File('${temp.path}/vieneu_preview_${name.hashCode}.wav');
      if (keep && await cache.exists()) {
        await _play(cache, speed, generation, delete: false);
      } else {
        final voice = await _voice(name, draft: draft);
        var i = 0;
        for (final chunk in splitIntoChunks(_normalizer!.normalize(text))) {
          final watch = Stopwatch()..start();
          var file = await _render(chunk, voice, generation, i++);
          if (file == null) continue;
          final audio = (await file.length() - 44) / 96000;
          _emit('info', {
            'message': 'Tạo ${audio.toStringAsFixed(1)} giây âm thanh mất '
                '${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} giây'
          });
          if (keep && i == 1) file = await file.rename(cache.path);
          await _play(file, speed, generation, delete: file.path != cache.path);
        }
      }
      if (generation == _generation) _emit('previewDone');
    } catch (e) {
      _emit('error', {'message': 'Lỗi giọng VieNeu: $e'});
    } finally {
      _emit('synthesizing', {'value': false});
    }
  }

  /// Một luồng tạo trước tối đa [_ahead] cụm, một luồng phát lần lượt.
  static const int _ahead = 4;

  static Future<void> _speak(Map<String, Object?> a, int generation) async {
    final token = a['token'];
    final ready = Queue<(int, File)>();
    var finished = false;
    var closed = false;
    Object? failure;
    Future<void>? producer;
    try {
      await _prepare();
      final voice = await _voice(a['voice'] as String?);
      final speed = (a['speed'] as num?)?.toDouble() ?? 1.0;
      final paragraphs = (a['paragraphs'] as List<Object?>).cast<String>();
      final start = (a['start'] as int?) ?? 0;
      Future<void> produce() async {
        var index = 0;
        try {
          for (var p = start; p < paragraphs.length; p++) {
            for (final chunk in splitIntoChunks(
                _normalizer!.normalize(paragraphs[p]),
                quickStart: index == 0)) {
              while (ready.length >= _ahead &&
                  generation == _generation &&
                  !closed) {
                await _changed();
              }
              if (generation != _generation || closed) return;
              final file = await _render(chunk, voice, generation, index++);
              if (file != null) {
                ready.add((p, file));
                _signal();
              }
            }
          }
        } catch (e) {
          failure = e;
        } finally {
          finished = true;
          _signal();
        }
      }

      producer = produce();
      var announced = -1;
      while (generation == _generation) {
        if (ready.isEmpty) {
          if (finished) break;
          await _changed();
          continue;
        }
        final (paragraph, file) = ready.removeFirst();
        _signal();
        if (paragraph != announced) {
          announced = paragraph;
          _emit('paragraph', {'index': paragraph, 'token': token});
        }
        await _play(file, speed, generation);
      }
      await producer;
      if (failure != null) throw failure!;
      if (generation == _generation) _emit('chapterDone', {'token': token});
    } catch (e) {
      _emit('error', {'message': 'Lỗi giọng VieNeu: $e', 'token': token});
    } finally {
      closed = true;
      _signal();
      await producer;
      for (final (_, file) in ready) {
        if (await file.exists()) await file.delete();
      }
    }
  }
}
