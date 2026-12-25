import 'package:flutter/material.dart';

enum BookReadingStatus {
  reading('reading', 'Đang đọc'),
  completed('completed', 'Hoàn thành'),
  readLater('read_later', 'Để sau');

  const BookReadingStatus(this.storageKey, this.label);
  final String storageKey;
  final String label;

  static BookReadingStatus fromKey(String? key) {
    return BookReadingStatus.values.firstWhere(
      (e) => e.storageKey == key,
      orElse: () => BookReadingStatus.reading,
    );
  }
}

enum LibraryFilterMode {
  bookVault('Kho sách'),
  books('Sách'),
  authors('Tác giả'),
  audiobooks('Sách nói'),
  genres('Thể loại'),
  formats('Định dạng'),
  collections('Sưu tập');

  const LibraryFilterMode(this.label);
  final String label;
}

enum LibrarySortOption {
  recent('Đọc gần đây'),
  newest('Mới thêm gần nhất'),
  titleAz('Tên sách A–Z'),
  authorAz('Tác giả A–Z'),
  progressDesc('Tiến độ đọc cao nhất');

  const LibrarySortOption(this.label);
  final String label;
}

enum LibraryReadStatusFilter {
  all('Tất cả'),
  reading('Đang đọc'),
  unread('Chưa đọc'),
  completed('Đã đọc xong');

  const LibraryReadStatusFilter(this.label);
  final String label;
}

/// Số cột của chế độ xem "Bìa sách" (2–5), lưu trong cài đặt.
final ValueNotifier<int> libraryGridColumns = ValueNotifier<int>(3);

enum LibraryViewMode {
  list('list', 'Danh sách', Icons.view_list_rounded),
  grid3Col('grid_3_col', 'Bìa sách (nhiều cột)', Icons.view_module_rounded),
  bookshelf3D('bookshelf_3d', 'Kệ sách 3D', Icons.view_carousel_rounded),
  tieredShelf('tiered_shelf', 'Kệ sách tầng', Icons.table_rows_rounded),
  cardDeck('card_deck', 'Thẻ bài', Icons.style_rounded);

  const LibraryViewMode(this.storageKey, this.label, this.icon);
  final String storageKey;
  final String label;
  final IconData icon;

  bool get isGlideSearchMode =>
      this == grid3Col ||
      this == bookshelf3D ||
      this == cardDeck;

  static LibraryViewMode fromStorageKey(String? key) {
    // Chế độ "Bìa lớn (2 cột)" cũ đã gộp vào Bìa sách nhiều cột.
    if (key == 'grid_2_col') return LibraryViewMode.grid3Col;
    return LibraryViewMode.values.firstWhere(
      (e) => e.storageKey == key,
      orElse: () => LibraryViewMode.list,
    );
  }
}

/// Mẫu bìa như bản Kotlin: [keepsImage] phủ khung lên ảnh cũ, còn lại vẽ mới.
enum BookCoverTemplate {
  // Cùng bộ bìa cổ, nhưng làm khung quanh ảnh bìa gốc của sách.
  peacockFrame('frm_khong_tuoc', 'Khổng tước', 0xFF0F3D2E, 0xFFE8C472, true, image: 'khong_tuoc'),
  crimsonGiltFrame('frm_vai_do', 'Vải đỏ', 0xFF7A1220, 0xFFE8C472, true, image: 'vai_do'),
  roseGiltFrame('frm_hoa_hong', 'Hoa hồng', 0xFF14305E, 0xFFE8C472, true, image: 'hoa_hong'),
  gardenFrame('frm_vuon_hoa', 'Vườn hoa', 0xFF1F3B2D, 0xFFE8C472, true, image: 'vuon_hoa'),
  persianFrame('frm_ba_tu', 'Ba Tư', 0xFF5B2B14, 0xFFE8C472, true, image: 'ba_tu'),
  jewelledFrame('frm_dinh_ngoc', 'Đính ngọc', 0xFF4A0D2B, 0xFFE8C472, true, image: 'dinh_ngoc'),
  marbledFrame('frm_cam_thach', 'Cẩm thạch', 0xFF17365C, 0xFFE8C472, true, image: 'cam_thach'),
  sunburstFrame('frm_mat_troi', 'Tia nắng', 0xFF12151C, 0xFFE8C472, true, image: 'mat_troi'),
  cranesFrame('frm_hac_vang', 'Hạc vàng', 0xFF142B4C, 0xFFE8C472, true, image: 'hac_vang'),
  astronomyFrame('frm_thien_van', 'Thiên văn', 0xFF161A45, 0xFFE8C472, true, image: 'thien_van'),
  // Bìa đóng sách kiểu cổ: ảnh vẽ sẵn (tool/gen_covers.py), app đè tên sách.
  peacock('img_khong_tuoc', 'Khổng tước', 0xFF0F3D2E, 0xFFE8C472, false, image: 'khong_tuoc'),
  crimsonGilt('img_vai_do', 'Vải đỏ', 0xFF7A1220, 0xFFE8C472, false, image: 'vai_do'),
  roseGilt('img_hoa_hong', 'Hoa hồng', 0xFF14305E, 0xFFE8C472, false, image: 'hoa_hong'),
  garden('img_vuon_hoa', 'Vườn hoa', 0xFF1F3B2D, 0xFFE8C472, false, image: 'vuon_hoa'),
  persian('img_ba_tu', 'Ba Tư', 0xFF5B2B14, 0xFFE8C472, false, image: 'ba_tu'),
  jewelled('img_dinh_ngoc', 'Đính ngọc', 0xFF4A0D2B, 0xFFE8C472, false, image: 'dinh_ngoc'),
  marbled('img_cam_thach', 'Cẩm thạch', 0xFF17365C, 0xFFE8C472, false, image: 'cam_thach'),
  sunburst('img_mat_troi', 'Tia nắng', 0xFF12151C, 0xFFE8C472, false, image: 'mat_troi'),
  cranes('img_hac_vang', 'Hạc vàng', 0xFF142B4C, 0xFFE8C472, false, image: 'hac_vang'),
  astronomy('img_thien_van', 'Thiên văn', 0xFF161A45, 0xFFE8C472, false, image: 'thien_van'),
  frame('photo_classic_frame', 'Khung ảnh', 0xFF2B241E, 0xFFE3C07B, true),
  bottomBand('photo_bottom_band', 'Dải đáy', 0xFF1F2A38, 0xFFE86A33, true),
  plaque('photo_frosted_plaque', 'Thẻ nổi', 0xFFF7F2E8, 0xFF2E5A4C, true),
  magazine('photo_magazine_top', 'Tạp chí', 0xFF1C2331, 0xFFD9463E, true),
  hardcover3d('photo_3d_hardcover', 'Bìa 3D', 0xFF231D1A, 0xFFD9A648, true),
  floating3d('photo_3d_floating_card', 'Nổi 3D', 0xFF1A2230, 0xFF56CCF2, true),
  poster('photo_cinema_poster', 'Poster', 0xFF14161D, 0xFFF2C94C, true),
  royal('photo_gold_royal', 'Hoàng kim', 0xFF2A1C16, 0xFFE5B84B, true),
  gallery('photo_polaroid_gallery', 'Triển lãm', 0xFFF5EFE4, 0xFF7A3E24, true),
  crystal3d('photo_3d_crystal_prism', 'Kính 3D', 0xFF161E2E, 0xFF7DD3FC, true),
  ribbon('photo_ribbon_banner', 'Ruy băng', 0xFF1B1F2A, 0xFFC8322B, true),
  // Khung hoa văn phủ lên ảnh bìa cũ.
  goldFiligree('photo_gold_filigree', 'Văn vàng', 0xFF231A10, 0xFFE5B84B, true),
  baroque('photo_baroque', 'Baroque', 0xFF2A0F14, 0xFFE0AE52, true),
  decoFrame('photo_art_deco', 'Art Deco', 0xFF0F1C22, 0xFFE8C66A, true),
  sealFrame('photo_seal_frame', 'Triện vàng', 0xFF3A0C08, 0xFFE9B949, true),
  neonFrame('photo_neon_hud', 'Neon', 0xFF0B0A1C, 0xFF00F0FF, true),
  // Bìa hoa văn vẽ mới.
  cyberpunk('art_cyberpunk', 'Cyberpunk', 0xFF240A45, 0xFF00F0FF, false),
  royalCrest('art_royal_crest', 'Quý tộc', 0xFF14264F, 0xFFE3BC5C, false),
  imperial('art_imperial', 'Cung đình', 0xFFA3150F, 0xFFF0C24F, false),
  lotus('art_lotus', 'Sen vàng', 0xFF0B4F4A, 0xFFE9C46A, false),
  galaxy('art_galaxy', 'Tinh vân', 0xFF17114A, 0xFFF2D27A, false),
  artNouveau('art_nouveau', 'Hoa leo', 0xFFF5EBD3, 0xFFB08A3E, false),
  sakura('art_sakura', 'Anh đào', 0xFFFFD9E2, 0xFFC99A45, false),
  gothic('art_gothic', 'Gothic', 0xFF3A0A14, 0xFFC9A45C, false),
  steampunk('art_steampunk', 'Cơ khí', 0xFF4A2E18, 0xFFD09A4E, false),
  mandala('art_mandala', 'Mandala', 0xFF1C1145, 0xFFE7C069, false),
  classicPaper('classic_paper', 'Cổ điển', 0xFFF3E6CE, 0xFF7A3E24, false),
  minimal('modern_minimal', 'Tối giản', 0xFF1F2733, 0xFFE86A33, false),
  mystic('mystic_warm', 'Huyền huyễn', 0xFF2B1C24, 0xFFD9A648, false),
  literary('elegant_literary', 'Văn học', 0xFFEAF0EA, 0xFF2E5A4C, false),
  leather('handcrafted_leather', 'Bìa da', 0xFF5A2B1D, 0xFFE3C07B, false),
  tome3d('collector_3d_gilded_tome', 'Cổ thư 3D', 0xFF17362D, 0xFFE5BE67, false),
  relief3d(
      'sculpted_3d_relief_edition', 'Phù điêu 3D', 0xFF1E293B, 0xFFE6A95C, false);

  const BookCoverTemplate(
      this.keyName, this.label, this.swatchHex, this.accentHex, this.keepsImage,
      {this.image});
  final String keyName;
  final String label;
  final int swatchHex;
  final int accentHex;
  final bool keepsImage;
  /// Tên tệp ảnh nền trong assets/covers/; null là bìa vẽ bằng mã.
  final String? image;

  Color get swatch => Color(swatchHex);
  Color get accent => Color(accentHex);

  /// Mẫu vẽ mới mặc định cho sách không có ảnh bìa.
  static BookCoverTemplate forTitle(String title) {
    final drawn = values.where((t) => !t.keepsImage).toList();
    return drawn[title.hashCode.abs() % drawn.length];
  }

  static const _legacy = {
    'classic_archival': minimal,
    'swiss_poster': minimal,
    'editorial_sepia': classicPaper,
    'botanical_green': tome3d,
    'crimson_cloth': leather,
    'midnight_ink': mystic,
    // Mẫu cũ đã bỏ: sách đang dùng chuyển sang khung hoa văn mới.
    'photo_3d_collector_slipcase': goldFiligree,
    'photo_side_stripe': decoFrame,
    'photo_vignette_glow': baroque,
    'photo_duotone_wash': neonFrame,
    'photo_film_strip': sealFrame,
  };

  static BookCoverTemplate? fromKey(String? key) {
    if (key == null || key.isEmpty) return null;
    for (final t in values) {
      if (t.keyName == key) return t;
    }
    return _legacy[key];
  }
}

/// Danh sách tag gợi ý khi sửa thông tin sách.
const kBookTagChoices = <String>[
  'Tiểu thuyết', 'Phiêu lưu', 'Văn học', 'Self-help', 'Kỹ năng', 'Trinh thám',
  'Truyện tranh', 'Tâm lý', 'Khoa học', 'Huyền huyễn', 'Tình cảm', 'Kịch tính',
  'Kinh dị', 'Tâm lý học', 'Yêu đời', 'Nhân sinh', 'Đạo', 'Khám phá',
];

enum ReaderPaperTheme {
  bookBrown('book_brown', 'Giấy cổ điển', Color(0xFFEBDDC0), Color(0xFF1A140E), false),
  warmCream('warm_cream', 'Giấy vàng ấm', Color(0xFFE5D5B5), Color(0xFF1A140E), false),
  pureWhite('pure_white', 'Giấy ngà sáng', Color(0xFFE8E2D2), Color(0xFF1A140E), false),
  einkWhite('eink_white', 'Giấy trắng', Color(0xFFFAFAFA), Color(0xFF18181B), false),
  matchaCeladon('matcha_celadon', 'Trà xanh ngọc', Color(0xFFE3ECE1), Color(0xFF18241A), false),
  sakuraSilk('sakura_silk', 'Lụa hồng đào', Color(0xFFF6E7E8), Color(0xFF2A181A), false),
  mistSlateBlue('mist_slate_blue', 'Sương lam mịn', Color(0xFFE2EBF2), Color(0xFF16202A), false),
  darkNight('dark_night', 'Nền tối', Color(0xFF141416), Color(0xFFF4F1EA), true),
  midnightIndigo('midnight_indigo', 'Đêm xanh mực', Color(0xFF121826), Color(0xFFE2E8F0), true);

  const ReaderPaperTheme(
    this.storageKey,
    this.label,
    this.backgroundColor,
    this.textColor,
    this.isDarkPaper,
  );
  final String storageKey;
  final String label;
  final Color backgroundColor;
  final Color textColor;
  final bool isDarkPaper;

  static ReaderPaperTheme fromKey(String? key) {
    return values.firstWhere((e) => e.storageKey == key, orElse: () => bookBrown);
  }
}

enum ReaderScrollDirection {
  vertical('vertical', 'Cuộn dọc'),
  horizontal('horizontal', 'Chạm lật trang');

  const ReaderScrollDirection(this.storageKey, this.label);
  final String storageKey;
  final String label;

  static ReaderScrollDirection fromKey(String? key) {
    return values.firstWhere((e) => e.storageKey == key, orElse: () => vertical);
  }
}

enum HorizontalPageEffect {
  pageCurl('page_curl', 'Lật trang giấy 3D'),
  slide('slide', 'Đẩy ngang'),
  cover('cover', 'Chồng trang'),
  flip3D('flip_3d', 'Gập trang 3D'),
  fade('fade', 'Mờ dần'),
  none('none', 'Không hiệu ứng');

  const HorizontalPageEffect(this.storageKey, this.label);
  final String storageKey;
  final String label;

  static HorizontalPageEffect fromKey(String? key) {
    return values.firstWhere((e) => e.storageKey == key, orElse: () => pageCurl);
  }
}

enum TtsEngineType {
  systemTts('system_tts', 'TTS Hệ thống'),
  vieneuTurbo('vieneu_turbo', 'VieNeu v3 Turbo');

  const TtsEngineType(this.storageKey, this.label);
  final String storageKey;
  final String label;

  static TtsEngineType fromKey(String? key) {
    return values.firstWhere((e) => e.storageKey == key, orElse: () => systemTts);
  }
}

enum ReaderTranslationMode {
  off('off', 'Tắt (Văn bản gốc)'),
  bilingual('bilingual', 'Dịch song ngữ'),
  replace('replace', 'Dịch đè');

  const ReaderTranslationMode(this.storageKey, this.label);
  final String storageKey;
  final String label;

  static ReaderTranslationMode fromKey(String? key) {
    return values.firstWhere((e) => e.storageKey == key, orElse: () => off);
  }
}

class LibraryBook {
  const LibraryBook({
    required this.id,
    required this.title,
    required this.author,
    required this.sourceType,
    this.coverPath,
    this.coverTemplateKey,
    this.coverAccentArgb,
    required this.chapterCount,
    required this.addedAtMillis,
    this.lastOpenedAtMillis = 0,
    this.lastChapterIndex = 0,
    this.lastParagraphIndex = 0,
    this.lastCharOffset = 0,
    this.readingMode = readingModeText,
    this.genre = '',
    this.tags = const [],
    this.readingStatus = BookReadingStatus.reading,
    this.fileSizeBytes = 0,
    this.sourceFilePath,
  });

  static const String readingModeText = 'text';
  static const String readingModeComic = 'comic_image';
  static const String readingModeNativePdf = 'native_pdf';

  final String id;
  final String title;
  final String author;
  final String sourceType; // EPUB, PDF, TXT, MOBI, AZW3, FB2, CBZ, CBR
  final String? coverPath;
  final String? coverTemplateKey;
  final int? coverAccentArgb;
  final int chapterCount;
  final int addedAtMillis;
  final int lastOpenedAtMillis;
  final int lastChapterIndex;
  final int lastParagraphIndex;

  /// Chữ đang nghe / chữ đầu trang đang đọc trong đoạn [lastParagraphIndex].
  final int lastCharOffset;
  final String readingMode;
  final String genre;
  final List<String> tags;
  final BookReadingStatus readingStatus;
  final int fileSizeBytes;
  final String? sourceFilePath;

  bool get isComic =>
      readingMode == readingModeComic ||
      sourceType.toUpperCase() == 'CBZ' ||
      sourceType.toUpperCase() == 'CBR';

  bool get isNativePdf => readingMode == readingModeNativePdf;

  int get currentChapterIndex => lastChapterIndex;
  String get currentChapterTitle => 'Chương ${lastChapterIndex + 1}';
  double get progress => progressPercent / 100;

  int get progressPercent {
    if (readingStatus == BookReadingStatus.completed) return 100;
    if (lastOpenedAtMillis <= 0 && lastChapterIndex <= 0 && lastParagraphIndex <= 0) {
      return 0;
    }
    if (chapterCount <= 1) {
      return lastParagraphIndex > 0 ? 50 : (lastOpenedAtMillis > 0 ? 15 : 0);
    }
    final pct = (((lastChapterIndex + 1) / chapterCount) * 100).round();
    return pct.clamp(1, 99);
  }

  LibraryBook copyWith({
    String? title,
    String? author,
    String? sourceType,
    String? coverPath,
    bool clearCoverPath = false,
    String? coverTemplateKey,
    bool clearCoverTemplate = false,
    int? coverAccentArgb,
    bool clearCoverAccent = false,
    int? chapterCount,
    int? lastOpenedAtMillis,
    int? lastChapterIndex,
    int? lastParagraphIndex,
    int? lastCharOffset,
    String? readingMode,
    String? genre,
    List<String>? tags,
    BookReadingStatus? readingStatus,
    int? fileSizeBytes,
    String? sourceFilePath,
  }) {
    return LibraryBook(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      sourceType: sourceType ?? this.sourceType,
      coverPath: clearCoverPath ? null : (coverPath ?? this.coverPath),
      coverTemplateKey:
          clearCoverTemplate ? null : (coverTemplateKey ?? this.coverTemplateKey),
      coverAccentArgb:
          clearCoverAccent ? null : (coverAccentArgb ?? this.coverAccentArgb),
      chapterCount: chapterCount ?? this.chapterCount,
      addedAtMillis: addedAtMillis,
      lastOpenedAtMillis: lastOpenedAtMillis ?? this.lastOpenedAtMillis,
      lastChapterIndex: lastChapterIndex ?? this.lastChapterIndex,
      lastParagraphIndex: lastParagraphIndex ?? this.lastParagraphIndex,
      lastCharOffset: lastCharOffset ?? this.lastCharOffset,
      readingMode: readingMode ?? this.readingMode,
      genre: genre ?? this.genre,
      tags: tags ?? this.tags,
      readingStatus: readingStatus ?? this.readingStatus,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      sourceFilePath: sourceFilePath ?? this.sourceFilePath,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'sourceType': sourceType,
        'coverPath': coverPath ?? '',
        'coverTemplateKey': coverTemplateKey ?? '',
        'coverAccentArgb': coverAccentArgb,
        'chapterCount': chapterCount,
        'addedAtMillis': addedAtMillis,
        'lastOpenedAtMillis': lastOpenedAtMillis,
        'lastChapterIndex': lastChapterIndex,
        'lastParagraphIndex': lastParagraphIndex,
        'lastCharOffset': lastCharOffset,
        'readingMode': readingMode,
        'genre': genre,
        'tags': tags,
        'readingStatus': readingStatus.storageKey,
        'fileSizeBytes': fileSizeBytes,
        'sourceFilePath': sourceFilePath ?? '',
      };

  factory LibraryBook.fromJson(Map<String, dynamic> json) {
    final cover = (json['coverPath'] as String?)?.trim();
    final template = (json['coverTemplateKey'] as String?)?.trim();
    final srcPath = (json['sourceFilePath'] as String?)?.trim();
    return LibraryBook(
      id: json['id'] as String,
      title: (json['title'] as String?)?.trim().isNotEmpty == true
          ? json['title'] as String
          : 'Sách chưa đặt tên',
      author: (json['author'] as String?)?.trim().isNotEmpty == true
          ? json['author'] as String
          : 'Không rõ tác giả',
      sourceType: (json['sourceType'] as String?) ?? 'EPUB',
      coverPath: cover != null && cover.isNotEmpty ? cover : null,
      coverTemplateKey: template != null && template.isNotEmpty ? template : null,
      coverAccentArgb: json['coverAccentArgb'] as int?,
      chapterCount: ((json['chapterCount'] as num?)?.toInt() ?? 1).clamp(1, 99999),
      addedAtMillis: (json['addedAtMillis'] as num?)?.toInt() ?? 0,
      lastOpenedAtMillis: (json['lastOpenedAtMillis'] as num?)?.toInt() ?? 0,
      lastChapterIndex: (json['lastChapterIndex'] as num?)?.toInt() ?? 0,
      lastParagraphIndex: (json['lastParagraphIndex'] as num?)?.toInt() ?? 0,
      lastCharOffset: (json['lastCharOffset'] as num?)?.toInt() ?? 0,
      readingMode: (json['readingMode'] as String?) ?? readingModeText,
      genre: (json['genre'] as String?) ?? '',
      tags: [
        for (final t in (json['tags'] as List?) ?? const [])
          if (t is String && t.trim().isNotEmpty) t.trim(),
      ],
      readingStatus: BookReadingStatus.fromKey(json['readingStatus'] as String?),
      fileSizeBytes: (json['fileSizeBytes'] as num?)?.toInt() ?? 0,
      sourceFilePath: srcPath != null && srcPath.isNotEmpty ? srcPath : null,
    );
  }
}

class BookCollection {
  const BookCollection({
    required this.id,
    required this.name,
    required this.createdAtMillis,
    this.bookIds = const [],
    this.colorArgb,
  });

  final String id;
  final String name;
  final int createdAtMillis;
  final List<String> bookIds;
  final int? colorArgb;

  BookCollection copyWith({
    String? name,
    List<String>? bookIds,
    int? colorArgb,
    bool clearColor = false,
  }) {
    return BookCollection(
      id: id,
      name: name ?? this.name,
      createdAtMillis: createdAtMillis,
      bookIds: bookIds ?? this.bookIds,
      colorArgb: clearColor ? null : (colorArgb ?? this.colorArgb),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAtMillis': createdAtMillis,
        'bookIds': bookIds,
        if (colorArgb != null) 'colorArgb': colorArgb,
      };

  factory BookCollection.fromJson(Map<String, dynamic> json) {
    return BookCollection(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? 'Bộ sưu tập',
      createdAtMillis: (json['createdAtMillis'] as num?)?.toInt() ?? 0,
      bookIds: (json['bookIds'] as List<dynamic>? ?? const []).cast<String>(),
      colorArgb: (json['colorArgb'] as num?)?.toInt(),
    );
  }
}

class ExternalAudiobookItem {
  const ExternalAudiobookItem({
    required this.id,
    required this.title,
    required this.author,
    this.genre = 'Sách nói',
    this.coverPath,
    this.coverTemplateKey,
    this.coverAccentArgb,
    this.readingStatus = BookReadingStatus.reading,
    required this.filePath,
    required this.durationMs,
    this.positionMs = 0,
    required this.addedAtMillis,
  });

  final String id;
  final String title;
  final String author;
  final String genre;
  final String? coverPath;
  final String? coverTemplateKey;
  final int? coverAccentArgb;
  final BookReadingStatus readingStatus;
  final String filePath;
  final int durationMs;
  final int positionMs;
  final int addedAtMillis;

  double get progressFraction =>
      durationMs > 0 ? (positionMs / durationMs).clamp(0.0, 1.0) : 0.0;

  ExternalAudiobookItem copyWith({
    String? title,
    String? author,
    String? genre,
    String? coverPath,
    bool clearCoverPath = false,
    String? coverTemplateKey,
    bool clearCoverTemplate = false,
    int? coverAccentArgb,
    bool clearCoverAccent = false,
    BookReadingStatus? readingStatus,
    int? durationMs,
    int? positionMs,
  }) {
    return ExternalAudiobookItem(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      genre: genre ?? this.genre,
      coverPath: clearCoverPath ? null : (coverPath ?? this.coverPath),
      coverTemplateKey:
          clearCoverTemplate ? null : (coverTemplateKey ?? this.coverTemplateKey),
      coverAccentArgb:
          clearCoverAccent ? null : (coverAccentArgb ?? this.coverAccentArgb),
      readingStatus: readingStatus ?? this.readingStatus,
      filePath: filePath,
      durationMs: durationMs ?? this.durationMs,
      positionMs: positionMs ?? this.positionMs,
      addedAtMillis: addedAtMillis,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'genre': genre,
        'coverPath': coverPath ?? '',
        'coverTemplateKey': coverTemplateKey ?? '',
        'coverAccentArgb': coverAccentArgb,
        'readingStatus': readingStatus.storageKey,
        'filePath': filePath,
        'durationMs': durationMs,
        'positionMs': positionMs,
        'addedAtMillis': addedAtMillis,
      };

  factory ExternalAudiobookItem.fromJson(Map<String, dynamic> json) {
    final cover = (json['coverPath'] as String?)?.trim();
    final tmpl = (json['coverTemplateKey'] as String?)?.trim();
    return ExternalAudiobookItem(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? 'Sách nói',
      author: (json['author'] as String?) ?? 'Không rõ tác giả',
      genre: (json['genre'] as String?) ?? 'Sách nói',
      coverPath: cover != null && cover.isNotEmpty ? cover : null,
      coverTemplateKey: tmpl != null && tmpl.isNotEmpty ? tmpl : null,
      coverAccentArgb: (json['coverAccentArgb'] as num?)?.toInt(),
      readingStatus: BookReadingStatus.fromKey(json['readingStatus'] as String?),
      filePath: (json['filePath'] as String?) ?? '',
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      addedAtMillis: (json['addedAtMillis'] as num?)?.toInt() ?? 0,
    );
  }
}

class AudiobookCollection {
  const AudiobookCollection({
    required this.id,
    required this.name,
    required this.createdAtMillis,
    this.audiobookIds = const [],
    this.colorArgb,
  });

  final String id;
  final String name;
  final int createdAtMillis;
  final List<String> audiobookIds;
  final int? colorArgb;

  AudiobookCollection copyWith({
    String? name,
    List<String>? audiobookIds,
    int? colorArgb,
  }) {
    return AudiobookCollection(
      id: id,
      name: name ?? this.name,
      createdAtMillis: createdAtMillis,
      audiobookIds: audiobookIds ?? this.audiobookIds,
      colorArgb: colorArgb ?? this.colorArgb,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAtMillis': createdAtMillis,
        'audiobookIds': audiobookIds,
        if (colorArgb != null) 'colorArgb': colorArgb,
      };

  factory AudiobookCollection.fromJson(Map<String, dynamic> json) {
    return AudiobookCollection(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? 'Bộ sưu tập sách nói',
      createdAtMillis: (json['createdAtMillis'] as num?)?.toInt() ?? 0,
      audiobookIds:
          (json['audiobookIds'] as List<dynamic>? ?? const []).cast<String>(),
      colorArgb: (json['colorArgb'] as num?)?.toInt(),
    );
  }
}

/// Danh sách chương nạp lười: tìm chương theo nội dung chỉ trong số đã nạp.
abstract interface class ChapterIndexLookup {
  int indexOfParagraphs(List<String> paragraphs);
}

/// Danh sách chương đọc được tên mà không phải nạp nội dung.
abstract interface class ChapterTitles {
  String titleAt(int index);
}

/// Nội dung chương đứng sau chương có các đoạn [current]; null = hết sách.
List<String>? paragraphsAfter(
    List<LibraryChapterContent> chapters, List<String> current) {
  final i = chapterIndexOf(chapters, current);
  return i >= 0 && i + 1 < chapters.length ? chapters[i + 1].paragraphs : null;
}

/// Chương có đúng các đoạn này (danh sách nạp lại từ máy thì so nội dung).
int chapterIndexOf(
    List<LibraryChapterContent> chapters, List<String> paragraphs) {
  if (chapters is ChapterIndexLookup) {
    return (chapters as ChapterIndexLookup).indexOfParagraphs(paragraphs);
  }
  final i = chapters.indexWhere((c) => identical(c.paragraphs, paragraphs));
  if (i >= 0) return i;
  return chapters.indexWhere((c) =>
      c.paragraphs.length == paragraphs.length &&
      Iterable<int>.generate(paragraphs.length)
          .every((p) => c.paragraphs[p] == paragraphs[p]));
}

class LibraryChapterContent {
  const LibraryChapterContent({
    required this.index,
    required this.title,
    required this.paragraphs,
  });

  final int index;
  final String title;
  final List<String> paragraphs;

  Map<String, dynamic> toJson() => {
        'index': index,
        'title': title,
        'paragraphs': paragraphs,
      };

  factory LibraryChapterContent.fromJson(Map<String, dynamic> json) {
    return LibraryChapterContent(
      index: (json['index'] as num?)?.toInt() ?? 0,
      title: (json['title'] as String?) ?? 'Chương',
      paragraphs:
          (json['paragraphs'] as List<dynamic>? ?? const []).cast<String>(),
    );
  }
}

class ReaderPreferences {
  const ReaderPreferences({
    this.fontSize = 18.0,
    this.lineHeight = 1.65,
    this.pageMargin = 20.0,
    this.justifyText = true,
    this.paperTheme = ReaderPaperTheme.bookBrown,
    this.scrollDirection = ReaderScrollDirection.vertical,
    this.pageEffect = HorizontalPageEffect.pageCurl,
    this.ttsEngine = TtsEngineType.systemTts,
    this.speechRate = 1.0,
    this.translationMode = ReaderTranslationMode.off,
  });

  final double fontSize;
  final double lineHeight;
  final double pageMargin;
  final bool justifyText;
  final ReaderPaperTheme paperTheme;
  final ReaderScrollDirection scrollDirection;
  final HorizontalPageEffect pageEffect;
  final TtsEngineType ttsEngine;
  final double speechRate;
  final ReaderTranslationMode translationMode;

  ReaderPreferences copyWith({
    double? fontSize,
    double? lineHeight,
    double? pageMargin,
    bool? justifyText,
    ReaderPaperTheme? paperTheme,
    ReaderScrollDirection? scrollDirection,
    HorizontalPageEffect? pageEffect,
    TtsEngineType? ttsEngine,
    double? speechRate,
    ReaderTranslationMode? translationMode,
  }) {
    return ReaderPreferences(
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      pageMargin: pageMargin ?? this.pageMargin,
      justifyText: justifyText ?? this.justifyText,
      paperTheme: paperTheme ?? this.paperTheme,
      scrollDirection: scrollDirection ?? this.scrollDirection,
      pageEffect: pageEffect ?? this.pageEffect,
      ttsEngine: ttsEngine ?? this.ttsEngine,
      speechRate: speechRate ?? this.speechRate,
      translationMode: translationMode ?? this.translationMode,
    );
  }
}

class DuplicateBookGroup {
  const DuplicateBookGroup({
    required this.groupKey,
    required this.displayTitle,
    required this.books,
  });

  final String groupKey;
  final String displayTitle;
  final List<LibraryBook> books;
}

class PendingImportItem {
  const PendingImportItem({
    required this.filePath,
    required this.fileName,
    required this.extension,
    this.comic = false,
    this.scanned = false,
  });

  final String filePath;
  final String fileName;
  final String extension;

  /// Truyện tranh nén (kể cả tệp .zip toàn ảnh).
  final bool comic;

  /// PDF chỉ có ảnh, không có chữ.
  final bool scanned;

  String get baseName {
    final idx = fileName.lastIndexOf('.');
    return idx > 0 ? fileName.substring(0, idx) : fileName;
  }

  bool get isEpub => extension.toLowerCase() == 'epub';
  bool get isComic =>
      comic ||
      extension.toLowerCase() == 'cbz' ||
      extension.toLowerCase() == 'cbr';
}

enum ImportFlowStep {
  idle,
  collectionNamePrompt,
  textBookScanChoice,
  importingProgress,
  completedSummary,
  error,
}

class LibraryImportFlowState {
  const LibraryImportFlowState({
    this.step = ImportFlowStep.idle,
    this.pendingItems = const [],
    this.targetCollectionName,
    this.progress = 0.0,
    this.statusDetail = '',
    this.summaryMessage = '',
    this.importedBooks = const [],
    this.errorMessage = '',
  });

  final ImportFlowStep step;
  final List<PendingImportItem> pendingItems;
  final String? targetCollectionName;
  final double progress;
  final String statusDetail;
  final String summaryMessage;
  final List<LibraryBook> importedBooks;
  final String errorMessage;

  static const idle = LibraryImportFlowState();
}

enum BookActionStep {
  idle,
  translateModeChoice,
  translating,
  translateCompleted,
  cleaning,
  cleanCompleted,
  error,
}

class LibraryBookActionState {
  const LibraryBookActionState({
    this.step = BookActionStep.idle,
    this.book,
    this.translationMode = ReaderTranslationMode.bilingual,
    this.progress = 0.0,
    this.statusDetail = '',
    this.summary = '',
    this.errorMessage = '',
  });

  final BookActionStep step;
  final LibraryBook? book;
  final ReaderTranslationMode translationMode;
  final double progress;
  final String statusDetail;
  final String summary;
  final String errorMessage;

  static const idle = LibraryBookActionState();
}

class AudiobookPlaybackState {
  const AudiobookPlaybackState({
    this.activeItem,
    this.isPlaying = false,
    this.positionMs = 0,
    this.durationMs = 0,
    this.speed = 1.0,
  });

  final ExternalAudiobookItem? activeItem;
  final bool isPlaying;
  final int positionMs;
  final int durationMs;
  final double speed;

  AudiobookPlaybackState copyWith({
    ExternalAudiobookItem? activeItem,
    bool clearActive = false,
    bool? isPlaying,
    int? positionMs,
    int? durationMs,
    double? speed,
  }) {
    return AudiobookPlaybackState(
      activeItem: clearActive ? null : (activeItem ?? this.activeItem),
      isPlaying: isPlaying ?? this.isPlaying,
      positionMs: positionMs ?? this.positionMs,
      durationMs: durationMs ?? this.durationMs,
      speed: speed ?? this.speed,
    );
  }
}

/// Vietnamese diacritic-insensitive search normalizer matching `BookLibraryScreen.kt`.
String normalizeVietnameseQuery(String raw) {
  final lower = raw.trim().toLowerCase();
  if (lower.isEmpty) return '';
  const map = {
    'à': 'a', 'á': 'a', 'ả': 'a', 'ã': 'a', 'ạ': 'a',
    'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ẳ': 'a', 'ẵ': 'a', 'ặ': 'a',
    'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ẩ': 'a', 'ẫ': 'a', 'ậ': 'a',
    'đ': 'd',
    'è': 'e', 'é': 'e', 'ẻ': 'e', 'ẽ': 'e', 'ẹ': 'e',
    'ê': 'e', 'ề': 'e', 'ế': 'e', 'ể': 'e', 'ễ': 'e', 'ệ': 'e',
    'ì': 'i', 'í': 'i', 'ỉ': 'i', 'ĩ': 'i', 'ị': 'i',
    'ò': 'o', 'ó': 'o', 'ỏ': 'o', 'õ': 'o', 'ọ': 'o',
    'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ổ': 'o', 'ỗ': 'o', 'ộ': 'o',
    'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ở': 'o', 'ỡ': 'o', 'ợ': 'o',
    'ù': 'u', 'ú': 'u', 'ủ': 'u', 'ũ': 'u', 'ụ': 'u',
    'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ử': 'u', 'ữ': 'u', 'ự': 'u',
    'ỳ': 'y', 'ý': 'y', 'ỷ': 'y', 'ỹ': 'y', 'ỵ': 'y',
  };
  final sb = StringBuffer();
  for (final ch in lower.split('')) {
    sb.write(map[ch] ?? ch);
  }
  return sb.toString().replaceAll(RegExp(r'\s+'), ' ');
}

String formatBytesCompact(int bytes) {
  if (bytes <= 0) return '—';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

String formatDurationMs(int ms) {
  final totalSec = (ms / 1000).floor().clamp(0, 999999);
  final hours = totalSec ~/ 3600;
  final minutes = (totalSec % 3600) ~/ 60;
  final seconds = totalSec % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}
