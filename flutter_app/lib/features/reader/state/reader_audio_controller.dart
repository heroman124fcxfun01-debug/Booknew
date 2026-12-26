import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../studio/kokoro/en_text.dart';
import '../../studio/kokoro/kokoro.dart';
import '../data/chapter_jingle.dart';
import '../../library/data/chapter_store.dart';
import '../../library/models/library_models.dart' hide ReaderTranslationMode;
import '../../studio/services/vieneu_bridge.dart';
import '../data/reader_cast.dart';
import '../models/reader_cast_settings.dart';
import '../models/reader_models.dart';
import '../../../core/services/media_bridge.dart';
import '../../../core/services/reading_stats.dart';
import '../../studio/data/system_voices.dart';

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
  static const _keyCast = 'reader_cast_v1';

  final String bookId;
  VoidCallback? onRequestNextChapter;

  /// Nội dung chương đứng sau chương được đưa vào, để tải trước; null = hết.
  List<String>? Function(List<String> current)? chapterAfter;

  /// Giọng đọc đã tự sang chương này: nơi hiển thị chỉ việc chuyển theo.
  ValueChanged<List<String>>? onChapterContinued;
  ValueChanged<int>? onParagraphChanged;
  ValueChanged<String>? onError;

  StreamSubscription<Map<Object?, Object?>>? _vieNeuSub;

  bool get _useVieNeu => _settings.ttsEngine == ReaderTtsEngine.vieNeuTurbo;

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _ambientPlayer = AudioPlayer();

  /// Bài đầu/cuối chương đang thay nhạc nền: null = nhạc nền thường,
  /// '' = bài kết đã hết nên để yên lặng tới chương sau.
  String? _cue;
  bool _cueIsIntro = false;
  Timer? _outroTimer;
  StreamSubscription<void>? _cueEnd;

  AdvancedReaderSettings _settings;
  AdvancedReaderSettings get settings => _settings;

  /// Ngôn ngữ của chương đang đọc: 'vi', 'en' hoặc 'zh'.
  String _language = 'vi';

  /// Khi bật dịch thì đang đọc tiếng Việt.
  String get bookLanguage => translate == null ? _language : 'vi';

  void _detectLanguage(List<String> paragraphs) {
    // Đoạn quá ngắn thì giữ kết luận của chương trước.
    _language = detectLanguage(paragraphs) ?? _language;
  }

  /// Giọng dẫn truyện cho sách này: sách tiếng Anh/Trung thì dùng giọng đúng
  /// thứ tiếng, trừ khi người dùng đã chọn "Tiếng Việt" cho sách hoặc chưa tải
  /// gói giọng đó.
  Future<String> _narratorVoice(SharedPreferences prefs) async {
    final vietnamese = prefs.getString(VieNeuBridge.prefVoiceKey) ??
        VieNeuBridge.defaultVoice;
    final language = bookLanguage;
    if (language == 'vi' || prefs.getString('booknew_lang:$bookId') == 'vi') {
      return vietnamese;
    }
    return await VieNeuBridge.kokoroReady(language)
        ? prefs.getString(kokoroVoiceKey(language)) ??
            defaultKokoroVoice(language)
        : vietnamese;
  }

  /// Người dùng chọn giọng cho sách đang mở.
  Future<void> pickVoice(String name) async {
    final prefs = await SharedPreferences.getInstance();
    final language = voiceLanguage(name);
    if (language != 'vi') {
      await prefs.setString(kokoroVoiceKey(language), name);
      await prefs.setString('booknew_lang:$bookId', language);
    } else {
      await prefs.setString(VieNeuBridge.prefVoiceKey, name);
      if (bookLanguage != 'vi') {
        await prefs.setString('booknew_lang:$bookId', 'vi');
      }
    }
    await applyVoiceChange();
    await refreshVoice();
  }

  /// Giọng sẽ đọc sách này, để bảng cài đặt hiện đúng.
  Future<String> currentVoice() async =>
      _narratorVoice(await SharedPreferences.getInstance());

  /// Tên giọng đang hiện trên thanh nghe.
  String narratorVoice = '';

  Future<void> refreshVoice() async {
    try {
      final voice = await currentVoice();
      if (_disposed || voice == narratorVoice) return;
      narratorVoice = voice;
      notifyListeners();
    } catch (_) {}
  }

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
    await _loadCast();
    if (_useVieNeu) unawaited(_warmUp());
    try {
      _vieNeuSub = VieNeuBridge.events.listen(_onVieNeuEvent);
    } catch (_) {}
    try {
      await _tts.setLanguage('vi-VN');
      await _applyTtsParams();
      _tts.setProgressHandler((text, start, end, word) {
        if (_disposed || !_isPlaying) return;
        _wordStart = _systemOffset + start;
        _wordEnd = _systemOffset + end;
        notifyListeners();
      });
      _tts.setCompletionHandler(() {
        if (_disposed || !_isPlaying || _useVieNeu) return;
        _nextSystemSpan();
      });
      _tts.setErrorHandler((_) {
        if (_disposed) return;
        _isPlaying = false;
        _ambientPlayer.pause().ignore();
        notifyListeners();
      });
    } catch (_) {}
  }

  Future<void> _warmUp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await VieNeuBridge.call<void>(
          'warmup', {'voice': prefs.getString(VieNeuBridge.prefVoiceKey)});
    } catch (_) {}
  }

  void _onVieNeuEvent(Map<Object?, Object?> e) {
    if (_disposed || !_isPlaying || e['token'] != _speakToken) return;
    switch (e['type']) {
      case 'chapter':
        final paragraphs = e['paragraphs'] as List<String>;
        _paragraphs = paragraphs;
        _detectLanguage(paragraphs);
        _startChar = 0;
        _activeParagraphIndex = 0;
        _wordStart = -1;
        _wordEnd = -1;
        onChapterContinued?.call(paragraphs);
        _cueMusic(0, chapterStart: true);
        notifyListeners();
      case 'word':
        _activeParagraphIndex = e['index'] as int;
        _wordStart = e['start'] as int;
        _wordEnd = e['end'] as int;
        notifyListeners();
      case 'paragraph':
        _stallRetries = 0;
        _wordStart = -1;
        _wordEnd = -1;
        if (e['index'] != _activeParagraphIndex) _startChar = 0;
        _activeParagraphIndex = e['index'] as int;
        onParagraphChanged?.call(_activeParagraphIndex);
        // Đoạn mở đầu đã chọn nhạc lúc bắt đầu chương.
        if (_activeParagraphIndex > 0) _cueMusic(_activeParagraphIndex);
        notifyListeners();
      case 'chapterDone':
        if (onRequestNextChapter != null) {
          onRequestNextChapter?.call();
        } else {
          stop();
        }
      case 'error':
        final message = (e['message'] as String?) ?? 'Lỗi giọng VieNeu';
        // Giọng bị treo giữa chừng: tự đọc lại từ chỗ đang đọc (tối đa 2 lần liền).
        if (message.contains('TimeoutException') && _stallRetries < 2) {
          _stallRetries++;
          final at = _activeParagraphIndex < 0 ? 0 : _activeParagraphIndex;
          unawaited(playFromParagraph(at,
              fromChar: _wordStart >= 0 ? _wordStart : _startChar));
          return;
        }
        _isPlaying = false;
        _ambientPlayer.pause().ignore();
        onError?.call(message.contains('TimeoutException')
            ? 'Giọng AI bị treo, hãy bấm phát lại (máy đang quá tải hoặc bị hạn chế pin)'
            : message);
        notifyListeners();
    }
  }

  int _stallRetries = 0;

  Future<void> _speakWithVieNeu(int index) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await _tts.stop();
      final token = _speakToken;
      final paragraphs = List<String>.from(_paragraphs);
      final from = _startChar;
      // Dịch từng đoạn ngay trước khi đọc, không bắt chờ dịch hết chương.
      Future<List<VieNeuUnit>> unitsOf(String paragraph, int start) async {
        final text = await _spoken(paragraph);
        return [
          for (final (span, a, b) in _pieces(text, from: start))
            VieNeuUnit(
              offset: a,
              show: text.substring(a, b),
              say: _applyPronunciationAndDialoguePrep(
                  text.substring(a, b).replaceAll(RegExp(r'\s*\n\s*'), ' ')),
              voice: _voiceFor(span),
            ),
        ];
      }

      // Chương mà phần tạo tiếng đang làm tới (chạy trước phần đang nghe).
      var produced = _paragraphs;
      VieNeuChapter? nextChapter() {
        final next = chapterAfter?.call(produced);
        if (next == null || next.isEmpty) return null;
        // Chương sau đổi ngôn ngữ: dừng nối, để mở lượt đọc mới đúng giọng.
        final language = detectLanguage(next);
        if (translate == null && language != null && language != _language) {
          return null;
        }
        produced = next;
        return VieNeuChapter(
            paragraphs: next, unitsFor: (p) => unitsOf(next[p], 0));
      }

      final narrator = await _narratorVoice(prefs);
      _spokenVoice = narrator;
      await VieNeuBridge.call<void>('speak', {
        'unitsFor': (int p) =>
            unitsOf(paragraphs[p], p == index ? from : 0),
        'next': nextChapter,
        'count': paragraphs.length,
        'start': index,
        'voice': narrator,
        'speed': _settings.ttsSpeechRate * 2,
        'token': token,
      });
    } catch (e) {
      _isPlaying = false;
      onError?.call(e is PlatformException
          ? (e.message ?? 'Không đọc được bằng VieNeu')
          : 'Không đọc được bằng VieNeu');
      notifyListeners();
    }
  }

  List<(VoiceSpan, int, int)> _pieces(String text, {int from = 0}) => [
        for (final span
            in _cast.enabled ? splitVoiceSpans(text) : [VoiceSpan(0, text.length)])
          if (span.end > from)
            for (final (a, b) in splitSpeechPieces(
                text, span.start < from ? from : span.start, span.end))
              (span, a, b),
      ];

  /// Giọng riêng cho một đoạn thoại; null = giọng dẫn truyện.
  String? _voiceFor(VoiceSpan span) {
    if (!_cast.enabled || !span.dialogue) return null;
    var gender = span.gender;
    for (final c in _cast.characters) {
      if (c.name != span.speaker) continue;
      if (_cast.characterVoicesOn && c.voice != null) return c.voice;
      gender = c.gender;
    }
    if (!_cast.genderVoicesOn) return null;
    final male = _useVieNeu ? _cast.vieneuMale : _cast.systemMale;
    final female = _useVieNeu ? _cast.vieneuFemale : _cast.systemFemale;
    return gender == CastGender.female
        ? female
        : gender == CastGender.male
            ? male
            : null;
  }

  // ---------------------------------------------------------------------------
  // Chế độ giọng nhân vật
  // ---------------------------------------------------------------------------

  ReaderCast _cast = const ReaderCast();
  ReaderCast get cast => _cast;

  Future<void> _loadCast() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      _cast = ReaderCast.fromPrefs(prefs.getString(_keyCast),
          prefs.getString('$_keyCast:$bookId:${_useVieNeu ? 'v' : 's'}'));
      notifyListeners();
    } catch (_) {}
  }

  /// Chuỗi đại diện mọi thứ ảnh hưởng tới việc chọn giọng khi đọc.
  static String _castKey(ReaderCast c) => jsonEncode([
        c.globalJson(),
        [for (final ch in c.characters) ch.toJson()],
      ]);

  Future<void> updateCast(ReaderCast next) async {
    final changed = _castKey(_cast) != _castKey(next);
    _cast = next;
    notifyListeners();
    // Đang đọc mà đổi giọng nhân vật/nam/nữ: áp dụng ngay, không cần tắt bật.
    if (changed && _isPlaying) unawaited(applyVoiceChange());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCast, jsonEncode(next.globalJson()));
    await prefs.setString('$_keyCast:$bookId:${_useVieNeu ? 'v' : 's'}',
        jsonEncode([for (final c in next.characters) c.toJson()]));
  }

  Future<void> scanCast(List<LibraryChapterContent> chapters) async {
    // Quét nhân vật cần cả cuốn: đọc hết ở luồng phụ, xong thì bỏ.
    final all =
        chapters is LazyChapters ? await chapters.loadAll() : chapters;
    await updateCast(_cast.copyWith(
        enabled: true,
        characters: scanStoryCharacters(
            [for (final ch in all) ...ch.paragraphs])));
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
    _detectLanguage(paragraphs);
    unawaited(refreshVoice());
    _startChar = 0;
    if (autoPlay && _paragraphs.isNotEmpty) {
      playFromParagraph(0);
    }
  }

  /// Tên sách hiện trên thanh thông báo.
  String mediaTitle = 'Booknew';

  void _onMediaAction(String action) {
    switch (action) {
      case 'toggle':
        togglePlayPause();
      case 'next':
        skipParagraph(1);
      case 'prev':
        skipParagraph(-1);
      case 'stop':
        stop();
    }
  }

  @override
  void notifyListeners() {
    // Đang phát thì tính vào thời gian đọc.
    ReadingStats.instance.setListening(this, _isPlaying);
    MediaBridge.update(
      'reader',
      active: _isPlaying || _isPaused,
      playing: _isPlaying,
      title: mediaTitle,
      subtitle: 'Đang đọc sách',
      onAction: _onMediaAction,
    );
    super.notifyListeners();
  }

  Future<void> updateSettings(AdvancedReaderSettings next) async {
    final prevAmbient = _settings.ambientSound;
    final prevVol = _settings.ambientVolume;
    final prevPath = _settings.ambientCustomPath;
    final prevSleep = _settings.sleepTimerMinutes;
    final prevEngine = _settings.ttsEngine;
    final prevProfile = _settings.ttsVoiceProfile;
    _settings = next;
    // Danh sách nhân vật lưu riêng cho từng bộ máy giọng.
    if (prevEngine != next.ttsEngine) await _loadCast();
    await _applyTtsParams();
    if (prevAmbient != next.ambientSound ||
        prevVol != next.ambientVolume ||
        prevPath != next.ambientCustomPath) {
      await _syncAmbientSound();
    }
    if (prevSleep != next.sleepTimerMinutes) {
      setSleepTimerMinutes(next.sleepTimerMinutes);
    }
    if ((_isPlaying || _isPaused) &&
        (prevEngine != next.ttsEngine ||
            prevProfile != next.ttsVoiceProfile ||
            await _vieNeuVoiceChanged())) {
      await applyVoiceChange();
    }
    notifyListeners();
  }

  /// Giọng VieNeu của lượt đọc đang chạy.
  String? _spokenVoice;

  Future<bool> _vieNeuVoiceChanged() async {
    if (!_useVieNeu || _spokenVoice == null) return false;
    final prefs = await SharedPreferences.getInstance();
    return await _narratorVoice(prefs) != _spokenVoice;
  }

  /// Đổi bộ máy hoặc giọng: tắt tiếng cũ ngay, đang đọc thì đọc lại đoạn này.
  Future<void> applyVoiceChange() async {
    // VieNeu không dịch: đọc tiếp từ đúng từ đang đọc thay vì quay về đầu đoạn.
    if (_useVieNeu && translate == null && _wordStart >= 0) {
      _startChar = _wordStart;
    }
    _speakToken++;
    _wordStart = -1;
    _wordEnd = -1;
    await _stopVieNeu();
    try {
      await _tts.stop();
    } catch (_) {}
    if (_isPlaying && _activeParagraphIndex >= 0) {
      await replay();
    } else {
      notifyListeners();
    }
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
          : 'vi-VN';
      await _tts.setLanguage(lang);
    } catch (_) {}
  }

  String? _ambientKey;

  /// Gọi mỗi khi sang đoạn: chọn bài nền cho đúng chỗ trong chương.
  /// Chỉ đổi nhạc, không đụng tới giọng đọc.
  void _cueMusic(int index, {bool chapterStart = false}) {
    _outroTimer?.cancel();
    if (chapterStart) {
      final track = longEnoughForJingle(_paragraphs)
          ? jingleTrack('intro', _settings.chapterIntro)
          : null;
      _setCue(track, intro: true);
      return;
    }
    final track = jingleTrack('outro', _settings.chapterOutro);
    final delay = track == null ? null : outroDelay(_paragraphs, index);
    if (delay == null) {
      // Tua lùi khỏi đoạn cuối thì trả lại nhạc nền.
      if (!_cueIsIntro) _setCue(null);
      return;
    }
    if (_cue != null && !_cueIsIntro) return;
    _outroTimer = Timer(delay, () => _setCue(track, intro: false));
  }

  void _setCue(String? track, {bool intro = false}) {
    if (_cue == track && _cueIsIntro == intro) return;
    _cue = track;
    _cueIsIntro = intro;
    unawaited(_syncAmbientSound());
  }

  void _onCueEnd() {
    if (_cue == null || _cue!.isEmpty || !_isPlaying) return;
    // Hết bài mở đầu thì về nhạc nền; hết bài kết thì nghỉ.
    _cue = _cueIsIntro ? null : '';
    _cueIsIntro = false;
    _ambientKey = null;
    unawaited(_syncAmbientSound());
  }

  Source _trackSource(String track) => track.startsWith(kJingleFile)
      ? DeviceFileSource(track.substring(kJingleFile.length))
      : AssetSource(track.substring('asset:'.length));

  /// Nghe thử trong bảng cài đặt, chỉ khi không đang đọc.
  Future<void> previewJingle(String part) async {
    final track = jingleTrack(part,
        part == 'intro' ? _settings.chapterIntro : _settings.chapterOutro);
    if (_isPlaying || track == null) return;
    try {
      _ambientKey = null;
      await _ambientPlayer.stop();
      await _ambientPlayer.setReleaseMode(ReleaseMode.stop);
      await _ambientPlayer.play(_trackSource(track), volume: 0.7);
    } catch (_) {}
  }

  Future<void> _syncAmbientSound() async {
    try {
      final volume = (_settings.ambientVolume * 0.7).clamp(0.0, 1.0);
      final cue = _cue;
      if (cue != null && _isPlaying) {
        if (cue.isEmpty) {
          _ambientKey = null;
          await _ambientPlayer.stop();
        } else if (cue == _ambientKey) {
          await _ambientPlayer.setVolume(volume);
          await _ambientPlayer.resume();
        } else {
          _ambientKey = cue;
          _cueEnd ??=
              _ambientPlayer.onPlayerComplete.listen((_) => _onCueEnd());
          await _ambientPlayer.setReleaseMode(ReleaseMode.stop);
          await _ambientPlayer.play(_trackSource(cue), volume: volume);
        }
        return;
      }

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
    final chosen = _settings.ambientCustomPath;
    if (chosen != null && await File(chosen).exists()) return chosen;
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

  /// Danh sách giọng của máy, lấy qua chính bộ đọc đang dùng.
  Future<List<SystemVoice>> systemVoices() => SystemVoices.load(_tts);

  /// Vị trí chữ bắt đầu đọc trong đoạn hiện tại (0 = đầu đoạn).
  int _startChar = 0;
  int get startChar => _startChar;

  /// Chữ đang nghe (đoạn, vị trí chữ); null khi không nghe.
  (int, int)? get listenPosition {
    if (!(_isPlaying || _isPaused) || _activeParagraphIndex < 0) return null;
    return (_activeParagraphIndex, _wordStart >= 0 ? _wordStart : _startChar);
  }

  /// Đặt chỗ sẽ nghe tiếp (chưa phát): bấm phát là đọc từ đúng chữ này.
  void seekTo(int paragraph, int char) {
    if (_paragraphs.isEmpty || _isPlaying) return;
    _activeParagraphIndex = paragraph.clamp(0, _paragraphs.length - 1);
    _startChar = char < 0 ? 0 : char;
    _wordStart = -1;
    _wordEnd = -1;
    notifyListeners();
  }

  /// Đọc lại đoạn hiện tại (vẫn từ chữ đã chọn nếu có).
  Future<void> replay() =>
      playFromParagraph(_activeParagraphIndex, fromChar: _startChar);

  /// [fromChar]: đọc từ đúng chữ người dùng chọn trong đoạn.
  Future<void> playFromParagraph(int index, {int fromChar = 0}) async {
    if (_paragraphs.isEmpty) return;
    final clamped = index.clamp(0, _paragraphs.length - 1);
    _speakToken++;
    final token = _speakToken;
    _activeParagraphIndex = clamped;
    _wordStart = -1;
    _wordEnd = -1;
    _startChar = fromChar;
    _isPlaying = true;
    _isPaused = false;
    onParagraphChanged?.call(clamped);
    notifyListeners();
    _cueMusic(clamped, chapterStart: clamped == 0 && fromChar == 0);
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

    try {
      await _tts.stop();
      if (translate == null) {
        await SystemVoices.apply(_tts, _settings.ttsVoiceProfile);
      }
      final spoken = await _spoken(_paragraphs[clamped]);
      if (_disposed || token != _speakToken) return;
      // Bật giọng nhân vật thì đọc lần lượt từng phần để đổi cao độ.
      _systemText = spoken;
      _systemSpans = [
        for (final span in _cast.enabled
            ? splitVoiceSpans(spoken)
            : [VoiceSpan(0, spoken.length)])
          // Bỏ phần đứng trước chữ được chọn.
          if (span.end > fromChar)
            VoiceSpan(span.start < fromChar ? fromChar : span.start, span.end,
                dialogue: span.dialogue,
                speaker: span.speaker,
                gender: span.gender),
      ];
      if (_systemSpans.isEmpty) {
        await _onCurrentParagraphCompleted();
        return;
      }
      _systemSpan = 0;
      unawaited(_translateAhead(clamped));
      await _speakSystemSpan();
    } catch (_) {
      if (!_disposed && token == _speakToken) {
        _isPlaying = false;
        notifyListeners();
      }
    }
  }

  /// Đang bật dịch thì dịch sẵn đoạn kế (kể cả đầu chương sau).
  Future<void> _translateAhead(int index) async {
    if (translate == null) return;
    if (index + 1 < _paragraphs.length) {
      await _spoken(_paragraphs[index + 1]);
      return;
    }
    final next = chapterAfter?.call(_paragraphs);
    if (next != null && next.isNotEmpty) await _spoken(next.first);
  }

  String _systemText = '';
  List<VoiceSpan> _systemSpans = const [];
  int _systemSpan = 0;
  int _systemOffset = 0;

  Future<void> _speakSystemSpan() async {
    final span = _systemSpans[_systemSpan];
    final voice = _voiceFor(span);
    var pitch = _settings.ttsPitch;
    if (voice != null) {
      pitch = (pitch + (voice.contains('Nam') ? -0.18 : 0.18)).clamp(0.6, 1.6);
    }
    _systemOffset = span.start;
    final text = _systemText.substring(span.start, span.end);
    if (!text.contains(RegExp(r'[\p{L}\p{N}]', unicode: true))) {
      await _nextSystemSpan();
      return;
    }
    await _tts.setPitch(pitch);
    await _tts.speak(_applyPronunciationAndDialoguePrep(text));
  }

  Future<void> _nextSystemSpan() async {
    if (_systemSpan + 1 < _systemSpans.length) {
      _systemSpan++;
      await _speakSystemSpan();
    } else {
      await _onCurrentParagraphCompleted();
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
      onRequestNextChapter?.call();
    } else {
      await stop();
    }
  }

  Future<void> togglePlayPause({int fallbackStartParagraph = 0}) async {
    if (_isPlaying) {
      await pause();
    } else {
      if (_activeParagraphIndex >= 0) {
        await replay();
      } else {
        await playFromParagraph(fallbackStartParagraph);
      }
    }
  }

  Future<void> pause() async {
    _speakToken++;
    _isPlaying = false;
    _isPaused = true;
    _outroTimer?.cancel();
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
    _outroTimer?.cancel();
    _cue = null;
    _cueIsIntro = false;
    await _stopVieNeu();
    try {
      await _tts.stop();
      _ambientKey = null;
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
    ReadingStats.instance.setListening(this, false);
    MediaBridge.update('reader', active: false);
    _sleepTimer?.cancel();
    _vieNeuSub?.cancel();
    _stopVieNeu();
    _tts.stop();
    _outroTimer?.cancel();
    _cueEnd?.cancel();
    _ambientPlayer.dispose();
    super.dispose();
  }
}
