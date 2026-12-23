import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../core/services/source_names.dart';
import '../../library/data/book_converter.dart';
import '../../library/models/library_models.dart';
import '../../library/state/library_controller.dart';
import '../../../core/services/background_keeper.dart';
import '../data/cleanbook_pipeline.dart';
import '../models/cleanbook_models.dart';

class PendingCleanImport {
  const PendingCleanImport({
    required this.filePath,
    required this.fileName,
    required this.metadata,
  });

  final String filePath;
  final String fileName;
  final CleanbookMetadata metadata;

  PendingCleanImport copyWith({CleanbookMetadata? metadata}) =>
      PendingCleanImport(
        filePath: filePath,
        fileName: fileName,
        metadata: metadata ?? this.metadata,
      );
}

class _StagedBatchResult {
  const _StagedBatchResult({
    required this.fileName,
    required this.sourceType,
    required this.metadata,
    required this.chapters,
    required this.stats,
  });

  final String fileName;
  final String sourceType;
  final CleanbookMetadata metadata;
  final List<ManualChapterContent> chapters;
  final CleaningStats stats;
}

/// Full Cleanbook State Controller matching `MainViewModel.kt`.
class CleanbookController extends ChangeNotifier {
  @override
  void notifyListeners() {
    BackgroundKeeper.set(
        'cleanbook', _snapshot.phase == ProcessingPhase.running);
    super.notifyListeners();
  }

  CleanbookController({
    required this.libraryController,
    CleanbookPipeline? pipeline,
  }) : _pipeline = pipeline ?? CleanbookPipeline();

  static const _uuid = Uuid();
  static const _keyOptions = 'cleanbook_options_v1';
  static const _keyAutoSave = 'cleanbook_auto_save_draft';
  static const _keyErrorMemoryAuto = 'cleanbook_error_memory_auto';
  static const _keyCustomRules = 'cleanbook_custom_rules_v1';
  static const _keyErrorRules = 'cleanbook_error_memory_rules_v1';
  static const _keyHistory = 'cleanbook_history_v1';
  static const _keySkipUndoConfirm = 'cleanbook_skip_undo_confirm';

  final LibraryController libraryController;
  final CleanbookPipeline _pipeline;

  bool _initialized = false;
  bool get initialized => _initialized;

  CleaningOptions _options = const CleaningOptions();
  CleaningOptions get options => _options;

  bool _autoSaveDraft = true;
  bool get autoSaveDraft => _autoSaveDraft;

  bool _errorMemoryAutoApply = true;
  bool get errorMemoryAutoApply => _errorMemoryAutoApply;

  bool _skipUndoConfirm = false;
  bool get skipUndoConfirm => _skipUndoConfirm;

  List<CustomReplaceRule> _customRules = [];
  List<CustomReplaceRule> get customRules => List.unmodifiable(_customRules);

  List<ErrorMemoryRule> _errorMemoryRules = [];
  List<ErrorMemoryRule> get errorMemoryRules =>
      List.unmodifiable(_errorMemoryRules);

  List<CleanedFileHistory> _recentFiles = [];
  List<CleanedFileHistory> get recentFiles => List.unmodifiable(_recentFiles);

  PendingCleanImport? _pendingImport;
  PendingCleanImport? get pendingImport => _pendingImport;

  bool _isLoadingMetadata = false;
  bool get isLoadingMetadata => _isLoadingMetadata;

  ProcessingSnapshot _snapshot = const ProcessingSnapshot();
  ProcessingSnapshot get snapshot => _snapshot;

  BatchCleanUiState _batchState = BatchCleanUiState.idle;
  BatchCleanUiState get batchState => _batchState;

  bool _isSaving = false;
  bool get isSaving => _isSaving;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  String? _errorBanner;
  String? get errorBanner => _errorBanner;

  bool _cancelSingleRequested = false;
  bool _cancelBatchRequested = false;
  final List<_StagedBatchResult> _stagedBatch = [];

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final optRaw = prefs.getString(_keyOptions);
    if (optRaw != null) {
      try {
        _options = CleaningOptions.fromJson(
          jsonDecode(optRaw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
    _autoSaveDraft = prefs.getBool(_keyAutoSave) ?? true;
    _errorMemoryAutoApply = prefs.getBool(_keyErrorMemoryAuto) ?? true;
    _skipUndoConfirm = prefs.getBool(_keySkipUndoConfirm) ?? false;

    final rulesRaw = prefs.getString(_keyCustomRules);
    if (rulesRaw != null) {
      try {
        _customRules = (jsonDecode(rulesRaw) as List<dynamic>)
            .map((e) => CustomReplaceRule.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    final memRaw = prefs.getString(_keyErrorRules);
    if (memRaw != null) {
      try {
        _errorMemoryRules = (jsonDecode(memRaw) as List<dynamic>)
            .map((e) => ErrorMemoryRule.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    final histRaw = prefs.getString(_keyHistory);
    if (histRaw != null) {
      try {
        _recentFiles = (jsonDecode(histRaw) as List<dynamic>)
            .map((e) => CleanedFileHistory.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    _initialized = true;
    notifyListeners();
  }

  void clearStatusMessage() {
    _statusMessage = null;
    notifyListeners();
  }

  void clearErrorBanner() {
    _errorBanner = null;
    notifyListeners();
  }

  void _toast(String msg) {
    _statusMessage = msg;
    notifyListeners();
  }

  Future<Directory> _cleanbookDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/cleanbook_workspace');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> _persistPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyOptions, jsonEncode(_options.toJson()));
    await prefs.setBool(_keyAutoSave, _autoSaveDraft);
    await prefs.setBool(_keyErrorMemoryAuto, _errorMemoryAutoApply);
    await prefs.setBool(_keySkipUndoConfirm, _skipUndoConfirm);
    await prefs.setString(
      _keyCustomRules,
      jsonEncode(_customRules.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      _keyErrorRules,
      jsonEncode(_errorMemoryRules.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      _keyHistory,
      jsonEncode(_recentFiles.map((e) => e.toJson()).toList()),
    );
  }

  // ---------------------------------------------------------------------------
  // SETTINGS, CUSTOM REPLACE & ERROR MEMORY
  // ---------------------------------------------------------------------------

  Future<void> updateOptions(CleaningOptions updated) async {
    _options = updated;
    notifyListeners();
    await _persistPrefs();
  }

  Future<void> setAutoSaveDraft(bool enabled) async {
    _autoSaveDraft = enabled;
    notifyListeners();
    await _persistPrefs();
  }

  Future<void> setErrorMemoryAutoApply(bool enabled) async {
    _errorMemoryAutoApply = enabled;
    notifyListeners();
    await _persistPrefs();
  }

  Future<void> setSkipUndoConfirm(bool skip) async {
    _skipUndoConfirm = skip;
    notifyListeners();
    await _persistPrefs();
  }

  Future<void> addCustomReplaceRule(String findText, String replaceText) async {
    if (findText.isEmpty) return;
    _customRules = [
      CustomReplaceRule(
        id: _uuid.v4(),
        findText: findText,
        replaceText: replaceText,
      ),
      ..._customRules.where((r) => r.findText != findText),
    ];
    await _persistPrefs();
    _toast('Đã thêm quy tắc thay thế "$findText"');
  }

  Future<void> deleteCustomReplaceRule(String id) async {
    _customRules = _customRules.where((r) => r.id != id).toList();
    notifyListeners();
    await _persistPrefs();
  }

  Future<int> memorizeErrorPairs(List<(String wrong, String correct)> pairs) async {
    int added = 0;
    final existingMap = {
      for (final r in _errorMemoryRules) r.wrongText.toLowerCase(): r,
    };
    for (final (wrong, correct) in pairs) {
      final w = wrong.trim();
      final c = correct.trim();
      if (w.isEmpty || w == c) continue;
      final key = w.toLowerCase();
      if (!existingMap.containsKey(key)) {
        existingMap[key] = ErrorMemoryRule(
          id: _uuid.v4(),
          wrongText: w,
          correctText: c,
        );
        added++;
      }
    }
    _errorMemoryRules = existingMap.values.toList();
    await _persistPrefs();
    notifyListeners();
    return added;
  }

  Future<void> deleteErrorMemoryRule(String id) async {
    _errorMemoryRules =
        _errorMemoryRules.where((r) => r.id != id).toList();
    notifyListeners();
    await _persistPrefs();
  }

  Future<void> exportErrorMemoryJson() async {
    try {
      final dir = await _cleanbookDir();
      final file = File('${dir.path}/booknew_error_memory.json');
      await file.writeAsString(
        encodeJsonPretty(_errorMemoryRules.map((e) => e.toJson()).toList()),
      );
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'Thư viện ghi nhớ lỗi Booknew (${_errorMemoryRules.length} mục)',
      );
    } catch (e) {
      _toast('Không thể xuất thư viện lỗi: $e');
    }
  }

  Future<void> importErrorMemoryJson() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (res == null || res.files.single.path == null) return;
      final raw = await File(res.files.single.path!).readAsString();
      final decoded = jsonDecode(raw) as List<dynamic>;
      final pairs = <(String, String)>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final w = (item['wrongText'] as String?) ?? '';
          final c = (item['correctText'] as String?) ?? '';
          if (w.isNotEmpty) pairs.add((w, c));
        }
      }
      final added = await memorizeErrorPairs(pairs);
      _toast('Đã nhập thêm $added lỗi mới (Tổng: ${_errorMemoryRules.length})');
    } catch (_) {
      _toast('Tệp JSON không hợp lệ hoặc không thể đọc');
    }
  }

  // ---------------------------------------------------------------------------
  // SINGLE FILE PICK -> METADATA -> 5-STEP PROCESSING -> REVIEW
  // ---------------------------------------------------------------------------

  /// Đang chuyển đổi / nhập: câu trạng thái, null là rảnh.
  String? _convertStatus;
  String? get convertStatus => _convertStatus;
  double _convertProgress = 0;
  double get convertProgress => _convertProgress;
  bool _cancelConvert = false;

  void cancelConvert() => _cancelConvert = true;

  void _showConvert(String status, double fraction) {
    _convertStatus = status;
    _convertProgress = fraction;
    notifyListeners();
  }

  void _endConvert() {
    _convertStatus = null;
    BackgroundKeeper.set('convert', false);
    notifyListeners();
  }

  /// [ask] hỏi cách nhập khi tệp không phải EPUB (null = hủy).
  /// Một nút chọn file: chọn 1 sách thì làm sạch như thường, chọn nhiều sách
  /// thì báo và chạy quét nhanh tự động.
  Future<void> pickSingleFileForClean(
      Future<ImportChoice?> Function(String what, bool scanned) ask) async {
    _errorBanner = null;
    final res = await FilePicker.platform
        .pickFiles(type: FileType.any, allowMultiple: true);
    if (res == null || res.files.isEmpty) return;
    if (res.files.length > 1) {
      _toast('Chọn nhiều sách: chỉ quét nhanh tự động.');
      await startBatchAutoClean(ask, preset: res);
      return;
    }
    if (res.files.single.path == null) return;
    final path = res.files.single.path!;
    final name = res.files.single.name;
    await SourceNames.remember(path, name);
    final PendingImportItem item;
    try {
      item = await libraryController.inspectImport(path, name);
    } catch (e) {
      _errorBanner =
          e is FormatException ? e.message : 'Không đọc được tệp: $e';
      notifyListeners();
      return;
    }
    // Truyện tranh không có chữ để làm sạch: đưa thẳng vào Thư viện.
    if (item.isComic) {
      await _importToLibrary([item], convertToEpub: false);
      return;
    }
    if (item.isEpub) {
      await inspectFileForClean(path, name);
      return;
    }
    final choice = await ask('Tệp "$name"', item.scanned);
    if (choice == null) return;
    if (choice != ImportChoice.epubClean) {
      await _importToLibrary([item],
          convertToEpub: choice == ImportChoice.epub);
      return;
    }
    _cancelConvert = false;
    final epub = await _convertForClean(item);
    if (epub != null) {
      await inspectFileForClean(epub.path, epub.uri.pathSegments.last);
    }
  }

  /// Cùng bộ chuyển với Thư viện; null nếu lỗi hoặc bị hủy.
  Future<File?> _convertForClean(PendingImportItem item) async {
    _showConvert('Đang chuyển ${item.fileName}', 0);
    BackgroundKeeper.set('convert', true);
    try {
      return await libraryController.convertToEpubFile(
        item,
        onProgress: (status, fraction) =>
            _showConvert('${item.fileName}\n$status', fraction),
        cancelled: () => _cancelConvert,
      );
    } on ConvertCancelled {
      return null;
    } catch (e) {
      _errorBanner =
          'Không chuyển được "${item.fileName}": ${e is FormatException ? e.message : e}';
      return null;
    } finally {
      _endConvert();
    }
  }

  Future<void> _importToLibrary(List<PendingImportItem> items,
      {required bool convertToEpub}) async {
    _cancelConvert = false;
    final notes = <String>[];
    _showConvert('Đang nhập…', 0);
    BackgroundKeeper.set('convert', true);
    var count = 0;
    try {
      count = await libraryController.importDirect(
        items,
        convertToEpub: convertToEpub,
        onProgress: _showConvert,
        cancelled: () => _cancelConvert,
        notes: notes,
      );
    } finally {
      _endConvert();
    }
    if (notes.isNotEmpty) _errorBanner = notes.join('\n');
    _toast(count == items.length
        ? 'Đã đưa $count tệp vào Thư viện.'
        : 'Đã đưa $count/${items.length} tệp vào Thư viện.');
  }

  Future<void> inspectFileForClean(String filePath, String fileName) async {
    _isLoadingMetadata = true;
    _errorBanner = null;
    notifyListeners();
    try {
      final meta = await _pipeline.readMetadataFromFile(filePath, fileName);
      _pendingImport = PendingCleanImport(
        filePath: filePath,
        fileName: fileName,
        metadata: meta,
      );
    } catch (e) {
      _errorBanner = 'Không thể đọc thông tin tệp đã chọn: $e';
    } finally {
      _isLoadingMetadata = false;
      notifyListeners();
    }
  }

  void dismissPendingImport() {
    _pendingImport = null;
    notifyListeners();
  }

  void updatePendingMetadata(CleanbookMetadata meta) {
    final cur = _pendingImport;
    if (cur == null) return;
    _pendingImport = cur.copyWith(metadata: meta);
    notifyListeners();
  }

  Future<void> confirmAndStartSingleClean(CleanbookMetadata editedMeta) async {
    final pending = _pendingImport;
    if (pending == null) return;
    _pendingImport = null;
    await _runSingleClean(
      filePath: pending.filePath,
      fileName: pending.fileName,
      metadata: editedMeta,
    );
  }

  Future<void> retrySingleClean() async {
    if (_snapshot.sourceFilePath.isEmpty) return;
    await _runSingleClean(
      filePath: _snapshot.sourceFilePath,
      fileName: _snapshot.sourceFileName,
      metadata: _snapshot.metadata ??
          CleanbookMetadata(
            title: _snapshot.sourceFileName,
            author: 'Chưa rõ tác giả',
          ),
    );
  }

  void cancelSingleClean() {
    _cancelSingleRequested = true;
    notifyListeners();
  }

  void resetSnapshotToIdle() {
    _snapshot = const ProcessingSnapshot();
    notifyListeners();
  }

  Future<void> _runSingleClean({
    required String filePath,
    required String fileName,
    required CleanbookMetadata metadata,
  }) async {
    _cancelSingleRequested = false;
    final sessionId = _uuid.v4();
    final finalSnap = await _pipeline.run(
      sessionId: sessionId,
      filePath: filePath,
      fileName: fileName,
      metadata: metadata,
      options: _options,
      customRules: _customRules,
      errorMemoryRules: _errorMemoryRules,
      applyErrorMemory: _errorMemoryAutoApply,
      onUpdate: (s) {
        _snapshot = s;
        notifyListeners();
      },
      isCancelled: () => _cancelSingleRequested,
    );
    _snapshot = finalSnap;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // REVIEW SCREEN INTERACTIONS
  // ---------------------------------------------------------------------------

  void toggleRegenerateToc(bool value) {
    _snapshot = _snapshot.copyWith(regenerateToc: value);
    notifyListeners();
  }

  void updateReviewMetadata(CleanbookMetadata meta) {
    _snapshot = _snapshot.copyWith(metadata: meta);
    notifyListeners();
  }

  void toggleDiff(String diffId) {
    _snapshot = _snapshot.copyWith(
      diffs: _snapshot.diffs
          .map((d) => d.id == diffId ? d.copyWith(accepted: !d.accepted) : d)
          .toList(),
    );
    notifyListeners();
  }

  void setAllDiffs(bool accepted) {
    _snapshot = _snapshot.copyWith(
      diffs: _snapshot.diffs.map((d) => d.copyWith(accepted: accepted)).toList(),
    );
    notifyListeners();
  }

  void toggleGroupedSpelling(String fixId) {
    _snapshot = _snapshot.copyWith(
      groupedSpellingFixes: _snapshot.groupedSpellingFixes
          .map((f) => f.id == fixId ? f.copyWith(selected: !f.selected) : f)
          .toList(),
    );
    notifyListeners();
  }

  void setAllGroupedSpelling(bool selected) {
    _snapshot = _snapshot.copyWith(
      groupedSpellingFixes: _snapshot.groupedSpellingFixes
          .map((f) => f.copyWith(selected: selected))
          .toList(),
    );
    notifyListeners();
  }

  Future<void> memorizeSelectedSpellingFixes() async {
    final selected =
        _snapshot.groupedSpellingFixes.where((f) => f.selected).toList();
    if (selected.isEmpty) {
      _toast('Chưa chọn từ lỗi nào để ghi nhớ');
      return;
    }
    final added = await memorizeErrorPairs(
      selected.map((f) => (f.wrongWord, f.correctWord)).toList(),
    );
    _toast(
      added > 0
          ? 'Đã ghi nhớ thêm $added lỗi vào Thư viện lỗi'
          : 'Các lỗi đã chọn đều có sẵn trong Thư viện lỗi',
    );
  }

  void toggleSuspiciousSuggestion(String id) {
    _snapshot = _snapshot.copyWith(
      suspiciousSentences: _snapshot.suspiciousSentences
          .map((s) => s.id == id
              ? s.copyWith(suggestionAccepted: !s.suggestionAccepted)
              : s)
          .toList(),
    );
    notifyListeners();
  }

  void setAllSuspiciousSuggestions(bool accepted) {
    _snapshot = _snapshot.copyWith(
      suspiciousSentences: _snapshot.suspiciousSentences
          .map((s) => s.resolved || s.suggestedSentence == null
              ? s
              : s.copyWith(suggestionAccepted: accepted))
          .toList(),
    );
    notifyListeners();
  }

  void applyCheckedSuspiciousSuggestions() {
    final chapters = _snapshot.chapters
        .map((c) => c.copyWith(currentParagraphs: List<String>.from(c.currentParagraphs)))
        .toList();
    int applied = 0;
    final updatedSus = _snapshot.suspiciousSentences.map((s) {
      if (!s.resolved && s.suggestionAccepted && s.suggestedSentence != null) {
        if (s.chapterIndex < chapters.length &&
            s.paragraphIndex < chapters[s.chapterIndex].currentParagraphs.length) {
          chapters[s.chapterIndex].currentParagraphs[s.paragraphIndex] =
              s.suggestedSentence!;
          applied++;
          return s.copyWith(
            originalSentence: s.suggestedSentence,
            resolved: true,
          );
        }
      }
      return s;
    }).toList();

    _snapshot = _snapshot.copyWith(
      chapters: chapters,
      suspiciousSentences: updatedSus,
    );
    _toast('Đã áp dụng $applied đề xuất sửa câu nghi ngờ');
  }

  void editSuspiciousSentence(SuspiciousSentenceEntry entry, String newText) {
    final chapters = _snapshot.chapters
        .map((c) => c.copyWith(currentParagraphs: List<String>.from(c.currentParagraphs)))
        .toList();
    if (entry.chapterIndex < chapters.length &&
        entry.paragraphIndex <
            chapters[entry.chapterIndex].currentParagraphs.length) {
      chapters[entry.chapterIndex].currentParagraphs[entry.paragraphIndex] =
          newText;
    }
    final updatedSus = _snapshot.suspiciousSentences
        .map((s) => s.id == entry.id
            ? s.copyWith(originalSentence: newText, resolved: true)
            : s)
        .toList();
    _snapshot = _snapshot.copyWith(
      chapters: chapters,
      suspiciousSentences: updatedSus,
    );
    _toast('Đã cập nhật câu văn');
  }

  /// Resolves final chapter text applying only accepted diffs.
  List<ManualChapterContent> buildEffectiveChapters({
    ManualEditorMode mode = ManualEditorMode.keepCleaned,
  }) {
    if (mode == ManualEditorMode.startFromOriginal) {
      return _snapshot.chapters
          .map((c) => c.copyWith(
                currentParagraphs: List<String>.from(c.originalParagraphs),
              ))
          .toList();
    }
    final rejectedMap = {
      for (final d in _snapshot.diffs)
        if (!d.accepted) '${d.chapterIndex}_${d.paragraphIndex}': d.originalText,
    };
    return _snapshot.chapters.map((c) {
      final paras = List<String>.from(c.currentParagraphs);
      for (var pi = 0; pi < paras.length; pi++) {
        final orig = rejectedMap['${c.index}_$pi'];
        if (orig != null) paras[pi] = orig;
      }
      return c.copyWith(currentParagraphs: paras);
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // SAVE EPUB / DRAFT / IMPORT TO LIBRARY
  // ---------------------------------------------------------------------------

  /// Nội dung tệp EPUB để đưa cho hộp chọn nơi lưu.
  Future<Uint8List> buildEpubBytes(
      List<ManualChapterContent> chapters, CleanbookMetadata metadata) async {
    final dir = await _cleanbookDir();
    final file = File('${dir.path}/output/export.epub');
    await _pipeline.buildCleanEpubFile(
      targetFile: file,
      metadata: metadata,
      chapters: chapters,
    );
    return file.readAsBytes();
  }

  Future<CleanedFileHistory?> saveChaptersOutput({
    required List<ManualChapterContent> chapters,
    required CleanbookMetadata metadata,
    required CleanbookSaveMode mode,
    String? sourceFilePath,
    String sourceType = 'EPUB',
    CleaningStats? stats,
    bool isDraft = false,
    String? historyId,
  }) async {
    _isSaving = true;
    notifyListeners();
    try {
      final dir = await _cleanbookDir();
      final entryId = historyId ?? _uuid.v4();
      final safeBase = metadata.title
          .replaceAll(RegExp(r'[^\w\sÀ-ỹĐđ-]'), '')
          .trim()
          .replaceAll(RegExp(r'\s+'), '_');
      final outName =
          '${safeBase.isEmpty ? "CleanBook" : safeBase}_clean_${DateTime.now().millisecondsSinceEpoch % 10000}.epub';
      final epubFile = File('${dir.path}/output/$outName');

      await _pipeline.buildCleanEpubFile(
        targetFile: epubFile,
        metadata: metadata,
        chapters: chapters,
      );

      // Save editable draft JSON alongside for "Sửa tiếp" & "Ghi nhớ lỗi"
      await _writeDraftJson(entryId, metadata, chapters);

      String? libraryBookId;
      if (mode == CleanbookSaveMode.importToLibrary || !isDraft) {
        final libChapters = chapters
            .map((c) => LibraryChapterContent(
                  index: c.index,
                  title: c.title,
                  paragraphs: c.currentParagraphs
                      .where((p) => p.trim().isNotEmpty)
                      .toList(),
                ))
            .toList();
        if (mode == CleanbookSaveMode.importToLibrary) {
          final imported = await libraryController.importCleanedBookFromCleanbook(
            title: metadata.title,
            author: metadata.author,
            genre: metadata.genre,
            chapters: libChapters,
            sourceFilePath: epubFile.path,
            coverPath: metadata.coverPath,
            coverTemplateKey: metadata.coverTemplateKey,
            coverAccentArgb: metadata.coverAccentArgb,
            fileSizeBytes: await epubFile.length(),
          );
          libraryBookId = imported.id;
          await SourceNames.alias(
              sourceFilePath ?? _snapshot.sourceFilePath, epubFile.path);
        }
      }

      final st = stats ?? _snapshot.stats;
      final entry = CleanedFileHistory(
        id: entryId,
        fileName: '${metadata.title}.epub',
        sourceType: sourceType,
        status: isDraft ? FileRecordStatus.draft : FileRecordStatus.cleaned,
        totalFixes: st.totalFixes,
        junkLinksFixed: st.junkLinksRemoved,
        whitespaceFixed: st.whitespaceFixes,
        spellingFixed: st.spellingFixes,
        chapterCount: chapters.length,
        processedAtMillis: DateTime.now().millisecondsSinceEpoch,
        savedFilePath: epubFile.path,
        sourceFilePath: sourceFilePath ?? _snapshot.sourceFilePath,
        libraryBookId: libraryBookId,
      );

      _recentFiles = [entry, ..._recentFiles.where((e) => e.id != entryId)];
      await _persistPrefs();

      // Ghi ra tệp trên máy (và thông báo) do màn hình lưu đảm nhận.
      if (isDraft) {
        _toast('Đã lưu bản nháp "${metadata.title}"');
      } else if (mode == CleanbookSaveMode.importToLibrary) {
        _toast('Đã lưu & thêm "${metadata.title}" vào Thư viện sách');
      }
      return entry;
    } catch (e) {
      _toast('Không thể lưu tệp: $e');
      return null;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Đổi bìa / tên của sách đang nằm trong Thư viện theo thông tin vừa sửa.
  Future<void> applyCoverToLibraryBook(
      String bookId, CleanbookMetadata metadata) async {
    for (final book in libraryController.books) {
      if (book.id != bookId) continue;
      await libraryController.updateBookMetadataAndCover(
        bookId: bookId,
        title: metadata.title,
        author: metadata.author,
        genre: metadata.genre.isEmpty ? book.genre : metadata.genre,
        readingStatus: book.readingStatus,
        template: BookCoverTemplate.fromKey(metadata.coverTemplateKey),
        customCoverPath:
            metadata.coverPath == book.coverPath ? null : metadata.coverPath,
        coverAccentArgb: metadata.coverAccentArgb,
      );
      return;
    }
  }

  Future<void> _writeDraftJson(
    String id,
    CleanbookMetadata metadata,
    List<ManualChapterContent> chapters, {
    int chapterIndex = 0,
  }) async {
    final dir = await _cleanbookDir();
    final draftFile = File('${dir.path}/drafts/$id.json');
    await draftFile.parent.create(recursive: true);
    // Ảnh bìa chọn từ máy nằm ở thư mục tạm nên phải chép vào cạnh bản nháp.
    var cover = metadata.coverPath;
    final kept = '${dir.path}/drafts/$id.cover';
    if (cover != null && cover != kept && await File(cover).exists()) {
      await File(cover).copy(kept);
      cover = kept;
    }
    await draftFile.writeAsString(
      jsonEncode({
        'metadata': {
          'title': metadata.title,
          'author': metadata.author,
          'genre': metadata.genre,
          'language': metadata.language,
          'coverPath': cover,
          'coverTemplateKey': metadata.coverTemplateKey,
          'coverAccentArgb': metadata.coverAccentArgb,
        },
        'lastChapterIndex': chapterIndex,
        'chapters': chapters.map((c) => c.toJson()).toList(),
      }),
    );
  }

  /// Một bản nháp duy nhất cho mỗi phiên sửa, nằm đầu "Tất cả các file".
  Future<void> saveManualDraft({
    required String draftId,
    required CleanbookMetadata metadata,
    required List<ManualChapterContent> chapters,
    required String sourceType,
    String? sourceFilePath,
    String? libraryBookId,
    int chapterIndex = 0,
  }) async {
    try {
      await _writeDraftJson(draftId, metadata, chapters,
          chapterIndex: chapterIndex);
      CleanedFileHistory? old;
      for (final e in _recentFiles) {
        if (e.id == draftId) old = e;
      }
      final entry = CleanedFileHistory(
        id: draftId,
        fileName: '${metadata.title}.epub',
        sourceType: sourceType,
        status: FileRecordStatus.draft,
        totalFixes: old?.totalFixes ?? _snapshot.stats.totalFixes,
        junkLinksFixed: old?.junkLinksFixed ?? _snapshot.stats.junkLinksRemoved,
        whitespaceFixed: old?.whitespaceFixed ?? _snapshot.stats.whitespaceFixes,
        spellingFixed: old?.spellingFixed ?? _snapshot.stats.spellingFixes,
        chapterCount: chapters.length,
        processedAtMillis: DateTime.now().millisecondsSinceEpoch,
        savedFilePath: old?.savedFilePath,
        sourceFilePath: sourceFilePath,
        libraryBookId: libraryBookId,
      );
      // Cùng một sách chỉ giữ một bản nháp.
      bool sameBook(CleanedFileHistory e) =>
          e.status == FileRecordStatus.draft &&
          ((libraryBookId != null && e.libraryBookId == libraryBookId) ||
              ((sourceFilePath ?? '').isNotEmpty &&
                  e.sourceFilePath == sourceFilePath));
      _recentFiles = [
        entry,
        ..._recentFiles.where((e) => e.id != draftId && !sameBook(e)),
      ];
      await _persistPrefs();
      notifyListeners();
    } catch (e) {
      _toast('Không thể lưu nháp: $e');
    }
  }

  Future<({CleanbookMetadata metadata, List<ManualChapterContent> chapters, int chapterIndex})?>
      loadHistoryDraft(CleanedFileHistory item) async {
    try {
      final dir = await _cleanbookDir();
      final draftFile = File('${dir.path}/drafts/${item.id}.json');
      if (await draftFile.exists()) {
        final raw = jsonDecode(await draftFile.readAsString())
            as Map<String, dynamic>;
        final m = raw['metadata'] as Map<String, dynamic>? ?? const {};
        final meta = CleanbookMetadata(
          title: (m['title'] as String?) ?? item.fileName,
          author: (m['author'] as String?) ?? 'Chưa rõ tác giả',
          genre: (m['genre'] as String?) ?? '',
          language: (m['language'] as String?) ?? 'vi',
          coverPath: m['coverPath'] as String?,
          coverTemplateKey: m['coverTemplateKey'] as String?,
          coverAccentArgb: (m['coverAccentArgb'] as num?)?.toInt(),
        );
        final chaps = (raw['chapters'] as List<dynamic>? ?? const [])
            .map((e) =>
                ManualChapterContent.fromJson(e as Map<String, dynamic>))
            .toList();
        return (
          metadata: meta,
          chapters: chaps,
          chapterIndex: (raw['lastChapterIndex'] as num?)?.toInt() ?? 0,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<void> learnErrorsFromHistory(CleanedFileHistory item) async {
    final draft = await loadHistoryDraft(item);
    if (draft == null) {
      _toast('File này chưa có bản đối chiếu lỗi để ghi nhớ');
      return;
    }
    final pairs = <(String, String)>[];
    for (final c in draft.chapters) {
      final len = c.originalParagraphs.length < c.currentParagraphs.length
          ? c.originalParagraphs.length
          : c.currentParagraphs.length;
      for (var i = 0; i < len; i++) {
        final a = c.originalParagraphs[i].trim();
        final b = c.currentParagraphs[i].trim();
        if (a != b && a.isNotEmpty && b.isNotEmpty) {
          final wa = a.split(RegExp(r'\s+'));
          final wb = b.split(RegExp(r'\s+'));
          if (wa.length == wb.length) {
            for (var k = 0; k < wa.length; k++) {
              if (wa[k] != wb[k] && wa[k].length >= 2) {
                pairs.add((wa[k], wb[k]));
              }
            }
          }
        }
      }
    }
    final added = await memorizeErrorPairs(pairs);
    _toast(
      added > 0
          ? 'Đã ghi nhớ thêm $added lỗi mới (Tổng: ${_errorMemoryRules.length} lỗi)'
          : 'Không có lỗi mới cần ghi nhớ (Đang lưu: ${_errorMemoryRules.length} lỗi)',
    );
  }

  Future<void> deleteHistoryItem(String id) async {
    _recentFiles = _recentFiles.where((e) => e.id != id).toList();
    try {
      final dir = await _cleanbookDir();
      final draftFile = File('${dir.path}/drafts/$id.json');
      if (await draftFile.exists()) await draftFile.delete();
      final cover = File('${dir.path}/drafts/$id.cover');
      if (await cover.exists()) await cover.delete();
    } catch (_) {}
    await _persistPrefs();
    _toast('Đã xóa khỏi danh sách xử lý');
  }

  /// Bỏ bản nháp khi thay đổi đã được lưu thẳng vào sách.
  Future<void> discardDrafts(String libraryBookId) async {
    _recentFiles = _recentFiles
        .where((e) =>
            e.status != FileRecordStatus.draft ||
            e.libraryBookId != libraryBookId)
        .toList();
    await _persistPrefs();
    notifyListeners();
  }

  Future<void> clearAllHistory() async {
    _recentFiles = [];
    await _persistPrefs();
    _toast('Đã xóa toàn bộ lịch sử file');
  }

  // ---------------------------------------------------------------------------
  // BATCH AUTO-CLEAN ("Quét hàng loạt sách tự động")
  // ---------------------------------------------------------------------------

  Future<void> startBatchAutoClean(
      Future<ImportChoice?> Function(String what, bool scanned) ask,
      {FilePickerResult? preset}) async {
    if (_batchState.phase == BatchCleanPhase.running) return;
    final res = preset ??
        await FilePicker.platform.pickFiles(
          allowMultiple: true,
          type: FileType.any,
        );
    if (res == null || res.files.isEmpty) return;

    final files = <PlatformFile>[];
    final texts = <PlatformFile, PendingImportItem>{};
    final comics = <PendingImportItem>[];
    var unsupported = 0;
    for (final f in res.files) {
      if (f.path == null) continue;
      try {
        final item = await libraryController.inspectImport(f.path!, f.name);
        if (item.isComic) {
          comics.add(item);
        } else if (item.isEpub) {
          files.add(f);
        } else {
          texts[f] = item;
        }
      } catch (_) {
        unsupported++;
      }
    }
    if (unsupported > 0) _toast('Bỏ qua $unsupported tệp không hỗ trợ.');

    var choice = ImportChoice.epubClean;
    if (texts.isNotEmpty) {
      final answer = await ask(
          '${texts.length} tệp', texts.values.any((e) => e.scanned));
      if (answer == null) return;
      choice = answer;
    }
    if (comics.isNotEmpty) {
      await _importToLibrary(comics, convertToEpub: false);
      if (_cancelConvert) return;
    }
    if (choice == ImportChoice.epubClean) {
      // Chuyển EPUB trước rồi quét làm sạch như mọi EPUB khác.
      _cancelConvert = false;
      for (final item in texts.values) {
        final epub = await _convertForClean(item);
        if (_cancelConvert) return;
        if (epub != null) {
          files.add(PlatformFile(
            name: epub.uri.pathSegments.last,
            path: epub.path,
            size: await epub.length(),
          ));
        }
      }
    } else if (texts.isNotEmpty) {
      await _importToLibrary(texts.values.toList(),
          convertToEpub: choice == ImportChoice.epub);
      if (_cancelConvert) return;
    }
    if (files.isEmpty) return;

    _cancelBatchRequested = false;
    _stagedBatch.clear();
    final failed = <String>[];
    int totalFixes = 0;

    for (var i = 0; i < files.length; i++) {
      if (_cancelBatchRequested) break;
      final f = files[i];
      _batchState = BatchCleanUiState(
        phase: BatchCleanPhase.running,
        currentIndex: i,
        totalCount: files.length,
        currentBookName: f.name,
        currentBookProgress: 0.1,
        statusDetail: 'Đang làm sạch sách ${i + 1}/${files.length}…',
        completedCount: _stagedBatch.length,
        failedCount: failed.length,
        totalFixes: totalFixes,
      );
      notifyListeners();

      try {
        final meta = await _pipeline.readMetadataFromFile(f.path!, f.name);
        final snap = await _pipeline.run(
          sessionId: _uuid.v4(),
          filePath: f.path!,
          fileName: f.name,
          metadata: meta,
          options: _options,
          customRules: _customRules,
          errorMemoryRules: _errorMemoryRules,
          applyErrorMemory: _errorMemoryAutoApply,
          onUpdate: (u) {
            _batchState = BatchCleanUiState(
              phase: BatchCleanPhase.running,
              currentIndex: i,
              totalCount: files.length,
              currentBookName: f.name,
              currentBookProgress: u.progressFraction,
              statusDetail: u.statusDetail,
              completedCount: _stagedBatch.length,
              failedCount: failed.length,
              totalFixes: totalFixes,
            );
            notifyListeners();
          },
          isCancelled: () => _cancelBatchRequested,
        );
        if (snap.phase == ProcessingPhase.completed) {
          _stagedBatch.add(
            _StagedBatchResult(
              fileName: f.name,
              sourceType: snap.sourceType,
              metadata: meta,
              chapters: snap.chapters,
              stats: snap.stats,
            ),
          );
          totalFixes += snap.stats.totalFixes;
        } else if (!_cancelBatchRequested) {
          failed.add(f.name);
        }
      } catch (_) {
        failed.add(f.name);
      }
    }

    if (_stagedBatch.isNotEmpty) {
      _batchState = BatchCleanUiState(
        phase: BatchCleanPhase.readyToSave,
        totalCount: files.length,
        completedCount: _stagedBatch.length,
        failedCount: failed.length,
        totalFixes: totalFixes,
        failedFileNames: failed,
        wasCancelled: _cancelBatchRequested,
      );
    } else {
      _batchState = BatchCleanUiState(
        phase: BatchCleanPhase.completed,
        totalCount: files.length,
        completedCount: 0,
        failedCount: failed.length,
        totalFixes: totalFixes,
        failedFileNames: failed,
        wasCancelled: _cancelBatchRequested,
        summaryMessage: _cancelBatchRequested
            ? 'Đã hủy phiên quét hàng loạt.'
            : 'Không có tệp nào được làm sạch thành công.',
      );
    }
    notifyListeners();
  }

  void cancelBatchClean() {
    _cancelBatchRequested = true;
    notifyListeners();
  }

  Future<void> commitBatchSave({required bool importToLibrary}) async {
    int saved = 0;
    for (final item in _stagedBatch) {
      final entry = await saveChaptersOutput(
        chapters: item.chapters,
        metadata: item.metadata,
        mode: importToLibrary
            ? CleanbookSaveMode.importToLibrary
            : CleanbookSaveMode.historyOnly,
        sourceType: item.sourceType,
        stats: item.stats,
      );
      if (entry != null) saved++;
    }
    final total = _batchState.totalCount;
    final fixes = _batchState.totalFixes;
    final failed = _batchState.failedFileNames;
    _stagedBatch.clear();

    _batchState = BatchCleanUiState(
      phase: BatchCleanPhase.completed,
      totalCount: total,
      completedCount: saved,
      failedCount: failed.length,
      totalFixes: fixes,
      failedFileNames: failed,
      summaryMessage: importToLibrary
          ? 'Đã làm sạch & nhập $saved cuốn sách vào Thư viện ($fixes điểm xử lý).'
          : 'Đã đóng gói & lưu $saved tệp EPUB sạch vào danh sách xử lý ($fixes điểm xử lý).',
    );
    notifyListeners();
  }

  void dismissBatchState() {
    _stagedBatch.clear();
    _batchState = BatchCleanUiState.idle;
    notifyListeners();
  }
}
