import 'dart:convert';

/// 6-toggle Cleanbook pipeline options matching `CleaningOptions` in Kotlin.
class CleaningOptions {
  const CleaningOptions({
    this.cleanLinks = true,
    this.fixFonts = true,
    this.fixSpelling = true,
    this.fixWhitespace = true,
    this.optimizeContent = true,
    this.enableSemanticLayer2 = false,
  });

  final bool cleanLinks;
  final bool fixFonts;
  final bool fixSpelling;
  final bool fixWhitespace;
  final bool optimizeContent;
  final bool enableSemanticLayer2;

  CleaningOptions copyWith({
    bool? cleanLinks,
    bool? fixFonts,
    bool? fixSpelling,
    bool? fixWhitespace,
    bool? optimizeContent,
    bool? enableSemanticLayer2,
  }) {
    return CleaningOptions(
      cleanLinks: cleanLinks ?? this.cleanLinks,
      fixFonts: fixFonts ?? this.fixFonts,
      fixSpelling: fixSpelling ?? this.fixSpelling,
      fixWhitespace: fixWhitespace ?? this.fixWhitespace,
      optimizeContent: optimizeContent ?? this.optimizeContent,
      enableSemanticLayer2: enableSemanticLayer2 ?? this.enableSemanticLayer2,
    );
  }

  Map<String, dynamic> toJson() => {
        'cleanLinks': cleanLinks,
        'fixFonts': fixFonts,
        'fixSpelling': fixSpelling,
        'fixWhitespace': fixWhitespace,
        'optimizeContent': optimizeContent,
        'enableSemanticLayer2': enableSemanticLayer2,
      };

  factory CleaningOptions.fromJson(Map<String, dynamic> json) => CleaningOptions(
        cleanLinks: (json['cleanLinks'] as bool?) ?? true,
        fixFonts: (json['fixFonts'] as bool?) ?? true,
        fixSpelling: (json['fixSpelling'] as bool?) ?? true,
        fixWhitespace: (json['fixWhitespace'] as bool?) ?? true,
        optimizeContent: (json['optimizeContent'] as bool?) ?? true,
        enableSemanticLayer2: (json['enableSemanticLayer2'] as bool?) ?? false,
      );
}

enum PipelineStep {
  step0UnpackContext('Bước 0 · Giải nén & Ngữ cảnh'),
  step1CleanJunk('Bước 1 · Dọn link rác & quảng cáo'),
  step2UnifyFont('Bước 2 · Phông chữ, hội thoại & nối đoạn'),
  step3NormalizeWhitespace('Bước 3 · Khoảng trắng & dấu câu'),
  step4ProofreadPack('Bước 4 · Hiệu đính tiếng Việt & Đóng gói');

  const PipelineStep(this.label);
  final String label;
}

enum StepState { pending, running, completed, failed }

enum ProcessingPhase { idle, running, completed, error, cancelled }

enum CleanbookSaveMode {
  saveNewFile('Lưu thành tệp EPUB mới'),
  importToLibrary('Lưu & Nhập thẳng vào Thư viện sách'),
  overwriteOriginal('Ghi đè lên sách gốc'),
  historyOnly('Chỉ lưu vào lịch sử');

  const CleanbookSaveMode(this.label);
  final String label;
}

enum ManualReadingMode {
  verticalScroll('Cuộn dọc'),
  horizontalSwipe('Lướt ngang');

  const ManualReadingMode(this.label);
  final String label;
}

enum ManualEditorMode {
  keepCleaned('Tiếp tục sửa bản đã làm sạch'),
  startFromOriginal('Sửa từ văn bản gốc ban đầu');

  const ManualEditorMode(this.label);
  final String label;
}

enum SpacingRepairScope {
  currentChapter('Chương hiện tại'),
  wholeBook('Toàn bộ sách');

  const SpacingRepairScope(this.label);
  final String label;
}

class CleanbookMetadata {
  const CleanbookMetadata({
    required this.title,
    required this.author,
    this.genre = '',
    this.language = 'vi',
    this.coverPath,
    this.coverTemplateKey,
    this.coverAccentArgb,
  });

  final String title;
  final String author;
  final String genre;
  final String language;
  final String? coverPath;
  final String? coverTemplateKey;
  final int? coverAccentArgb;

  CleanbookMetadata copyWith({
    String? title,
    String? author,
    String? genre,
    String? language,
    String? coverPath,
  }) {
    return CleanbookMetadata(
      title: title ?? this.title,
      author: author ?? this.author,
      genre: genre ?? this.genre,
      language: language ?? this.language,
      coverPath: coverPath ?? this.coverPath,
      coverTemplateKey: coverTemplateKey,
      coverAccentArgb: coverAccentArgb,
    );
  }
}

class BookContextInfo {
  const BookContextInfo({
    required this.genre,
    required this.properNouns,
  });

  final String genre;
  final List<String> properNouns;
}

class CleaningStats {
  const CleaningStats({
    this.totalChapters = 0,
    this.junkLinksRemoved = 0,
    this.whitespaceFixes = 0,
    this.spellingFixes = 0,
    this.mergedParagraphs = 0,
    this.headersFootersRemoved = 0,
    this.footnotesRemoved = 0,
    this.unicodeSanitized = 0,
    this.dialoguesFormatted = 0,
    this.imagesOptimized = 0,
    this.semanticLayer2Fixes = 0,
  });

  final int totalChapters;
  final int junkLinksRemoved;
  final int whitespaceFixes;
  final int spellingFixes;
  final int mergedParagraphs;
  final int headersFootersRemoved;
  final int footnotesRemoved;
  final int unicodeSanitized;
  final int dialoguesFormatted;
  final int imagesOptimized;
  final int semanticLayer2Fixes;

  int get totalFixes =>
      junkLinksRemoved +
      whitespaceFixes +
      spellingFixes +
      mergedParagraphs +
      headersFootersRemoved +
      footnotesRemoved +
      unicodeSanitized +
      dialoguesFormatted +
      semanticLayer2Fixes;

  CleaningStats copyWith({
    int? totalChapters,
    int? junkLinksRemoved,
    int? whitespaceFixes,
    int? spellingFixes,
    int? mergedParagraphs,
    int? headersFootersRemoved,
    int? footnotesRemoved,
    int? unicodeSanitized,
    int? dialoguesFormatted,
    int? imagesOptimized,
    int? semanticLayer2Fixes,
  }) {
    return CleaningStats(
      totalChapters: totalChapters ?? this.totalChapters,
      junkLinksRemoved: junkLinksRemoved ?? this.junkLinksRemoved,
      whitespaceFixes: whitespaceFixes ?? this.whitespaceFixes,
      spellingFixes: spellingFixes ?? this.spellingFixes,
      mergedParagraphs: mergedParagraphs ?? this.mergedParagraphs,
      headersFootersRemoved: headersFootersRemoved ?? this.headersFootersRemoved,
      footnotesRemoved: footnotesRemoved ?? this.footnotesRemoved,
      unicodeSanitized: unicodeSanitized ?? this.unicodeSanitized,
      dialoguesFormatted: dialoguesFormatted ?? this.dialoguesFormatted,
      imagesOptimized: imagesOptimized ?? this.imagesOptimized,
      semanticLayer2Fixes: semanticLayer2Fixes ?? this.semanticLayer2Fixes,
    );
  }
}

class DiffEntry {
  const DiffEntry({
    required this.id,
    required this.chapterIndex,
    required this.chapterTitle,
    required this.paragraphIndex,
    required this.originalText,
    required this.cleanedText,
    required this.reason,
    this.accepted = true,
  });

  final String id;
  final int chapterIndex;
  final String chapterTitle;
  final int paragraphIndex;
  final String originalText;
  final String cleanedText;
  final String reason;
  final bool accepted;

  DiffEntry copyWith({bool? accepted, String? cleanedText}) {
    return DiffEntry(
      id: id,
      chapterIndex: chapterIndex,
      chapterTitle: chapterTitle,
      paragraphIndex: paragraphIndex,
      originalText: originalText,
      cleanedText: cleanedText ?? this.cleanedText,
      reason: reason,
      accepted: accepted ?? this.accepted,
    );
  }
}

class GroupedSpellingFix {
  const GroupedSpellingFix({
    required this.id,
    required this.wrongWord,
    required this.correctWord,
    required this.occurrenceCount,
    required this.sourceLabel,
    this.sampleContext = '',
    this.selected = true,
  });

  final String id;
  final String wrongWord;
  final String correctWord;
  final int occurrenceCount;
  final String sourceLabel;
  final String sampleContext;
  final bool selected;

  GroupedSpellingFix copyWith({bool? selected}) {
    return GroupedSpellingFix(
      id: id,
      wrongWord: wrongWord,
      correctWord: correctWord,
      occurrenceCount: occurrenceCount,
      sourceLabel: sourceLabel,
      sampleContext: sampleContext,
      selected: selected ?? this.selected,
    );
  }
}

class SuspiciousSentenceEntry {
  const SuspiciousSentenceEntry({
    required this.id,
    required this.chapterIndex,
    required this.chapterTitle,
    required this.paragraphIndex,
    required this.flaggedToken,
    required this.originalSentence,
    this.suggestedSentence,
    required this.reason,
    this.suggestionAccepted = false,
    this.resolved = false,
  });

  final String id;
  final int chapterIndex;
  final String chapterTitle;
  final int paragraphIndex;
  final String flaggedToken;
  final String originalSentence;
  final String? suggestedSentence;
  final String reason;
  final bool suggestionAccepted;
  final bool resolved;

  SuspiciousSentenceEntry copyWith({
    String? originalSentence,
    String? suggestedSentence,
    bool? suggestionAccepted,
    bool? resolved,
  }) {
    return SuspiciousSentenceEntry(
      id: id,
      chapterIndex: chapterIndex,
      chapterTitle: chapterTitle,
      paragraphIndex: paragraphIndex,
      flaggedToken: flaggedToken,
      originalSentence: originalSentence ?? this.originalSentence,
      suggestedSentence: suggestedSentence ?? this.suggestedSentence,
      reason: reason,
      suggestionAccepted: suggestionAccepted ?? this.suggestionAccepted,
      resolved: resolved ?? this.resolved,
    );
  }
}

class ManualChapterContent {
  const ManualChapterContent({
    required this.index,
    required this.title,
    required this.originalParagraphs,
    required this.currentParagraphs,
  });

  final int index;
  final String title;
  final List<String> originalParagraphs;
  final List<String> currentParagraphs;

  ManualChapterContent copyWith({
    int? index,
    String? title,
    List<String>? originalParagraphs,
    List<String>? currentParagraphs,
  }) {
    return ManualChapterContent(
      index: index ?? this.index,
      title: title ?? this.title,
      originalParagraphs: originalParagraphs ?? this.originalParagraphs,
      currentParagraphs: currentParagraphs ?? this.currentParagraphs,
    );
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'title': title,
        'originalParagraphs': originalParagraphs,
        'currentParagraphs': currentParagraphs,
      };

  factory ManualChapterContent.fromJson(Map<String, dynamic> json) =>
      ManualChapterContent(
        index: (json['index'] as num?)?.toInt() ?? 0,
        title: (json['title'] as String?) ?? 'Chương',
        originalParagraphs:
            (json['originalParagraphs'] as List<dynamic>? ?? const [])
                .cast<String>(),
        currentParagraphs:
            (json['currentParagraphs'] as List<dynamic>? ?? const [])
                .cast<String>(),
      );
}

class ManualTocEntry {
  const ManualTocEntry({
    required this.id,
    required this.chapterIndex,
    required this.paragraphIndex,
    required this.title,
  });

  final String id;
  final int chapterIndex;
  final int paragraphIndex;
  final String title;
}

class ManualSearchMatch {
  const ManualSearchMatch({
    required this.chapterIndex,
    required this.paragraphIndex,
    required this.startOffset,
    required this.endOffset,
  });

  final int chapterIndex;
  final int paragraphIndex;
  final int startOffset;
  final int endOffset;
}

class SpacingChangeItem {
  const SpacingChangeItem({
    required this.id,
    required this.chapterIndex,
    required this.chapterTitle,
    required this.paragraphIndex,
    required this.before,
    required this.after,
    this.accepted = true,
  });

  final String id;
  final int chapterIndex;
  final String chapterTitle;
  final int paragraphIndex;
  final String before;
  final String after;
  final bool accepted;

  SpacingChangeItem copyWith({bool? accepted}) => SpacingChangeItem(
        id: id,
        chapterIndex: chapterIndex,
        chapterTitle: chapterTitle,
        paragraphIndex: paragraphIndex,
        before: before,
        after: after,
        accepted: accepted ?? this.accepted,
      );
}

class SpacingSelfTestResult {
  const SpacingSelfTestResult({
    required this.name,
    required this.input,
    required this.expected,
    required this.actual,
    required this.passed,
  });

  final String name;
  final String input;
  final String expected;
  final String actual;
  final bool passed;
}

class CustomReplaceRule {
  const CustomReplaceRule({
    required this.id,
    required this.findText,
    required this.replaceText,
  });

  final String id;
  final String findText;
  final String replaceText;

  Map<String, dynamic> toJson() => {
        'id': id,
        'findText': findText,
        'replaceText': replaceText,
      };

  factory CustomReplaceRule.fromJson(Map<String, dynamic> json) =>
      CustomReplaceRule(
        id: (json['id'] as String?) ?? '',
        findText: (json['findText'] as String?) ?? '',
        replaceText: (json['replaceText'] as String?) ?? '',
      );
}

class ErrorMemoryRule {
  const ErrorMemoryRule({
    required this.id,
    required this.wrongText,
    required this.correctText,
    this.hitCount = 1,
  });

  final String id;
  final String wrongText;
  final String correctText;
  final int hitCount;

  Map<String, dynamic> toJson() => {
        'id': id,
        'wrongText': wrongText,
        'correctText': correctText,
        'hitCount': hitCount,
      };

  factory ErrorMemoryRule.fromJson(Map<String, dynamic> json) => ErrorMemoryRule(
        id: (json['id'] as String?) ?? '',
        wrongText: (json['wrongText'] as String?) ?? '',
        correctText: (json['correctText'] as String?) ?? '',
        hitCount: (json['hitCount'] as num?)?.toInt() ?? 1,
      );
}

enum FileRecordStatus {
  cleaned('Đã làm sạch'),
  draft('Bản nháp');

  const FileRecordStatus(this.label);
  final String label;
}

class CleanedFileHistory {
  const CleanedFileHistory({
    required this.id,
    required this.fileName,
    required this.sourceType,
    required this.status,
    required this.totalFixes,
    required this.junkLinksFixed,
    required this.whitespaceFixed,
    required this.spellingFixed,
    required this.chapterCount,
    required this.processedAtMillis,
    this.savedFilePath,
    this.sourceFilePath,
    this.libraryBookId,
  });

  final String id;
  final String fileName;
  final String sourceType;
  final FileRecordStatus status;
  final int totalFixes;
  final int junkLinksFixed;
  final int whitespaceFixed;
  final int spellingFixed;
  final int chapterCount;
  final int processedAtMillis;
  final String? savedFilePath;
  final String? sourceFilePath;
  final String? libraryBookId;

  Map<String, dynamic> toJson() => {
        'id': id,
        'fileName': fileName,
        'sourceType': sourceType,
        'status': status.name,
        'totalFixes': totalFixes,
        'junkLinksFixed': junkLinksFixed,
        'whitespaceFixed': whitespaceFixed,
        'spellingFixed': spellingFixed,
        'chapterCount': chapterCount,
        'processedAtMillis': processedAtMillis,
        'savedFilePath': savedFilePath,
        'sourceFilePath': sourceFilePath,
        'libraryBookId': libraryBookId,
      };

  factory CleanedFileHistory.fromJson(Map<String, dynamic> json) =>
      CleanedFileHistory(
        id: (json['id'] as String?) ?? '',
        fileName: (json['fileName'] as String?) ?? 'Sách',
        sourceType: (json['sourceType'] as String?) ?? 'EPUB',
        status: (json['status'] as String?) == 'draft'
            ? FileRecordStatus.draft
            : FileRecordStatus.cleaned,
        totalFixes: (json['totalFixes'] as num?)?.toInt() ?? 0,
        junkLinksFixed: (json['junkLinksFixed'] as num?)?.toInt() ?? 0,
        whitespaceFixed: (json['whitespaceFixed'] as num?)?.toInt() ?? 0,
        spellingFixed: (json['spellingFixed'] as num?)?.toInt() ?? 0,
        chapterCount: (json['chapterCount'] as num?)?.toInt() ?? 1,
        processedAtMillis: (json['processedAtMillis'] as num?)?.toInt() ?? 0,
        savedFilePath: json['savedFilePath'] as String?,
        sourceFilePath: json['sourceFilePath'] as String?,
        libraryBookId: json['libraryBookId'] as String?,
      );
}

class ProcessingSnapshot {
  const ProcessingSnapshot({
    this.sessionId = '',
    this.phase = ProcessingPhase.idle,
    this.sourceFileName = '',
    this.sourceFilePath = '',
    this.sourceType = 'EPUB',
    this.metadata,
    this.progressFraction = 0.0,
    this.statusDetail = '',
    this.stepStates = const {},
    this.stats = const CleaningStats(),
    this.bookContext,
    this.chapters = const [],
    this.diffs = const [],
    this.groupedSpellingFixes = const [],
    this.suspiciousSentences = const [],
    this.regenerateToc = false,
    this.tocMissingWarning = false,
    this.errorMessage,
  });

  final String sessionId;
  final ProcessingPhase phase;
  final String sourceFileName;
  final String sourceFilePath;
  final String sourceType;
  final CleanbookMetadata? metadata;
  final double progressFraction;
  final String statusDetail;
  final Map<PipelineStep, StepState> stepStates;
  final CleaningStats stats;
  final BookContextInfo? bookContext;
  final List<ManualChapterContent> chapters;
  final List<DiffEntry> diffs;
  final List<GroupedSpellingFix> groupedSpellingFixes;
  final List<SuspiciousSentenceEntry> suspiciousSentences;
  final bool regenerateToc;
  final bool tocMissingWarning;
  final String? errorMessage;

  ProcessingSnapshot copyWith({
    String? sessionId,
    ProcessingPhase? phase,
    String? sourceFileName,
    String? sourceFilePath,
    String? sourceType,
    CleanbookMetadata? metadata,
    double? progressFraction,
    String? statusDetail,
    Map<PipelineStep, StepState>? stepStates,
    CleaningStats? stats,
    BookContextInfo? bookContext,
    List<ManualChapterContent>? chapters,
    List<DiffEntry>? diffs,
    List<GroupedSpellingFix>? groupedSpellingFixes,
    List<SuspiciousSentenceEntry>? suspiciousSentences,
    bool? regenerateToc,
    bool? tocMissingWarning,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ProcessingSnapshot(
      sessionId: sessionId ?? this.sessionId,
      phase: phase ?? this.phase,
      sourceFileName: sourceFileName ?? this.sourceFileName,
      sourceFilePath: sourceFilePath ?? this.sourceFilePath,
      sourceType: sourceType ?? this.sourceType,
      metadata: metadata ?? this.metadata,
      progressFraction: progressFraction ?? this.progressFraction,
      statusDetail: statusDetail ?? this.statusDetail,
      stepStates: stepStates ?? this.stepStates,
      stats: stats ?? this.stats,
      bookContext: bookContext ?? this.bookContext,
      chapters: chapters ?? this.chapters,
      diffs: diffs ?? this.diffs,
      groupedSpellingFixes: groupedSpellingFixes ?? this.groupedSpellingFixes,
      suspiciousSentences: suspiciousSentences ?? this.suspiciousSentences,
      regenerateToc: regenerateToc ?? this.regenerateToc,
      tocMissingWarning: tocMissingWarning ?? this.tocMissingWarning,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

enum BatchCleanPhase { idle, running, readyToSave, completed }

class BatchCleanUiState {
  const BatchCleanUiState({
    this.phase = BatchCleanPhase.idle,
    this.currentIndex = 0,
    this.totalCount = 0,
    this.currentBookName = '',
    this.currentBookProgress = 0.0,
    this.statusDetail = '',
    this.completedCount = 0,
    this.failedCount = 0,
    this.totalFixes = 0,
    this.failedFileNames = const [],
    this.wasCancelled = false,
    this.summaryMessage = '',
  });

  final BatchCleanPhase phase;
  final int currentIndex;
  final int totalCount;
  final String currentBookName;
  final double currentBookProgress;
  final String statusDetail;
  final int completedCount;
  final int failedCount;
  final int totalFixes;
  final List<String> failedFileNames;
  final bool wasCancelled;
  final String summaryMessage;

  static const idle = BatchCleanUiState();
}

String encodeJsonPretty(Object obj) =>
    const JsonEncoder.withIndent('  ').convert(obj);
