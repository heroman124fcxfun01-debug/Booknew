import 'dart:async';
import 'dart:convert';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../library/models/library_models.dart' hide ReaderTranslationMode;
import '../../studio/services/vieneu_bridge.dart';
import '../models/reader_models.dart';
import '../../../services/background_keeper.dart';

/// Offline TTS, Word-Highlight Tracker, Pronunciation Dictionary, Story Character
/// Voice Casting, Sleep Timer, and Ambient Sound Controller for Advanced Reader.
class ReaderAudioController extends ChangeNotifier {
  ReaderAudioController({
    required this.bookId,
    required AdvancedReaderSettings initialSettings,
    this.onRequestNextChapter,
    this.onParagraphChanged,
    this.onError,
  }) : _settings = initialSettings;

  static const _uuid = Uuid();
  static const _keyPronunciation = 'reader_pronunciation_rules_v1';

  final String bookId;
  final VoidCallback? onRequestNextChapter;
  final ValueChanged<int>? onParagraphChanged;
  final ValueChanged<String>? onError;

  StreamSubscription<Map<Object?, Object?>>? _vieNeuSub;

  bool get _useVieNeu => _settings.ttsEngine == ReaderTtsEngine.vieNeuTurbo;

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _ambientPlayer = AudioPlayer();

  AdvancedReaderSettings _settings;
  AdvancedReaderSettings get settings => _settings;

  List<String> _paragraphs = const [];
  bool _isPlaying = false;
  bool get isPlaying => _isPlaying;

  bool _isPaused = false;
  bool get isPaused => _isPaused;

  int _activeParagraphIndex = -1;
  int get activeParagraphIndex => _activeParagraphIndex;

  int _wordStart = -1;
  int get wordStart => _wordStart;

  int _wordEnd = -1;
  int get wordEnd => _wordEnd;

  List<PronunciationRule> _pronunciationRules = [];
  List<PronunciationRule> get pronunciationRules =>
      List.unmodifiable(_pronunciationRules);

  List<DetectedStoryCharacter> _characters = [];
  List<DetectedStoryCharacter> get characters => List.unmodifiable(_characters);

  Timer? _sleepTimer;
  int _remainingSleepSeconds = 0;
  int get remainingSleepSeconds => _remainingSleepSeconds;

  bool _disposed = false;
  int _speakToken = 0;

  /// Được Trình đọc gán khi đang bật dịch, để đọc bản dịch.
  Future<String> Function(String)? translate;

  Future<String> _spoken(String text) async {
    final t = translate;
    if (t == null || text.trim().isEmpty) return text;
    try {
      return await t(text.trim());
    } catch (_) {
      return text;
    }
  }

  Future<void> initialize() async {
    await _loadPronunciationRules();
    try {
      _vieNeuSub = VieNeuBridge.events.listen(_onVieNeuEvent);
    } catch (_) {}
    try {
      await _tts.setLanguage('vi-VN');
      await _applyTtsParams();
      _tts.setProgressHandler((text, start, end, word) {
        if (_disposed || !_isPlaying) return;
        _wordStart = start;
        _wordEnd = end;
        notifyListeners();
      });
      _tts.setCompletionHandler(() {
        if (_disposed || !_isPlaying || _useVieNeu) return;
        _onCurrentParagraphCompleted();
      });
      _tts.setErrorHandler((_) {
        if (_disposed) return;
        _isPlaying = false;
        notifyListeners();
      });
    } catch (_) {}
  }

  void _onVieNeuEvent(Map<Object?, Object?> e) {
    if (_disposed || !_isPlaying || e['token'] != _speakToken) return;
    switch (e['type']) {
      case 'paragraph':
        _activeParagraphIndex = e['index'] as int;
        onParagraphChanged?.call(_activeParagraphIndex);
        notifyListeners();
      case 'chapterDone':
        if (onRequestNextChapter != null) {
          onRequestNextChapter!.call();
        } else {
          stop();
        }
      case 'error':
        _isPlaying = false;
        onError?.call((e['message'] as String?) ?? 'Lỗi giọng VieNeu');
        notifyListeners();
    }
  }

  Future<void> _speakWithVieNeu(int index) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await _tts.stop();
      final token = _speakToken;
      final texts = List<String>.from(_paragraphs);
      if (translate != null) {
        for (var i = index; i < texts.length; i++) {
          texts[i] = await _spoken(texts[i]);
          if (_disposed || token != _speakToken) return;
        }
      }
      await VieNeuBridge.call<void>('speak', {
        'paragraphs': texts.map(_applyPronunciationAndDialoguePrep).toList(),
        'start': index,
        'voice': prefs.getString(VieNeuBridge.prefVoiceKey),
        'speed': _settings.ttsSpeechRate * 2,
        'pauseMs': _settings.ttsParagraphPauseMs,
        'bookId': bookId,
        'token': _speakToken,
      });
    } catch (e) {
      _isPlaying = false;
      onError?.call(e is PlatformException
          ? (e.message ?? 'Không đọc được bằng VieNeu')
          : 'Không đọc được bằng VieNeu');
      notifyListeners();
    }
  }

  Future<void> _stopVieNeu() async {
    try {
      await VieNeuBridge.call<void>('stop');
    } catch (_) {}
  }

  Future<void> _loadPronunciationRules() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyPronunciation);
    if (raw == null) return;
    try {
      _pronunciationRules = (jsonDecode(raw) as List<dynamic>)
          .map((e) => PronunciationRule.fromJson(e as Map<String, dynamic>))
          .toList();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _persistPronunciationRules() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyPronunciation,
      jsonEncode(_pronunciationRules.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> addPronunciationRule({
    required String sourceWord,
    required String spokenAs,
    required bool isGlobal,
  }) async {
    final src = sourceWord.trim();
    final dst = spokenAs.trim();
    if (src.isEmpty || dst.isEmpty) return;
    _pronunciationRules = [
      PronunciationRule(
        id: _uuid.v4(),
        sourceWord: src,
        spokenAs: dst,
        isGlobal: isGlobal,
        bookId: isGlobal ? null : bookId,
      ),
      ..._pronunciationRules.where(
        (r) => !(r.sourceWord.toLowerCase() == src.toLowerCase() &&
            r.isGlobal == isGlobal &&
            r.bookId == (isGlobal ? null : bookId)),
      ),
    ];
    notifyListeners();
    await _persistPronunciationRules();
  }

  Future<void> deletePronunciationRule(String id) async {
    _pronunciationRules =
        _pronunciationRules.where((r) => r.id != id).toList();
    notifyListeners();
    await _persistPronunciationRules();
  }

  void updateChapterParagraphs(List<String> paragraphs, {bool autoPlay = false}) {
    _paragraphs = paragraphs;
    if (autoPlay && _paragraphs.isNotEmpty) {
      playFromParagraph(0);
    }
  }

  @override
  void notifyListeners() {
    BackgroundKeeper.set('reader', _isPlaying);
    super.notifyListeners();
  }

  Future<void> updateSettings(AdvancedReaderSettings next) async {
    final prevAmbient = _settings.ambientSound;
    final prevVol = _settings.ambientVolume;
    final prevSleep = _settings.sleepTimerMinutes;
    _settings = next;
    await _applyTtsParams();
    if (prevAmbient != next.ambientSound || prevVol != next.ambientVolume) {
      await _syncAmbientSound();
    }
    if (prevSleep != next.sleepTimerMinutes) {
      setSleepTimerMinutes(next.sleepTimerMinutes);
    }
    notifyListeners();
  }

  Future<void> _applyTtsParams() async {
    try {
      await _tts.setSpeechRate(_settings.ttsSpeechRate.clamp(0.2, 1.0));
      await _tts.setPitch(_settings.ttsPitch.clamp(0.6, 1.6));
      final lang = _settings.translationMode != ReaderTranslationMode.off
          ? const {
                'vi': 'vi-VN',
                'en': 'en-US',
                'zh': 'zh-CN',
                'ja': 'ja-JP'
              }[_settings.targetLanguage] ??
              'vi-VN'
          : _settings.ttsVoiceProfile.contains('English')
              ? 'en-US'
              : 'vi-VN';
      await _tts.setLanguage(lang);
    } catch (_) {}
  }

  String? _ambientKey;

  Future<void> _syncAmbientSound() async {
    try {
      Source? source;
      String? key;
      final sound = _settings.ambientSound;
      if (sound == ReaderAmbientSound.custom) {
        final path = await _customAmbientPath();
        if (path != null) {
          source = DeviceFileSource(path);
          key = path;
        }
      } else if (sound.assetKey != null) {
        key = sound.assetKey;
        source = AssetSource('ambient/ambient_${sound.assetKey}.mp3');
      }
      if (source == null || !_isPlaying) {
        _ambientKey = null;
        await _ambientPlayer.stop();
        return;
      }
      // Hạ nhỏ để nhạc luôn nằm dưới giọng đọc.
      final volume = (_settings.ambientVolume * 0.45).clamp(0.0, 1.0);
      if (key == _ambientKey) {
        await _ambientPlayer.setVolume(volume);
        await _ambientPlayer.resume();
        return;
      }
      _ambientKey = key;
      await _ambientPlayer.setReleaseMode(ReleaseMode.loop);
      await _ambientPlayer.play(source, volume: volume);
    } catch (_) {
      _ambientKey = null;
    }
  }

  Future<String?> _customAmbientPath() async {
    final prefs = await SharedPreferences.getInstance();
    final settings = prefs.getString('booknew_studio_settings_v1');
    final tracks = prefs.getString('booknew_custom_ambient_v1');
    if (settings == null || tracks == null) return null;
    final id = (jsonDecode(settings) as Map)['selectedCustomAmbientId'];
    for (final t in jsonDecode(tracks) as List) {
      if (t is Map && t['id'] == id) return t['filePath'] as String?;
    }
    return null;
  }

  void setSleepTimerMinutes(int minutes) {
    _sleepTimer?.cancel();
    if (minutes <= 0) {
      _remainingSleepSeconds = 0;
      notifyListeners();
      return;
    }
    _remainingSleepSeconds = minutes * 60;
    notifyListeners();
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_disposed) {
        t.cancel();
        return;
      }
      if (_remainingSleepSeconds <= 1) {
        t.cancel();
        _remainingSleepSeconds = 0;
        pause();
      } else {
        _remainingSleepSeconds--;
        notifyListeners();
      }
    });
  }

  /// Scans chapters for recurring character names around Vietnamese dialogue verbs.
  void scanCharacters(List<LibraryChapterContent> chapters) {
    final counts = <String, int>{};
    // \b của Dart không hiểu chữ có dấu (từng cắt "mỉm" thành tên "ỉm")
    final speakerRe = RegExp(
      r'(?<![\p{L}\p{M}])(\p{Lu}[\p{Ll}\p{M}]+(?:\s+\p{Lu}[\p{Ll}\p{M}]+){0,2})\s+(?:nói|hỏi|đáp|cười|mỉm|thì thầm|quát|bảo|nhắc|kể|nhắn|thở dài)',
      unicode: true,
    );
    const notNames = {'Tiếng', 'Rồi', 'Vừa', 'Hắn', 'Nàng', 'Anh', 'Cô', 'Ông', 'Bà', 'Nói', 'Lời'};
    for (final ch in chapters) {
      for (final p in ch.paragraphs) {
        for (final m in speakerRe.allMatches(p)) {
          final name = (m.group(1) ?? '').trim();
          if (name.length >= 2 && !notNames.contains(name)) {
            counts[name] = (counts[name] ?? 0) + 1;
          }
        }
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    _characters = sorted.take(12).toList().asMap().entries.map((entry) {
      final voice = kReaderVoiceProfiles[
          entry.key % kReaderVoiceProfiles.length];
      return DetectedStoryCharacter(
        name: entry.value.key,
        dialogueCount: entry.value.value,
        assignedVoice: voice,
      );
    }).toList();
    notifyListeners();
  }

  void assignVoiceToCharacter(String name, String voice) {
    _characters = _characters
        .map((c) => c.name == name ? c.copyWith(assignedVoice: voice) : c)
        .toList();
    notifyListeners();
  }

  String _applyPronunciationAndDialoguePrep(String raw) {
    var out = raw;
    for (final r in _pronunciationRules) {
      if (!r.isGlobal && r.bookId != bookId) continue;
      out = out.replaceAll(
        RegExp(RegExp.escape(r.sourceWord), caseSensitive: false),
        r.spokenAs,
      );
    }
    return out;
  }

  /// Giọng offline đã chọn trong Studio, lưu dạng "tên (locale)".
  Future<void> _applyDeviceVoice() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('booknew_studio_settings_v1');
      if (raw == null) return;
      final name = (jsonDecode(raw) as Map)['selectedDeviceVoiceName'];
      if (name is! String) return;
      final m = RegExp(r'^(.*) \((.*)\)$').firstMatch(name);
      if (m == null) return;
      await _tts.setVoice({'name': m.group(1)!, 'locale': m.group(2)!});
    } catch (_) {}
  }

  Future<void> playFromParagraph(int index) async {
    if (_paragraphs.isEmpty) return;
    final clamped = index.clamp(0, _paragraphs.length - 1);
    _speakToken++;
    final token = _speakToken;
    _activeParagraphIndex = clamped;
    _wordStart = -1;
    _wordEnd = -1;
    _isPlaying = true;
    _isPaused = false;
    onParagraphChanged?.call(clamped);
    notifyListeners();
    await _syncAmbientSound();

    if (_useVieNeu) {
      await _speakWithVieNeu(clamped);
      return;
    }
    await _stopVieNeu();

    final text = _paragraphs[clamped].trim();
    if (text.isEmpty) {
      if (token == _speakToken) _onCurrentParagraphCompleted();
      return;
    }

    // Slight pitch modulation if paragraph is dialogue matching a cast character
    double pitch = _settings.ttsPitch;
    if (text.startsWith('—') || text.startsWith('-') || text.startsWith('“')) {
      for (final ch in _characters) {
        if (text.contains(ch.name)) {
          pitch = (pitch + (ch.assignedVoice.contains('Nam') ? -0.10 : 0.08))
              .clamp(0.7, 1.4);
          break;
        }
      }
    }

    try {
      await _tts.stop();
      if (translate == null) await _applyDeviceVoice();
      await _tts.setPitch(pitch);
      final spoken = await _spoken(text);
      if (_disposed || token != _speakToken) return;
      await _tts.speak(_applyPronunciationAndDialoguePrep(spoken));
    } catch (_) {
      if (!_disposed && token == _speakToken) {
        _isPlaying = false;
        notifyListeners();
      }
    }
  }

  Future<void> _onCurrentParagraphCompleted() async {
    if (!_isPlaying || _disposed) return;
    final token = _speakToken;
    final pauseMs = _settings.ttsParagraphPauseMs.clamp(0, 1500);
    if (pauseMs > 0) {
      await Future<void>.delayed(Duration(milliseconds: pauseMs));
    }
    if (_disposed || !_isPlaying || token != _speakToken) return;

    if (_activeParagraphIndex + 1 < _paragraphs.length) {
      await playFromParagraph(_activeParagraphIndex + 1);
    } else if (onRequestNextChapter != null) {
      onRequestNextChapter!.call();
    } else {
      await stop();
    }
  }

  Future<void> togglePlayPause({int fallbackStartParagraph = 0}) async {
    if (_isPlaying) {
      await pause();
    } else {
      final start = _activeParagraphIndex >= 0
          ? _activeParagraphIndex
          : fallbackStartParagraph;
      await playFromParagraph(start);
    }
  }

  Future<void> pause() async {
    _speakToken++;
    _isPlaying = false;
    _isPaused = true;
    await _stopVieNeu();
    try {
      await _tts.stop();
      await _ambientPlayer.pause();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> stop() async {
    _speakToken++;
    _isPlaying = false;
    _isPaused = false;
    _activeParagraphIndex = -1;
    _wordStart = -1;
    _wordEnd = -1;
    await _stopVieNeu();
    try {
      await _tts.stop();
      await _ambientPlayer.stop();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> skipParagraph(int delta) async {
    if (_paragraphs.isEmpty) return;
    final next = ((_activeParagraphIndex < 0 ? 0 : _activeParagraphIndex) + delta)
        .clamp(0, _paragraphs.length - 1);
    await playFromParagraph(next);
  }

  @override
  void dispose() {
    _disposed = true;
    BackgroundKeeper.set('reader', false);
    _sleepTimer?.cancel();
    _vieNeuSub?.cancel();
    _stopVieNeu();
    _tts.stop();
    _ambientPlayer.dispose();
    super.dispose();
  }
}
