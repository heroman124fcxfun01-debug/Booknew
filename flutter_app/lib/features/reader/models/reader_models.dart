import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Các nền giấy chọn lọc + Custom Photo Background matching `BookReaderScreen.kt`.
enum AdvancedReaderTheme {
  purePaper(
    'Giấy Sáng',
    Color(0xFFFAF9F5),
    Color(0xFF1F1F1D),
    Color(0xFF6B6A64),
    Color(0xFFD97736),
    false,
  ),
  warmCream(
    'Giấy Kem',
    Color(0xFFF6F0E2),
    Color(0xFF28221A),
    Color(0xFF726656),
    Color(0xFFB56625),
    false,
  ),
  laidCream(
    'Giấy Vân Sọc',
    Color(0xFFEBE4D1),
    Color(0xFF2A241A),
    Color(0xFF756A55),
    Color(0xFFB56625),
    false,
  ),
  classicSepia(
    'Sepia Cổ Điển',
    Color(0xFFF1E5CD),
    Color(0xFF332619),
    Color(0xFF7A654E),
    Color(0xFF8B5A2B),
    false,
  ),
  softIvory(
    'Ngà Dịu Mắt',
    Color(0xFFEDE8DC),
    Color(0xFF252420),
    Color(0xFF6D6B62),
    Color(0xFF5D7A52),
    false,
  ),
  newsprint(
    'Giấy Báo',
    Color(0xFFD9D6C9),
    Color(0xFF24231F),
    Color(0xFF66645B),
    Color(0xFF4A5A6A),
    false,
  ),
  recycledPaper(
    'Giấy Tái Chế',
    Color(0xFFCECBBC),
    Color(0xFF242820),
    Color(0xFF5F6455),
    Color(0xFF5D7A52),
    false,
  ),
  linenCloth(
    'Vải Lanh',
    Color(0xFFDCD6C7),
    Color(0xFF2B2820),
    Color(0xFF6E6858),
    Color(0xFF7A5A2A),
    false,
  ),
  kraftPaper(
    'Giấy Kraft',
    Color(0xFFBB976C),
    Color(0xFF33261A),
    Color(0xFF65502F),
    Color(0xFF8B3A1A),
    false,
  ),
  antiqueParchment(
    'Giấy Cũ Cổ Thư',
    Color(0xFFE5D4B3),
    Color(0xFF2F2316),
    Color(0xFF6E583D),
    Color(0xFF7D481C),
    false,
  ),
  graphiteNight(
    'Than Chì Đêm',
    Color(0xFF222428),
    Color(0xFFE2E4E8),
    Color(0xFF9BA1AC),
    Color(0xFFF0A65B),
    true,
  ),
  midnightBlue(
    'Tối Midnight',
    Color(0xFF141B29),
    Color(0xFFDCE5F2),
    Color(0xFF8D9EB8),
    Color(0xFF6BA6FF),
    true,
  ),
  amoledBlack(
    'AMOLED Đen Tuyền',
    Color(0xFF000000),
    Color(0xFFD6D6D6),
    Color(0xFF8A8A8A),
    Color(0xFFFFB74D),
    true,
  ),
  darkLeather(
    'Da Thuộc Tối',
    Color(0xFF332319),
    Color(0xFFE9DCC8),
    Color(0xFFB09C82),
    Color(0xFFE8A45B),
    true,
  ),
  customImage(
    'Ảnh Nền Tùy Chỉnh',
    Color(0xFF1E1C1A),
    Color(0xFFF5F2EC),
    Color(0xFFC5BEB2),
    Color(0xFFE8A45B),
    true,
  );

  const AdvancedReaderTheme(
    this.label,
    this.background,
    this.textColor,
    this.mutedColor,
    this.accentColor,
    this.isDark,
  );

  /// Ảnh vân giấy thật (lấy từ app Kotlin cũ); null = nền trơn.
  String? get textureAsset {
    final name = switch (this) {
      warmCream => 'yellowed',
      classicSepia => 'old',
      softIvory => 'mulberry',
      antiqueParchment => 'parchment',
      purePaper => 'aged',
      laidCream => 'laid',
      newsprint => 'newsprint',
      recycledPaper => 'recycled',
      linenCloth => 'linen',
      kraftPaper => 'kraft',
      darkLeather => 'leather',
      _ => null,
    };
    return name == null ? null : 'assets/paper/$name.jpg';
  }

  final String label;
  final Color background;
  final Color textColor;
  final Color mutedColor;
  final Color accentColor;
  final bool isDark;
}

enum ReaderFontOption {
  systemSans('Hệ thống Sans', null),
  bookSerif('Literata', 'Literata'),
  classicGeorgia('Merriweather', 'Merriweather'),
  cleanRoboto('Roboto', 'Roboto'),
  monoFocus('Mono', 'monospace'),
  lora('Lora', 'Lora'),
  notoSerif('Noto Serif', 'NotoSerif'),
  sourceSerif('Source Serif', 'SourceSerif'),
  crimson('Crimson Pro', 'CrimsonPro'),
  newsreader('Newsreader', 'Newsreader'),
  garamond('EB Garamond', 'EBGaramond'),
  baskerville('Baskerville', 'LibreBaskerville'),
  bitter('Bitter', 'Bitter'),
  alegreya('Alegreya', 'Alegreya'),
  nunito('Nunito Sans', 'NunitoSans'),
  beVietnam('Be Vietnam Pro', 'BeVietnamPro');

  const ReaderFontOption(this.label, this.fontFamily);

  final String label;
  final String? fontFamily;
}

enum ReaderFontWeightOption {
  light('Mảnh', FontWeight.w300),
  regular('Thường', FontWeight.w400),
  medium('Vừa', FontWeight.w500),
  semiBold('Đậm nhẹ', FontWeight.w600),
  bold('Đậm', FontWeight.w700);

  const ReaderFontWeightOption(this.label, this.weight);

  final String label;
  final FontWeight weight;
}

enum ReaderPageEffect {
  curl3D('Lật góc 3D'),
  slide('Trượt ngang'),
  cover('Phủ chồng'),
  flip3D('Lật thẻ 3D'),
  fade('Mờ dần'),
  none('Không hiệu ứng');

  const ReaderPageEffect(this.label);
  final String label;
}

enum ReaderTranslationMode {
  off('Tắt dịch'),
  bilingual('Dịch song ngữ'),
  replace('Dịch đè');

  const ReaderTranslationMode(this.label);
  final String label;
}

enum ReaderTtsEngine {
  systemTts('TTS Hệ thống (Offline)'),
  vieNeuTurbo('VieNeu Turbo Neural');

  const ReaderTtsEngine(this.label);
  final String label;
}

enum ReaderAmbientSound {
  none('Tắt âm nền', null),
  eveningPiano('Piano chiều êm', 'evening_piano'),
  softPiano('Piano tĩnh lặng', 'soft_piano'),
  sereneMelody('Giai điệu an yên', 'serene_melody'),
  warmDream('Không gian êm dịu', 'warm_dream'),
  coTrang('Cổ trang (đàn tranh)', 'co_trang'),
  tienHiep('Tiên hiệp (sáo, chuông)', 'tien_hiep'),
  saTruong('Sa trường (trống, kèn)', 'sa_truong'),
  langMan('Lãng mạn (piano)', 'lang_man'),
  uAm('U ám (chuông trầm)', 'u_am'),
  loFi('Lo-fi', 'lofi'),
  custom('Nhạc tự nạp', null);

  const ReaderAmbientSound(this.label, this.assetKey);
  final String label;
  final String? assetKey;
}

class AdvancedReaderSettings {
  const AdvancedReaderSettings({
    this.theme = AdvancedReaderTheme.warmCream,
    this.customBgImagePath = '',
    this.customBgOverlayAlpha = 0.55,
    this.customBgDarkText = false,
    this.font = ReaderFontOption.bookSerif,
    this.fontWeight = ReaderFontWeightOption.regular,
    this.fontSize = 18.0,
    this.lineHeight = 1.68,
    this.paragraphSpacing = 13.0,
    this.horizontalMargin = 20.0,
    this.verticalMargin = 22.0,
    this.justifyText = true,
    this.firstLineIndent = true,
    this.isPaginatedMode = true,
    this.pageEffect = ReaderPageEffect.curl3D,
    this.pageTurnSpeedMs = 340,
    this.paperGrainEnabled = true,
    this.translationMode = ReaderTranslationMode.off,
    this.targetLanguage = 'vi',
    this.ttsEngine = ReaderTtsEngine.systemTts,
    this.ttsVoiceProfile = '',
    this.ttsSpeechRate = 0.50,
    this.ttsPitch = 1.0,
    this.ttsParagraphPauseMs = 380,
    this.ttsHighlightWord = true,
    this.ambientSound = ReaderAmbientSound.eveningPiano,
    this.ambientVolume = 0.28,
    this.ambientCustomPath,
    this.chapterIntro = 'auto',
    this.chapterOutro = 'auto',
    this.sleepTimerMinutes = 0,
  });

  final AdvancedReaderTheme theme;
  final String customBgImagePath;
  final double customBgOverlayAlpha;
  final bool customBgDarkText;
  final ReaderFontOption font;
  final ReaderFontWeightOption fontWeight;
  final double fontSize;
  final double lineHeight;
  final double paragraphSpacing;
  final double horizontalMargin;
  final double verticalMargin;
  final bool justifyText;
  final bool firstLineIndent;
  final bool isPaginatedMode;
  final ReaderPageEffect pageEffect;
  final int pageTurnSpeedMs;
  final bool paperGrainEnabled;
  final ReaderTranslationMode translationMode;
  final String targetLanguage;
  final ReaderTtsEngine ttsEngine;
  /// Giọng TTS của máy dạng "tên (locale)", rỗng là tự động.
  final String ttsVoiceProfile;
  final double ttsSpeechRate;
  final double ttsPitch;
  final int ttsParagraphPauseMs;
  final bool ttsHighlightWord;
  final ReaderAmbientSound ambientSound;
  final double ambientVolume;

  /// Tệp nhạc tự nhập đang chọn làm nền.
  final String? ambientCustomPath;

  /// Nhạc mở đầu / kết chương: 'off', 'auto', khóa phong cách hoặc 'file:…'.
  final String chapterIntro;
  final String chapterOutro;
  final int sleepTimerMinutes;

  Color get resolvedBackground => theme.background;

  Color get resolvedTextColor {
    if (theme == AdvancedReaderTheme.customImage) {
      return customBgDarkText
          ? const Color(0xFF1F1D1A)
          : const Color(0xFFF6F3EC);
    }
    return theme.textColor;
  }

  Color get resolvedMutedColor {
    if (theme == AdvancedReaderTheme.customImage) {
      return customBgDarkText
          ? const Color(0xFF5D564D)
          : const Color(0xFFC9C2B6);
    }
    return theme.mutedColor;
  }

  bool get resolvedIsDark {
    if (theme == AdvancedReaderTheme.customImage) {
      return !customBgDarkText;
    }
    return theme.isDark;
  }

  AdvancedReaderSettings copyWith({
    AdvancedReaderTheme? theme,
    String? customBgImagePath,
    double? customBgOverlayAlpha,
    bool? customBgDarkText,
    ReaderFontOption? font,
    ReaderFontWeightOption? fontWeight,
    double? fontSize,
    double? lineHeight,
    double? paragraphSpacing,
    double? horizontalMargin,
    double? verticalMargin,
    bool? justifyText,
    bool? firstLineIndent,
    bool? isPaginatedMode,
    ReaderPageEffect? pageEffect,
    int? pageTurnSpeedMs,
    bool? paperGrainEnabled,
    ReaderTranslationMode? translationMode,
    String? targetLanguage,
    ReaderTtsEngine? ttsEngine,
    String? ttsVoiceProfile,
    double? ttsSpeechRate,
    double? ttsPitch,
    int? ttsParagraphPauseMs,
    bool? ttsHighlightWord,
    ReaderAmbientSound? ambientSound,
    double? ambientVolume,
    String? ambientCustomPath,
    String? chapterIntro,
    String? chapterOutro,
    int? sleepTimerMinutes,
  }) =>
      AdvancedReaderSettings(
        theme: theme ?? this.theme,
        customBgImagePath: customBgImagePath ?? this.customBgImagePath,
        customBgOverlayAlpha: customBgOverlayAlpha ?? this.customBgOverlayAlpha,
        customBgDarkText: customBgDarkText ?? this.customBgDarkText,
        font: font ?? this.font,
        fontWeight: fontWeight ?? this.fontWeight,
        fontSize: fontSize ?? this.fontSize,
        lineHeight: lineHeight ?? this.lineHeight,
        paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
        horizontalMargin: horizontalMargin ?? this.horizontalMargin,
        verticalMargin: verticalMargin ?? this.verticalMargin,
        justifyText: justifyText ?? this.justifyText,
        firstLineIndent: firstLineIndent ?? this.firstLineIndent,
        isPaginatedMode: isPaginatedMode ?? this.isPaginatedMode,
        pageEffect: pageEffect ?? this.pageEffect,
        pageTurnSpeedMs: pageTurnSpeedMs ?? this.pageTurnSpeedMs,
        paperGrainEnabled: paperGrainEnabled ?? this.paperGrainEnabled,
        translationMode: translationMode ?? this.translationMode,
        targetLanguage: targetLanguage ?? this.targetLanguage,
        ttsEngine: ttsEngine ?? this.ttsEngine,
        ttsVoiceProfile: ttsVoiceProfile ?? this.ttsVoiceProfile,
        ttsSpeechRate: ttsSpeechRate ?? this.ttsSpeechRate,
        ttsPitch: ttsPitch ?? this.ttsPitch,
        ttsParagraphPauseMs: ttsParagraphPauseMs ?? this.ttsParagraphPauseMs,
        ttsHighlightWord: ttsHighlightWord ?? this.ttsHighlightWord,
        ambientSound: ambientSound ?? this.ambientSound,
        ambientVolume: ambientVolume ?? this.ambientVolume,
        ambientCustomPath: ambientCustomPath ?? this.ambientCustomPath,
        chapterIntro: chapterIntro ?? this.chapterIntro,
        chapterOutro: chapterOutro ?? this.chapterOutro,
        sleepTimerMinutes: sleepTimerMinutes ?? this.sleepTimerMinutes,
      );

  Map<String, dynamic> toJson() => {
        'theme': theme.name,
        'customBgImagePath': customBgImagePath,
        'customBgOverlayAlpha': customBgOverlayAlpha,
        'customBgDarkText': customBgDarkText,
        'font': font.name,
        'fontWeight': fontWeight.name,
        'fontSize': fontSize,
        'lineHeight': lineHeight,
        'paragraphSpacing': paragraphSpacing,
        'horizontalMargin': horizontalMargin,
        'verticalMargin': verticalMargin,
        'justifyText': justifyText,
        'firstLineIndent': firstLineIndent,
        'isPaginatedMode': isPaginatedMode,
        'pageEffect': pageEffect.name,
        'pageTurnSpeedMs': pageTurnSpeedMs,
        'paperGrainEnabled': paperGrainEnabled,
        'translationMode': translationMode.name,
        'targetLanguage': targetLanguage,
        'ttsEngine': ttsEngine.name,
        'ttsVoiceProfile': ttsVoiceProfile,
        'ttsSpeechRate': ttsSpeechRate,
        'ttsPitch': ttsPitch,
        'ttsParagraphPauseMs': ttsParagraphPauseMs,
        'ttsHighlightWord': ttsHighlightWord,
        'ambientSound': ambientSound.name,
        'ambientVolume': ambientVolume,
        'ambientCustomPath': ambientCustomPath,
        'chapterIntro': chapterIntro,
        'chapterOutro': chapterOutro,
        'sleepTimerMinutes': sleepTimerMinutes,
      };

  static T _enumByName<T extends Enum>(List<T> values, String? name, T fallback) {
    if (name == null) return fallback;
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }

  /// Bản cũ lưu tên giọng tự đặt: coi như "tự động".
  static String _deviceVoiceKey(String? saved) => saved != null &&
          RegExp(r' \([a-z]{2,3}([-_][A-Za-z0-9]+)*\)$').hasMatch(saved)
      ? saved
      : '';

  factory AdvancedReaderSettings.fromJson(Map<String, dynamic> j) =>
      AdvancedReaderSettings(
        theme: _enumByName(
          AdvancedReaderTheme.values,
          j['theme'] as String?,
          AdvancedReaderTheme.warmCream,
        ),
        customBgImagePath: (j['customBgImagePath'] as String?) ?? '',
        customBgOverlayAlpha:
            ((j['customBgOverlayAlpha'] as num?) ?? 0.55).toDouble(),
        customBgDarkText: (j['customBgDarkText'] as bool?) ?? false,
        font: _enumByName(
          ReaderFontOption.values,
          j['font'] as String?,
          ReaderFontOption.bookSerif,
        ),
        fontWeight: _enumByName(
          ReaderFontWeightOption.values,
          j['fontWeight'] as String?,
          ReaderFontWeightOption.regular,
        ),
        fontSize: ((j['fontSize'] as num?) ?? 18.0).toDouble(),
        lineHeight: ((j['lineHeight'] as num?) ?? 1.68).toDouble(),
        paragraphSpacing: ((j['paragraphSpacing'] as num?) ?? 13.0).toDouble(),
        horizontalMargin: ((j['horizontalMargin'] as num?) ?? 20.0).toDouble(),
        verticalMargin: ((j['verticalMargin'] as num?) ?? 22.0).toDouble(),
        justifyText: (j['justifyText'] as bool?) ?? true,
        firstLineIndent: (j['firstLineIndent'] as bool?) ?? true,
        isPaginatedMode: (j['isPaginatedMode'] as bool?) ?? true,
        pageEffect: _enumByName(
          ReaderPageEffect.values,
          j['pageEffect'] as String?,
          ReaderPageEffect.curl3D,
        ),
        pageTurnSpeedMs: (j['pageTurnSpeedMs'] as int?) ?? 340,
        paperGrainEnabled: (j['paperGrainEnabled'] as bool?) ?? true,
        translationMode: _enumByName(
          ReaderTranslationMode.values,
          j['translationMode'] as String?,
          ReaderTranslationMode.off,
        ),
        targetLanguage: (j['targetLanguage'] as String?) ?? 'vi',
        ttsEngine: _enumByName(
          ReaderTtsEngine.values,
          j['ttsEngine'] as String?,
          ReaderTtsEngine.systemTts,
        ),
        ttsVoiceProfile: _deviceVoiceKey(j['ttsVoiceProfile'] as String?),
        ttsSpeechRate: ((j['ttsSpeechRate'] as num?) ?? 0.50).toDouble(),
        ttsPitch: ((j['ttsPitch'] as num?) ?? 1.0).toDouble(),
        ttsParagraphPauseMs: (j['ttsParagraphPauseMs'] as int?) ?? 380,
        ttsHighlightWord: (j['ttsHighlightWord'] as bool?) ?? true,
        ambientSound: _enumByName(
          ReaderAmbientSound.values,
          j['ambientSound'] as String?,
          ReaderAmbientSound.eveningPiano,
        ),
        ambientVolume: ((j['ambientVolume'] as num?) ?? 0.28).toDouble(),
        ambientCustomPath: j['ambientCustomPath'] as String?,
        chapterIntro: (j['chapterIntro'] as String?) ?? 'auto',
        chapterOutro: (j['chapterOutro'] as String?) ?? 'auto',
        sleepTimerMinutes: (j['sleepTimerMinutes'] as int?) ?? 0,
      );

  static const _prefsKey = 'advanced_reader_settings_v1';

  static Future<AdvancedReaderSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return const AdvancedReaderSettings();
    try {
      return AdvancedReaderSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const AdvancedReaderSettings();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(toJson()));
  }
}

class ReaderBookmarkItem {
  const ReaderBookmarkItem({
    required this.id,
    required this.chapterIndex,
    required this.chapterTitle,
    required this.paragraphIndex,
    required this.excerpt,
    required this.createdAtMillis,
  });

  final String id;
  final int chapterIndex;
  final String chapterTitle;
  final int paragraphIndex;
  final String excerpt;
  final int createdAtMillis;

  Map<String, dynamic> toJson() => {
        'id': id,
        'chapterIndex': chapterIndex,
        'chapterTitle': chapterTitle,
        'paragraphIndex': paragraphIndex,
        'excerpt': excerpt,
        'createdAtMillis': createdAtMillis,
      };

  factory ReaderBookmarkItem.fromJson(Map<String, dynamic> j) =>
      ReaderBookmarkItem(
        id: (j['id'] as String?) ?? '',
        chapterIndex: (j['chapterIndex'] as int?) ?? 0,
        chapterTitle: (j['chapterTitle'] as String?) ?? '',
        paragraphIndex: (j['paragraphIndex'] as int?) ?? 0,
        excerpt: (j['excerpt'] as String?) ?? '',
        createdAtMillis: (j['createdAtMillis'] as int?) ?? 0,
      );
}

class ReaderNoteItem {
  const ReaderNoteItem({
    required this.id,
    required this.chapterIndex,
    required this.chapterTitle,
    required this.paragraphIndex,
    required this.excerpt,
    required this.noteText,
    required this.createdAtMillis,
  });

  final String id;
  final int chapterIndex;
  final String chapterTitle;
  final int paragraphIndex;
  final String excerpt;
  final String noteText;
  final int createdAtMillis;

  Map<String, dynamic> toJson() => {
        'id': id,
        'chapterIndex': chapterIndex,
        'chapterTitle': chapterTitle,
        'paragraphIndex': paragraphIndex,
        'excerpt': excerpt,
        'noteText': noteText,
        'createdAtMillis': createdAtMillis,
      };

  factory ReaderNoteItem.fromJson(Map<String, dynamic> j) => ReaderNoteItem(
        id: (j['id'] as String?) ?? '',
        chapterIndex: (j['chapterIndex'] as int?) ?? 0,
        chapterTitle: (j['chapterTitle'] as String?) ?? '',
        paragraphIndex: (j['paragraphIndex'] as int?) ?? 0,
        excerpt: (j['excerpt'] as String?) ?? '',
        noteText: (j['noteText'] as String?) ?? '',
        createdAtMillis: (j['createdAtMillis'] as int?) ?? 0,
      );
}

class PronunciationRule {
  const PronunciationRule({
    required this.id,
    required this.sourceWord,
    required this.spokenAs,
    this.isGlobal = true,
    this.bookId,
  });

  final String id;
  final String sourceWord;
  final String spokenAs;
  final bool isGlobal;
  final String? bookId;

  Map<String, dynamic> toJson() => {
        'id': id,
        'sourceWord': sourceWord,
        'spokenAs': spokenAs,
        'isGlobal': isGlobal,
        'bookId': bookId,
      };

  factory PronunciationRule.fromJson(Map<String, dynamic> j) =>
      PronunciationRule(
        id: (j['id'] as String?) ?? '',
        sourceWord: (j['sourceWord'] as String?) ?? '',
        spokenAs: (j['spokenAs'] as String?) ?? '',
        isGlobal: (j['isGlobal'] as bool?) ?? true,
        bookId: j['bookId'] as String?,
      );
}

class DetectedStoryCharacter {
  const DetectedStoryCharacter({
    required this.name,
    required this.dialogueCount,
    required this.assignedVoice,
  });

  final String name;
  final int dialogueCount;
  final String assignedVoice;

  DetectedStoryCharacter copyWith({String? assignedVoice}) =>
      DetectedStoryCharacter(
        name: name,
        dialogueCount: dialogueCount,
        assignedVoice: assignedVoice ?? this.assignedVoice,
      );
}

class ReaderSearchMatch {
  const ReaderSearchMatch({
    required this.chapterIndex,
    required this.chapterTitle,
    required this.paragraphIndex,
    required this.snippet,
    required this.matchStart,
    required this.matchLength,
  });

  final int chapterIndex;
  final String chapterTitle;
  final int paragraphIndex;
  final String snippet;
  final int matchStart;
  final int matchLength;
}

/// Các mức tốc độ giọng như hiện trên màn hình; giá trị lưu bằng một nửa.
const List<double> kVoiceSpeeds = [
  0.5, 0.6, 0.7, 0.8, 0.9, 0.95, 1.0, 1.05, 1.1, //
  1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 2.0,
];

/// Các giá trị tốc độ để lưu. VieNeu chỉ phát được trong khoảng 0.6x - 1.6x.
List<double> voiceRates({bool vieNeu = false}) => [
      for (final speed in kVoiceSpeeds)
        if (!vieNeu || (speed >= 0.6 && speed <= 1.6)) speed / 2,
    ];

/// Mức kế tiếp (lên hoặc xuống) so với [rate].
double stepVoiceRate(double rate, {required bool up, bool vieNeu = false}) {
  final rates = voiceRates(vieNeu: vieNeu);
  return up
      ? rates.firstWhere((r) => r > rate + 0.001, orElse: () => rates.last)
      : rates.lastWhere((r) => r < rate - 0.001, orElse: () => rates.first);
}

/// Vietnamese diacritic-insensitive normalizer for In-Book Search.
String stripVietnameseDiacritics(String input) {
  const map = {
    'à': 'a', 'á': 'a', 'ạ': 'a', 'ả': 'a', 'ã': 'a',
    'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ậ': 'a', 'ẩ': 'a', 'ẫ': 'a',
    'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ặ': 'a', 'ẳ': 'a', 'ẵ': 'a',
    'è': 'e', 'é': 'e', 'ẹ': 'e', 'ẻ': 'e', 'ẽ': 'e',
    'ê': 'e', 'ề': 'e', 'ế': 'e', 'ệ': 'e', 'ể': 'e', 'ễ': 'e',
    'ì': 'i', 'í': 'i', 'ị': 'i', 'ỉ': 'i', 'ĩ': 'i',
    'ò': 'o', 'ó': 'o', 'ọ': 'o', 'ỏ': 'o', 'õ': 'o',
    'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ộ': 'o', 'ổ': 'o', 'ỗ': 'o',
    'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ợ': 'o', 'ở': 'o', 'ỡ': 'o',
    'ù': 'u', 'ú': 'u', 'ụ': 'u', 'ủ': 'u', 'ũ': 'u',
    'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ự': 'u', 'ử': 'u', 'ữ': 'u',
    'ỳ': 'y', 'ý': 'y', 'ỵ': 'y', 'ỷ': 'y', 'ỹ': 'y',
    'đ': 'd',
  };
  final lower = input.toLowerCase();
  final sb = StringBuffer();
  for (var i = 0; i < lower.length; i++) {
    final ch = lower[i];
    sb.write(map[ch] ?? ch);
  }
  return sb.toString();
}
