import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:path_provider/path_provider.dart';

import '../kokoro/en_text.dart';
import '../kokoro/kokoro.dart';
import '../kokoro/zh_text.dart';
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

  /// Tên hiện trên màn hình.
  String get label => isKokoroVoice(name) ? kokoroVoiceName(name) : name;
}

/// Một câu/vế cần đọc: [show] là chữ trên trang (để bôi), [say] là chữ đem đọc.
class VieNeuUnit {
  const VieNeuUnit({
    required this.offset,
    required this.show,
    required this.say,
    this.voice,
  });

  final int offset;
  final String show;
  final String say;

  /// Giọng riêng cho câu này; null = giọng dẫn truyện.
  final String? voice;
}

/// Một chương nối tiếp, được tạo sẵn để sang chương không phải chờ.
class VieNeuChapter {
  const VieNeuChapter({required this.paragraphs, required this.unitsFor});

  final List<String> paragraphs;
  final Future<List<VieNeuUnit>> Function(int) unitsFor;
}

class _Clip {
  _Clip(this.chapter, this.paragraph, this.unit, this.file, this.seconds);

  /// null = chương đang đọc lúc bấm nghe.
  final VieNeuChapter? chapter;
  final int paragraph;
  final VieNeuUnit unit;
  final File file;
  final double seconds;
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
  static final Map<String, KokoroStore> _kokoroStores = {
    for (final l in kKokoroVoices.keys) l: KokoroStore(l),
  };
  static KokoroEngine? _kokoro;
  static ChineseG2p? _chinese;
  static VieNeuEngine? _engine;
  static Phonemizer? _phonemizer;
  static Map<String, dynamic>? _presets;
  static AudioPlayer? _player;
  static Completer<void>? _playing;
  static int _generation = 0;

  /// Chỉ khi màn đọc sách đang mở (và sáng màn hình) mới hỏi vị trí liên tục
  /// để bôi chữ. Ở ngoài màn đọc hoặc nghe nền thì chỉ hỏi thưa để đổi đoạn/chương.
  static bool _wordTracking = false;
  static void Function()? _wakeTicker;
  static void setWordTracking(bool on) {
    _wordTracking = on;
    if (on) _wakeTicker?.call();
  }
  static Future<void> _queue = Future.value();

  /// Số luồng CPU khi tạo giọng (2 hoặc 3). Đổi thì nạp lại mô hình ở lần đọc sau.
  static int _threads = 2;
  static void setThreads(int n) {
    n = n.clamp(2, 3).toInt();
    if (n == _threads) return;
    _threads = n;
    if (_engine != null) releaseEngine();
  }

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
      case 'kokoroStatus':
        return await _kokoroStatus(a['lang'] as String) as T;
      case 'kokoroDownload':
        // Hai gói chung tệp mô hình: mỗi lúc chỉ tải một gói.
        if (!_kokoroStores.values.any((s) => s.isDownloading)) {
          unawaited(_downloadKokoro(a['lang'] as String));
        }
      case 'kokoroCancel':
        _kokoroStores[a['lang']]!.cancel();
        await _emitKokoro(a['lang'] as String);
      case 'kokoroDelete':
        await _stop();
        await _queue;
        await _kokoro?.close();
        _kokoro = null;
        await _kokoroStores[a['lang']]!.delete();
        for (final l in kKokoroVoices.keys) {
          await _emitKokoro(l);
        }
      case 'status':
        return await _status() as T;
      case 'download':
        if (!_store.isDownloading) unawaited(_download());
      case 'fullOnDisk':
        return await _store.fullOnDisk() as T;
      case 'int8OnDisk':
        return await _store.int8OnDisk() as T;
      case 'deleteVariant':
        // Gỡ đúng gói được chọn; gói đang dùng thì dừng và đóng mô hình trước.
        final wantInt8 = a['int8'] == true;
        if (wantInt8 == await _store.int8()) {
          await _stop();
          await _queue;
          await _engine?.close();
          _engine = null;
          await _store.delete();
          _emit('model', {'model': await _status()});
        } else if (wantInt8) {
          await _store.deleteInt8();
        } else {
          await _store.deleteFull();
        }
      case 'deleteFull':
        // Chỉ gỡ khi đang dùng bản int8, để không xóa bản đang chạy.
        if (await _store.int8()) await _store.deleteFull();
      case 'getInt8':
        return await _store.int8() as T;
      case 'setInt8':
        if (_store.isDownloading) _store.cancel();
        await _stop();
        await _queue;
        await _engine?.close();
        _engine = null;
        await _store.setInt8(a['value'] == true);
        _emit('model', {'model': await _status()});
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
        if (isKokoroVoice(a['voice'] as String?) && a['draft'] != true) {
          if (!await kokoroReady(voiceLanguage(a['voice'] as String?))) {
            _fail('Hãy tải gói giọng này trong mục Studio trước');
          }
        } else if (!await _store.isReady()) {
          _fail('Hãy tải mô hình VieNeu trong mục Studio trước');
        }
        await _stop();
        final generation = _generation;
        // Chạy nối tiếp để hai lượt đọc không dùng mô hình cùng lúc.
        _queue = _queue
            .then((_) => method == 'preview'
                ? _preview(a, generation)
                : _speak(a, generation))
            .whenComplete(_scheduleRelease);
      case 'clone':
        await _clone(a);
        // Tạo sẵn câu nghe thử của bản nháp để bấm là phát.
        _prerender(null, draft: true);
      case 'warmup':
        final voice = a['voice'] as String?;
        if (!isKokoroVoice(voice) && await _store.isReady()) {
          _prerender(voice ?? defaultVoice);
        }
      case 'saveClone':
        return await _saveClone(a) as T;
      case 'deleteVoice':
        final store = await _customStore();
        final all = await store.load()
          ..remove(a['name']);
        await _dropPreview(a['name'] as String?);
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
      final wav = await _asWav(a['path'] as String);
      final job =
          _queue.then((_) => cloneVoice(dir, wav, a['denoise'] == true));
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

  /// Tệp WAV giữ nguyên; định dạng khác nhờ Android giải mã sang WAV.
  static Future<String> _asWav(String path) async {
    final head = await File(path).openRead(0, 12).fold<List<int>>(
        <int>[], (all, part) => all..addAll(part));
    if (head.length >= 12 && String.fromCharCodes(head, 0, 4) == 'RIFF') {
      return path;
    }
    final temp = await getTemporaryDirectory();
    try {
      // [KOTLIN-IOS-2] Gọi mã Kotlin trong MainActivity.kt.
      final out = await const MethodChannel('booknew/audio')
          .invokeMethod<String>('toWav',
              {'input': path, 'output': '${temp.path}/vieneu_sample.wav'});
      return out!;
    } on MissingPluginException {
      _fail('Máy này chỉ nhận giọng mẫu WAV');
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
    await _dropPreview(name);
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
      // Tải xong gói này thì tự gỡ gói còn lại cho đỡ chiếm máy.
      if (await _store.isReady()) {
        if (await _store.int8()) {
          await _store.deleteFull();
        } else {
          await _store.deleteInt8();
        }
      }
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

  static Future<bool> kokoroReady(String language) async {
    try {
      return await _kokoroStores[language]?.isReady() ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<Object?, Object?>> _kokoroStatus(String language) async {
    final store = _kokoroStores[language]!;
    return await store.isReady()
        ? _model('ready', 1, 'Giọng đã sẵn sàng')
        : store.isDownloading
            ? _model('downloading', 0, 'Đang tải…')
            : _model('notDownloaded', 0, 'Chưa tải gói giọng');
  }

  static Future<void> _emitKokoro(String language,
          [Map<Object?, Object?>? model]) async =>
      _emit('kokoro',
          {'lang': language, 'model': model ?? await _kokoroStatus(language)});

  static Future<void> _downloadKokoro(String language) async {
    final store = _kokoroStores[language]!;
    try {
      await _emitKokoro(
          language, _model('downloading', 0, 'Đang kết nối máy chủ…'));
      await store.download((p, text) => unawaited(
          _emitKokoro(language, _model('downloading', p, text))));
      await _emitKokoro(language);
    } catch (e) {
      await _emitKokoro(
          language,
          await store.isReady() || e is! HttpException
              ? null
              : _model('error', 0, e.message));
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

  static const String _sample =
      'Xin chào, đây là giọng đọc sách chạy hoàn toàn trên máy của bạn.';

  static Future<File> _previewFile(String? name, bool draft) async {
    final temp = await getTemporaryDirectory();
    return File(
        '${temp.path}/vieneu_preview_${draft ? 'draft' : name.hashCode}.wav');
  }

  static Future<void> _dropPreview(String? name) async {
    final cache = await _previewFile(name, false);
    if (await cache.exists()) await cache.delete();
  }

  static const _kokoroSamples = {
    'en': 'Hello, this is the English reading voice running on your phone.',
    'zh': '你好，这是在你手机上运行的中文朗读声音。',
  };

  /// Một câu bằng Kokoro -> file WAV 48 kHz như VieNeu.
  static Future<File?> _renderKokoro(
      String text, String voice, int generation, int index) async {
    final phonemes = voiceLanguage(voice) == 'zh'
        ? _chinese!.phonemes(text, _phonemizer!.english)
        : englishPhonemes(text, _phonemizer!.english);
    final raw = <Float32List>[];
    for (final tokens in kokoroTokens(phonemes)) {
      if (generation != _generation) return null;
      raw.add(await _kokoro!.synthesize(tokens, voice));
    }
    if (raw.isEmpty || generation != _generation) return null;
    final pause = RegExp(r'[.!?…。！？]["”’»」』）)]*$').hasMatch(text.trimRight())
        ? 220
        : 90;
    final bytes = await Isolate.run(() {
      final all = Float32List(raw.fold<int>(0, (n, w) => n + w.length));
      var at = 0;
      for (final w in raw) {
        all.setAll(at, w);
        at += w.length;
      }
      return encodeWav(all, pauseMs: pause);
    });
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/vieneu_${generation}_$index.wav');
    return file.writeAsBytes(bytes);
  }

  /// Nạp mô hình và tạo sẵn câu nghe thử ở nền.
  static void _prerender(String? name, {bool draft = false}) {
    _queue = _queue.then((_) async {
      try {
        final cache = await _previewFile(name, draft);
        if (draft && await cache.exists()) await cache.delete();
        // Đang dùng giọng Anh thì không nạp chen mô hình Việt chỉ để làm nóng.
        if (_kokoro != null) return;
        await _prepare();
        if (await cache.exists()) return;
        final file = await _renderAll(
            _sample, await _voice(name, draft: draft), _generation, -1,
            keep: true);
        if (file != null) await file.rename(cache.path);
      } catch (_) {}
    }).whenComplete(_scheduleRelease);
  }

  /// Tạo một file WAV cho cả câu (có thể gồm nhiều cụm).
  static Future<File?> _renderAll(
      String text, VoiceData voice, int generation, int index,
      {bool keep = false}) async {
    // [keep]: câu tạo sẵn ngắn, để chạy xong kể cả khi có lệnh dừng.
    bool cancelled() => !keep && generation != _generation;
    final raw = <Float32List>[];
    final punct = <bool>[];
    var i = 0;
    for (final chunk in splitIntoChunks(_normalizer!.normalize(text),
        compounds: _compounds ?? const {})) {
      final phonemes = _phonemizer!.phonemize(chunk);
      if (phonemes.isEmpty || cancelled()) continue;
      final wave = await _engine!.synthesize(phonemes, voice,
          seed: 42 + index + i++, cancelled: cancelled, cancellable: !keep);
      if (wave.isEmpty) continue;
      raw.add(wave);
      // Câu có dấu phẩy, dấu chấm bên trong thì giữ nguyên nhịp nghỉ.
      punct.add(RegExp(r'[,.;:!?…\-]\s').hasMatch(chunk.trim()));
    }
    if (raw.isEmpty || cancelled()) return null;
    final end = text.trimRight();
    final pause = RegExp(r'[.!?…]["”’»)]*$').hasMatch(end) ? 220 : 90;
    // Cắt lặng, ghép, mã hóa WAV là việc nặng: làm ở luồng riêng để giao
    // diện (animation) và giọng đọc không tranh nhau một luồng.
    final bytes = await Isolate.run(() {
      final waves = <Float32List>[];
      var total = 0;
      for (var k = 0; k < raw.length; k++) {
        final trimmed = trimSilence(raw[k]);
        waves.add(punct[k] ? trimmed : tightenPauses(trimmed));
        total += waves.last.length;
      }
      final all = Float32List(total);
      var at = 0;
      for (final w in waves) {
        all.setAll(at, w);
        at += w.length;
      }
      return encodeWav(all, pauseMs: pause);
    });
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/vieneu_${generation}_$index.wav');
    return file.writeAsBytes(bytes);
  }

  static Set<String>? _compounds;

  static Set<String> _parseWords(String text) => text
      .split('\n')
      .map((l) => l.trim().toLowerCase())
      .where((l) => l.isNotEmpty)
      .toSet();

  static Timer? _idle;

  /// Mô hình giọng chiếm vài trăm MB RAM: bỏ khỏi bộ nhớ khi để không.
  static void _scheduleRelease() {
    _idle?.cancel();
    if (_engine != null || _kokoro != null) {
      _idle = Timer(const Duration(minutes: 4), releaseEngine);
    }
  }

  /// Máy báo thiếu RAM: nhả mô hình ngay nếu đang không đọc.
  static void releaseIfIdle() {
    if (_idle?.isActive ?? false) releaseEngine();
  }

  /// Xếp sau các việc đang đọc nên không ngắt giữa chừng; lần đọc sau tự nạp lại.
  static void releaseEngine() {
    _idle?.cancel();
    _queue = _queue.then((_) async {
      final engine = _engine;
      final kokoro = _kokoro;
      _engine = null;
      _kokoro = null;
      try {
        await engine?.close();
        await kokoro?.close();
      } catch (_) {}
    });
  }

  static Future<void> _prepare({bool kokoro = false}) async {
    _idle?.cancel();
    // Hai từ điển vài MB: phân tích ở luồng phụ, không làm đơ màn hình.
    _compounds ??= await compute(
        _parseWords, await rootBundle.loadString('assets/vi_words.txt'));
    _normalizer ??= TextNormalizer(
        await rootBundle.loadString('assets/vieneu_turbo/brands.tsv'));
    _phonemizer ??= Phonemizer(await compute(Phonemizer.parseEnglish,
        await rootBundle.loadString('assets/vieneu_turbo/eng_us.txt')));
    // Chỉ giữ một mô hình trong RAM.
    if (kokoro) {
      await _engine?.close();
      _engine = null;
      _chinese ??= await compute(ChineseG2p.parse, [
        for (final name in ['chars', 'words', 'syllables'])
          await rootBundle.loadString('assets/zh/$name.tsv'),
      ]);
      _kokoro ??= await KokoroEngine.load(
          (await _kokoroStores['en']!.directory()).path,
          threads: _threads);
    } else {
      await _kokoro?.close();
      _kokoro = null;
      _engine ??= await VieNeuEngine.load(
          (await _store.directory()).path,
          threads: _threads);
    }
  }

  static Future<void> _play(File file, double speed, int generation,
      {bool delete = true, void Function()? onStart}) async {
    if (generation != _generation) return;
    final player = _player ??= AudioPlayer();
    final done = _playing = Completer<void>();
    final sub = player.onPlayerComplete.listen((_) {
      if (!done.isCompleted) done.complete();
    });
    try {
      await player.play(DeviceFileSource(file.path));
      await player.setPlaybackRate(speed.clamp(0.6, 1.6).toDouble());
      onStart?.call();
      await done.future;
    } finally {
      await sub.cancel();
      if (delete && await file.exists()) await file.delete();
    }
  }

  /// Luồng âm thanh liền mạch bên Android (null trên máy khác).
  // [KOTLIN-IOS-4] Gọi mã Kotlin trong VieNeuNative.kt.
  static const _audio = MethodChannel('booknew/vieneu_audio');

  static Future<void> _stopStream() async {
    if (!Platform.isAndroid) return;
    try {
      await _audio.invokeMethod<void>('stop');
    } catch (_) {}
  }

  static Future<void> _stop() async {
    _generation++;
    final done = _playing;
    if (done != null && !done.isCompleted) done.complete();
    _signal();
    await VieNeuEngine.cancelNative();
    await _stopStream();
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
      final draft = a['draft'] == true;
      final name = a['voice'] as String? ?? defaultVoice;
      final speed = (a['speed'] as num?)?.toDouble() ?? 1.0;
      final custom = a['text'] as String?;
      final kokoro = !draft && isKokoroVoice(name);
      final cache = await _previewFile(name, draft);
      if (custom == null && await cache.exists()) {
        await _play(cache, speed, generation, delete: false);
      } else {
        await _prepare(kokoro: kokoro);
        final watch = Stopwatch()..start();
        var file = kokoro
            ? await _renderKokoro(
                custom ?? _kokoroSamples[voiceLanguage(name)]!,
                name!,
                generation,
                0)
            : await _renderAll(custom ?? _sample,
                await _voice(name, draft: draft), generation, 0);
        if (file != null) {
          final audio = (await file.length() - 44) / 96000;
          _emit('info', {
            'message': 'Tạo ${audio.toStringAsFixed(1)} giây âm thanh mất '
                '${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} giây'
          });
          if (custom == null) file = await file.rename(cache.path);
          await _play(file, speed, generation, delete: custom != null);
        }
      }
      if (generation == _generation) _emit('previewDone');
    } catch (e) {
      _emit('error', {'message': 'Lỗi giọng VieNeu: $e'});
    } finally {
      _emit('synthesizing', {'value': false});
    }
  }

  /// Bôi từng chữ: VieNeu không báo vị trí nên chia thời lượng theo độ dài chữ.
  static void Function(double) _wordsOf(_Clip clip, Object? token) {
    // Chữ Hán không có khoảng trắng: tô theo từng chữ.
    final words = RegExp(
            '[\u4E00-\u9FFF][，。！？；：、”」』）]*|[^\\s\u4E00-\u9FFF]+')
        .allMatches(clip.unit.show)
        .toList();
    final weights = [
      for (final w in words)
        4 +
            w[0]!.length +
            (RegExp(r'[,.;:!?…，。！？；：、]$').hasMatch(w[0]!) ? 6 : 0)
    ];
    final total = weights.fold<int>(0, (x, y) => x + y);
    var shown = -1;
    // Tệp có khoảng lặng ở đầu và đuôi, không tính vào thời gian đọc chữ.
    final ended = RegExp(r'[.!?…。！？]["”’»」』）)]*$').hasMatch(clip.unit.say.trimRight());
    final voiced =
        (clip.seconds - 0.1 - (ended ? 0.22 : 0.09)).clamp(0.2, clip.seconds + 0.2);
    return (double seconds) {
      if (words.isEmpty || clip.seconds <= 0) return;
      final at = (seconds - 0.04) / voiced * total;
      var i = 0;
      var sum = weights.first;
      while (i < words.length - 1 && sum <= at) {
        sum += weights[++i];
      }
      if (i == shown) return;
      shown = i;
      _emit('word', {
        'index': clip.paragraph,
        'start': clip.unit.offset + words[i].start,
        'end': clip.unit.offset + words[i].end,
        'token': token,
      });
    };
  }

  static Timer _trackWords(_Clip clip, double speed, Object? token) {
    final show = _wordsOf(clip, token);
    final watch = Stopwatch()..start();
    void tick() => show(watch.elapsedMicroseconds / 1e6 * speed);
    tick();
    return Timer.periodic(const Duration(milliseconds: 50), (_) => tick());
  }

  /// Một luồng tạo trước chừng này giây âm thanh (kể cả sang chương sau),
  /// một luồng phát lần lượt.
  static const double _aheadSeconds = 90;

  /// Tạo đủ [_aheadSeconds] thì nghỉ, đến khi còn dưới mức này mới tạo tiếp:
  /// CPU chạy một đợt rồi nghỉ hẳn một quãng thay vì chạy lai rai liên tục,
  /// máy có thời gian nguội.
  static const double _resumeBelowSeconds = 40;

  static double _seconds(Queue<_Clip> ready) =>
      ready.fold<double>(0, (sum, c) => sum + c.seconds);

  static Future<void> _speak(Map<String, Object?> a, int generation) async {
    final token = a['token'];
    final ready = Queue<_Clip>();
    var finished = false;
    var closed = false;
    Object? failure;
    Future<void>? producer;
    try {
      final narrator = a['voice'] as String? ?? defaultVoice;
      final language = voiceLanguage(narrator);
      final kokoro = language != 'vi';
      await _prepare(kokoro: kokoro);
      final voices = <String, VoiceData>{};
      final speed = ((a['speed'] as num?)?.toDouble() ?? 1.0).clamp(0.6, 1.6);
      var count = a['count'] as int;
      var unitsFor =
          a['unitsFor'] as Future<List<VieNeuUnit>> Function(int);
      final nextChapter = a['next'] as VieNeuChapter? Function()?;
      final start = (a['start'] as int?) ?? 0;
      Future<void> produce() async {
        var index = 0;
        var resting = false;
        VieNeuChapter? chapter;
        var from = start;
        try {
          while (true) {
            for (var p = from; p < count; p++) {
              for (final unit in await unitsFor(p)) {
                while (generation == _generation && !closed) {
                  final have = _seconds(ready);
                  if (have >= _aheadSeconds) {
                    resting = true;
                  } else if (have <= _resumeBelowSeconds) {
                    resting = false;
                  }
                  if (!resting) break;
                  await _changed();
                }
                if (generation != _generation || closed) return;
                // Giọng thoại phải cùng bộ với giọng dẫn truyện.
                final name = voiceLanguage(unit.voice) == language
                    ? unit.voice ?? narrator
                    : narrator;
                // Một câu tạo quá 45 giây là bị treo: báo lỗi để app tự đọc lại,
                // không để nút vẫn "đang phát" mà im lặng.
                final file = await (kokoro
                        ? _renderKokoro(unit.say, name, generation, index++)
                        : _renderAll(
                            unit.say,
                            voices[name] ??= await _voice(name),
                            generation,
                            index++))
                    .timeout(const Duration(seconds: 45));
                if (file != null) {
                  final seconds = (await file.length() - 44) / 96000;
                  ready.add(_Clip(chapter, p, unit, file, seconds));
                  _signal();
                }
              }
            }
            if (generation != _generation || closed) return;
            chapter = nextChapter?.call();
            if (chapter == null) return;
            count = chapter.paragraphs.length;
            unitsFor = chapter.unitsFor;
            from = 0;
          }
        } catch (e) {
          failure = e;
        } finally {
          finished = true;
          _signal();
        }
      }

      producer = produce();
      var stream = false;
      if (Platform.isAndroid) {
        try {
          stream = await _audio
                  .invokeMethod<bool>('start', {'speed': speed.toDouble()}) ??
              false;
        } catch (_) {}
      }
      if (stream) {
        await _playStream(
            ready, () => finished || generation != _generation, generation,
            token);
      } else {
        var announced = -1;
        VieNeuChapter? heard;
        while (generation == _generation) {
          if (ready.isEmpty) {
            if (finished) break;
            await _changed();
            continue;
          }
          final clip = ready.removeFirst();
          _signal();
          if (clip.chapter != heard) {
            heard = clip.chapter;
            announced = -1;
            _emit('chapter',
                {'paragraphs': heard!.paragraphs, 'token': token});
          }
          if (clip.paragraph != announced) {
            announced = clip.paragraph;
            _emit('paragraph', {'index': clip.paragraph, 'token': token});
          }
          Timer? words;
          try {
            await _play(clip.file, speed.toDouble(), generation,
                onStart: () =>
                    words = _trackWords(clip, speed.toDouble(), token));
          } finally {
            words?.cancel();
          }
        }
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
      for (final clip in ready) {
        if (await clip.file.exists()) await clip.file.delete();
      }
    }
  }

  /// Phát như app cũ: có câu nào là ghi nối ngay vào luồng âm thanh, trong lúc
  /// đó câu sau tiếp tục được tạo. Chữ được bôi theo vị trí đang phát thật.
  static Future<void> _playStream(Queue<_Clip> ready, bool Function() finished,
      int generation, Object? token) async {
    const rate = VieNeuEngine.sampleRate;
    final playing = <({_Clip clip, int from, void Function(double) words})>[];
    var written = 0;
    var announced = -1;
    VieNeuChapter? heard;
    var asking = false;

    Future<int> position() async =>
        await _audio.invokeMethod<int>('position') ?? 0;

    // Đang ở màn đọc sách: hỏi liên tục để bôi chữ mượt. Ngoài màn đọc, tắt
    // màn hình hoặc ra ngoài app: không bôi, chỉ hỏi thưa để đổi đoạn/chương.
    bool visible() {
      final state = WidgetsBinding.instance.lifecycleState;
      return _wordTracking &&
          (state == null || state == AppLifecycleState.resumed);
    }

    Timer? ticker;
    var stopped = false;
    // Tầng phát đứng (máy ngắt âm thanh, mất focus...) thì lệnh ghi bị chặn
    // mãi và nút vẫn báo đang phát: có dữ liệu chờ mà đầu phát đứng im lâu
    // thì báo lỗi để app tự đọc lại.
    final stall = Completer<void>();
    var lastHead = -1;
    var lastMoved = DateTime.now();
    Future<void> poll() async {
      if (asking || playing.isEmpty) return;
      asking = true;
      try {
        final head = await position();
        if (generation != _generation) return;
        if (head != lastHead || written - head < 2400) {
          lastHead = head;
          lastMoved = DateTime.now();
        } else if (!stall.isCompleted &&
            DateTime.now().difference(lastMoved).inSeconds >= 6) {
          stall.complete();
        }
        while (playing.length > 1 && head >= playing[1].from) {
          playing.removeAt(0);
        }
        if (playing.isEmpty || head < playing.first.from) return;
        final now = playing.first;
        if (now.clip.chapter != heard) {
          heard = now.clip.chapter;
          announced = -1;
          _emit('chapter', {'paragraphs': heard!.paragraphs, 'token': token});
        }
        if (now.clip.paragraph != announced) {
          announced = now.clip.paragraph;
          _emit('paragraph', {'index': announced, 'token': token});
        }
        if (visible()) now.words((head - now.from) / rate);
      } finally {
        asking = false;
      }
    }

    void schedule() {
      if (stopped) return;
      ticker = Timer(Duration(milliseconds: visible() ? 70 : 1200), () async {
        await poll();
        schedule();
    _wakeTicker = () {
      ticker?.cancel();
      schedule();
    };
      });
    }

    schedule();

    // Ghi sẵn vài chục giây xuống tầng phát (hàng đợi bên Kotlin chạy theo thứ
    // tự) để máy bận vài trăm mili giây cũng không đứt tiếng.
    const writeAhead = 12.0;
    final inFlight = Queue<({Future<void> done, double seconds})>();
    var inFlightSeconds = 0.0;

    try {
      // Câu mở đầu quá ngắn thì đợi thêm câu kế cho khỏi hụt.
      while (generation == _generation &&
          !finished() &&
          (ready.isEmpty ||
              (ready.length < 2 && ready.first.seconds < 2.2))) {
        await _changed();
      }
      while (generation == _generation) {
        if (stall.isCompleted) break;
        if (ready.isEmpty) {
          if (finished()) break;
          await Future.any([_changed(), stall.future]);
          continue;
        }
        final clip = ready.removeFirst();
        _signal();
        final bytes = await clip.file.readAsBytes();
        await clip.file.delete();
        final pcm = Uint8List.sublistView(bytes, 44);
        playing.add((clip: clip, from: written, words: _wordsOf(clip, token)));
        written += pcm.length ~/ 2;
        final seconds = pcm.length / 2 / rate;
        inFlight.add((
          done: _audio
              .invokeMethod<void>('write', {'pcm': pcm})
              .then((_) {}, onError: (_) {}),
          seconds: seconds,
        ));
        inFlightSeconds += seconds;
        // Chỉ chờ khi đã ghi trước quá nhiều.
        while (inFlightSeconds > writeAhead &&
            inFlight.isNotEmpty &&
            generation == _generation) {
          final oldest = inFlight.removeFirst();
          await Future.any([oldest.done, stall.future]);
          if (stall.isCompleted) break;
          inFlightSeconds -= oldest.seconds;
        }
        if (stall.isCompleted) break;
      }
      if (stall.isCompleted) {
        throw TimeoutException('Âm thanh bị đứng');
      }
      for (final w in inFlight) {
        await Future.any([w.done, stall.future]);
        if (stall.isCompleted) {
          throw TimeoutException('Âm thanh bị đứng');
        }
      }
      // Đợi phát nốt đuôi âm thanh.
      var last = -1;
      var still = 0;
      while (generation == _generation && still < 10) {
        final head = await position();
        if (head >= written - 1024) break;
        still = head == last ? still + 1 : 0;
        last = head;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    } finally {
      stopped = true;
      _wakeTicker = null;
      ticker?.cancel();
      if (generation == _generation) await _stopStream();
    }
  }
}
