import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:uuid/uuid.dart';
import '../../../ui/widgets/neo_controls.dart';
import '../../../theme/app_colors.dart';
import '../../../ui/widgets/neo_components.dart';
import '../../library/models/library_models.dart';
import '../data/cleanbook_pipeline.dart';
import '../models/cleanbook_models.dart';
import '../state/cleanbook_controller.dart';
import '../widgets/cleanbook_dialogs.dart';

/// Authentic Sepia Manual Editor Screen ported from `ManualEditorScreen.kt`:
/// - Warm Sepia paper palette (#F4ECD8 bg, #2B2118 ink, #EDE3C9 cards, #8B5A2B accent)
/// - Full chapter editing, inline paragraph editing, split/merge/rename/add/delete chapters
/// - Bulk Quick Replace bar + Find & Replace across chapter or whole book
/// - Split-screen Compare Mode (Current vs Original with word-level highlight)
/// - Vietnamese Spacing Repair Scanner (using `CleanbookPipeline.scanSpacingChanges`)
/// - Undo stack with optional confirmation dialog ("Không hỏi lại")
/// - Offline `flutter_tts` read-aloud of active paragraph
/// - Supports both Cleanbook sessions (Save EPUB / Draft / Library) and direct
///   in-place editing of any Library book (`libraryBookId != null`)
class ManualEditorScreen extends StatefulWidget {
  const ManualEditorScreen({
    super.key,
    required this.cleanbookController,
    required this.initialMetadata,
    required this.initialChapters,
    this.sourceType = 'EPUB',
    this.sourceFilePath = '',
    this.libraryBookId,
    this.draftId,
    this.initialChapterIndex = 0,
    this.onSavedToLibrary,
    this.onLibraryBookUpdated,
  });

  final CleanbookController cleanbookController;
  final CleanbookMetadata initialMetadata;
  final List<ManualChapterContent> initialChapters;
  final String sourceType;
  final String sourceFilePath;
  final String? libraryBookId;

  /// Id mục "Tất cả các file" khi mở lại một bản đã lưu.
  final String? draftId;
  final int initialChapterIndex;
  final void Function(String? libraryBookId)? onSavedToLibrary;
  final VoidCallback? onLibraryBookUpdated;

  @override
  State<ManualEditorScreen> createState() => _ManualEditorScreenState();
}

class _UndoSnapshot {
  const _UndoSnapshot({
    required this.chapters,
    required this.chapterIndex,
    required this.label,
  });

  final List<ManualChapterContent> chapters;
  final int chapterIndex;
  final String label;
}

class _ManualBookmark {
  const _ManualBookmark({
    required this.chapterIndex,
    required this.paragraphIndex,
    required this.preview,
  });

  final int chapterIndex;
  final int paragraphIndex;
  final String preview;
}

class _ManualEditorScreenState extends State<ManualEditorScreen>
    with WidgetsBindingObserver {
  // Sepia Palette matching ManualEditorScreen.kt
  static const _sepiaBg = Color(0xFFF4ECD8);
  static const _sepiaCard = Color(0xFFEDE3C9);
  static const _sepiaActivePara = Color(0xFFE8D8B5);
  static const _sepiaInk = Color(0xFF2B2118);
  static const _sepiaSubtle = Color(0xFF6B5842);
  static const _sepiaAccent = Color(0xFF8B5A2B);
  static const _sepiaDivider = Color(0xFFCBB994);

  late CleanbookMetadata _metadata;
  late List<ManualChapterContent> _chapters;
  late int _chapterIndex;
  int _activeParagraphIndex = 0;

  bool _isEditMode = false;
  bool _isCompareMode = false;
  bool _showSearchBar = false;
  ManualReadingMode _readingMode = ManualReadingMode.verticalScroll;
  double _fontSize = 17.0;

  final List<_UndoSnapshot> _undoStack = [];
  final List<_ManualBookmark> _bookmarks = [];

  // Inline paragraph edit controller
  int? _editingParagraphIndex;
  final TextEditingController _paraEditCtrl = TextEditingController();

  // Bulk Quick Replace bar
  final TextEditingController _bulkFindCtrl = TextEditingController();
  final TextEditingController _bulkReplaceCtrl = TextEditingController();
  bool _bulkWholeBook = true;
  bool _bulkOpen = true;

  // Find & Replace overlay
  final TextEditingController _searchFindCtrl = TextEditingController();
  final TextEditingController _searchReplaceCtrl = TextEditingController();
  bool _searchWholeBook = true;
  List<ManualSearchMatch> _searchMatches = const [];
  int _searchCursor = 0;

  // Scroll controllers for synced Compare Mode
  final ScrollController _mainScrollCtrl = ScrollController();
  final ScrollController _compareOrigScrollCtrl = ScrollController();
  final ScrollController _compareCurrScrollCtrl = ScrollController();
  bool _syncingScroll = false;

  // Horizontal PageController
  late PageController _pageCtrl;

  // Offline TTS
  final FlutterTts _tts = FlutterTts();
  bool _isSpeaking = false;

  // Bản nháp chỉ được ghi khi rời màn hình hoặc thoát app.
  late final String _draftId = widget.draftId ?? const Uuid().v4();
  bool _hasUnsavedChanges = false;
  String? _statusToast;

  @override
  void initState() {
    super.initState();
    _metadata = widget.initialMetadata;
    _chapters = widget.initialChapters
        .map((c) => c.copyWith(
              originalParagraphs: List<String>.from(c.originalParagraphs),
              currentParagraphs: List<String>.from(c.currentParagraphs),
            ))
        .toList();
    if (_chapters.isEmpty) {
      _chapters = [
        const ManualChapterContent(
          index: 0,
          title: 'Chương 1',
          originalParagraphs: [''],
          currentParagraphs: [''],
        ),
      ];
    }
    _chapterIndex = widget.initialChapterIndex.clamp(0, _chapters.length - 1);
    _pageCtrl = PageController(initialPage: _chapterIndex);

    _compareCurrScrollCtrl.addListener(() {
      if (_syncingScroll || !_compareOrigScrollCtrl.hasClients) return;
      _syncingScroll = true;
      final maxA = _compareCurrScrollCtrl.position.maxScrollExtent;
      final maxB = _compareOrigScrollCtrl.position.maxScrollExtent;
      if (maxA > 0 && maxB > 0) {
        final ratio = (_compareCurrScrollCtrl.offset / maxA).clamp(0.0, 1.0);
        _compareOrigScrollCtrl.jumpTo(ratio * maxB);
      }
      _syncingScroll = false;
    });

    _initTts();
    // Vừa quét xong mà chưa lưu ở đâu thì thoát ra cũng phải còn bản nháp.
    _hasUnsavedChanges = widget.draftId == null && widget.libraryBookId == null;
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> _initTts() async {
    try {
      await _tts.setLanguage('vi-VN');
      await _tts.setSpeechRate(0.5);
      _tts.setCompletionHandler(() {
        if (!mounted) return;
        setState(() => _isSpeaking = false);
      });
    } catch (_) {}
  }

  /// Nội dung hiện tại kể cả đoạn đang gõ dở.
  List<ManualChapterContent> _chaptersForDraft() {
    final out = List<ManualChapterContent>.from(_chapters);
    final idx = _editingParagraphIndex;
    if (idx != null && idx < _currentChapter.currentParagraphs.length) {
      final paras = List<String>.from(_currentChapter.currentParagraphs);
      paras[idx] = _paraEditCtrl.text;
      out[_chapterIndex] = _currentChapter.copyWith(currentParagraphs: paras);
    }
    return out;
  }

  Future<void> _saveDraft() {
    _hasUnsavedChanges = false;
    return widget.cleanbookController.saveManualDraft(
      draftId: _draftId,
      metadata: _metadata,
      chapters: _chaptersForDraft(),
      sourceType: widget.sourceType,
      sourceFilePath: widget.sourceFilePath,
      libraryBookId: widget.libraryBookId,
      chapterIndex: _chapterIndex,
    );
  }

  void _saveDraftIfLeaving() {
    final idx = _editingParagraphIndex;
    final typing = idx != null &&
        idx < _currentChapter.currentParagraphs.length &&
        _paraEditCtrl.text != _currentChapter.currentParagraphs[idx];
    if ((_hasUnsavedChanges || typing) &&
        widget.cleanbookController.autoSaveDraft) {
      _saveDraft();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _saveDraftIfLeaving();
  }

  @override
  void dispose() {
    _saveDraftIfLeaving();
    WidgetsBinding.instance.removeObserver(this);
    _tts.stop();
    _paraEditCtrl.dispose();
    _bulkFindCtrl.dispose();
    _bulkReplaceCtrl.dispose();
    _searchFindCtrl.dispose();
    _searchReplaceCtrl.dispose();
    _mainScrollCtrl.dispose();
    _compareOrigScrollCtrl.dispose();
    _compareCurrScrollCtrl.dispose();
    _pageCtrl.dispose();
    super.dispose();
  }

  ManualChapterContent get _currentChapter => _chapters[_chapterIndex];

  void _showToast(String msg) {
    setState(() => _statusToast = msg);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted && _statusToast == msg) {
        setState(() => _statusToast = null);
      }
    });
  }

  void _pushUndo(String label) {
    final snap = _chapters
        .map((c) => c.copyWith(
              originalParagraphs: List<String>.from(c.originalParagraphs),
              currentParagraphs: List<String>.from(c.currentParagraphs),
            ))
        .toList();
    _undoStack.add(_UndoSnapshot(
      chapters: snap,
      chapterIndex: _chapterIndex,
      label: label,
    ));
    if (_undoStack.length > 25) {
      _undoStack.removeAt(0);
    }
    _hasUnsavedChanges = true;
  }

  Future<void> _performUndo() async {
    if (_undoStack.isEmpty) {
      _showToast('Không có thao tác nào để hoàn tác');
      return;
    }
    final last = _undoStack.last;
    if (!widget.cleanbookController.skipUndoConfirm) {
      bool dontAskAgain = false;
      final confirmed = await showNeoFloatingDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setD) => Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Xác nhận hoàn tác (Undo)',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                Text('Khôi phục trạng thái trước thao tác: "${last.label}"?',
                    style: const TextStyle(fontSize: 12.5)),
                NeoTile(child: CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 12),
                  value: dontAskAgain,
                  onChanged: (v) => setD(() => dontAskAgain = v ?? false),
                  title: const Text('Không hỏi lại lần sau',
                      style: TextStyle(fontSize: 12)),
                )),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: NeoSurfacePillButton(
                        text: 'Hủy',
                        onTap: () => Navigator.of(ctx).pop(false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: NeoPrimaryButton(
                        text: 'Hoàn tác',
                        onTap: () => Navigator.of(ctx).pop(true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      if (confirmed != true) return;
      if (dontAskAgain) {
        await widget.cleanbookController.setSkipUndoConfirm(true);
      }
    }

    final popped = _undoStack.removeLast();
    setState(() {
      _chapters = popped.chapters;
      _chapterIndex = popped.chapterIndex.clamp(0, _chapters.length - 1);
      _editingParagraphIndex = null;
    });
    _showToast('Đã hoàn tác: ${popped.label}');
  }

  void _commitInlineParagraphEdit() {
    final idx = _editingParagraphIndex;
    if (idx == null) return;
    final newText = _paraEditCtrl.text;
    final paras = List<String>.from(_currentChapter.currentParagraphs);
    if (idx < paras.length && paras[idx] != newText) {
      _pushUndo('Sửa đoạn #${idx + 1}');
      paras[idx] = newText;
      _chapters[_chapterIndex] =
          _currentChapter.copyWith(currentParagraphs: paras);
    }
    setState(() => _editingParagraphIndex = null);
  }

  void _startInlineEdit(int pIdx) {
    if (_editingParagraphIndex != null && _editingParagraphIndex != pIdx) {
      _commitInlineParagraphEdit();
    }
    setState(() {
      _activeParagraphIndex = pIdx;
      _editingParagraphIndex = pIdx;
      _paraEditCtrl.text = _currentChapter.currentParagraphs[pIdx];
    });
  }

  void _deleteParagraph(int pIdx) {
    if (_currentChapter.currentParagraphs.length <= 1) return;
    _pushUndo('Xóa đoạn #${pIdx + 1}');
    final paras = List<String>.from(_currentChapter.currentParagraphs)
      ..removeAt(pIdx);
    setState(() {
      _chapters[_chapterIndex] =
          _currentChapter.copyWith(currentParagraphs: paras);
      _editingParagraphIndex = null;
    });
    _showToast('Đã xóa đoạn #${pIdx + 1}');
  }

  void _insertParagraphBelow(int pIdx) {
    _pushUndo('Thêm đoạn mới');
    final paras = List<String>.from(_currentChapter.currentParagraphs)
      ..insert(pIdx + 1, '');
    setState(() {
      _chapters[_chapterIndex] =
          _currentChapter.copyWith(currentParagraphs: paras);
      _editingParagraphIndex = pIdx + 1;
      _paraEditCtrl.text = '';
    });
  }

  void _mergeWithNextParagraph(int pIdx) {
    final paras = List<String>.from(_currentChapter.currentParagraphs);
    if (pIdx + 1 >= paras.length) return;
    _pushUndo('Gộp đoạn #${pIdx + 1} và #${pIdx + 2}');
    paras[pIdx] = '${paras[pIdx].trimRight()} ${paras[pIdx + 1].trimLeft()}';
    paras.removeAt(pIdx + 1);
    setState(() {
      _chapters[_chapterIndex] =
          _currentChapter.copyWith(currentParagraphs: paras);
      _editingParagraphIndex = null;
    });
    _showToast('Đã gộp 2 đoạn văn');
  }

  void _applyBulkReplace(String find, String replace, {required bool wholeBook}) {
    if (find.isEmpty) {
      _showToast('Nhập từ cần tìm trước khi thay thế');
      return;
    }
    _pushUndo('Thay thế "$find" → "$replace"');
    int count = 0;
    final start = wholeBook ? 0 : _chapterIndex;
    final end = wholeBook ? _chapters.length - 1 : _chapterIndex;
    for (var ci = start; ci <= end; ci++) {
      final paras = List<String>.from(_chapters[ci].currentParagraphs);
      for (var pi = 0; pi < paras.length; pi++) {
        if (paras[pi].contains(find)) {
          final occurrences = find.allMatches(paras[pi]).length;
          paras[pi] = paras[pi].replaceAll(find, replace);
          count += occurrences;
        }
      }
      _chapters[ci] = _chapters[ci].copyWith(currentParagraphs: paras);
    }
    setState(() {});
    _showToast(count > 0
        ? 'Đã thay thế $count vị trí "$find"'
        : 'Không tìm thấy "$find"');
  }

  void _runSearch() {
    final query = _searchFindCtrl.text.trim();
    if (query.isEmpty) {
      setState(() {
        _searchMatches = const [];
        _searchCursor = 0;
      });
      return;
    }
    final qLower = query.toLowerCase();
    final matches = <ManualSearchMatch>[];
    final start = _searchWholeBook ? 0 : _chapterIndex;
    final end = _searchWholeBook ? _chapters.length - 1 : _chapterIndex;
    for (var ci = start; ci <= end; ci++) {
      final ch = _chapters[ci];
      for (var pi = 0; pi < ch.currentParagraphs.length; pi++) {
        final text = ch.currentParagraphs[pi];
        final idx = text.toLowerCase().indexOf(qLower);
        if (idx >= 0) {
          matches.add(ManualSearchMatch(
            chapterIndex: ci,
            paragraphIndex: pi,
            startOffset: idx,
            endOffset: idx + query.length,
          ));
        }
      }
    }
    setState(() {
      _searchMatches = matches;
      _searchCursor = 0;
    });
    if (matches.isNotEmpty) {
      _jumpToChapter(matches.first.chapterIndex,
          paragraphIndex: matches.first.paragraphIndex);
    } else {
      _showToast('Không tìm thấy kết quả');
    }
  }

  void _stepSearchMatch(int delta) {
    if (_searchMatches.isEmpty) return;
    final next =
        (_searchCursor + delta + _searchMatches.length) % _searchMatches.length;
    setState(() => _searchCursor = next);
    final m = _searchMatches[next];
    _jumpToChapter(m.chapterIndex, paragraphIndex: m.paragraphIndex);
  }

  void _jumpToChapter(int idx, {int paragraphIndex = 0}) {
    _commitInlineParagraphEdit();
    final clamped = idx.clamp(0, _chapters.length - 1);
    setState(() {
      _chapterIndex = clamped;
      _activeParagraphIndex = paragraphIndex.clamp(
          0, (_chapters[clamped].currentParagraphs.length - 1).clamp(0, 99999));
    });
    if (_readingMode == ManualReadingMode.horizontalSwipe &&
        _pageCtrl.hasClients) {
      _pageCtrl.animateToPage(
        clamped,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } else if (_mainScrollCtrl.hasClients) {
      _mainScrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _toggleSpeakActiveParagraph() async {
    if (_isSpeaking) {
      await _tts.stop();
      setState(() => _isSpeaking = false);
      return;
    }
    final paras = _currentChapter.currentParagraphs;
    if (paras.isEmpty) return;
    final idx = _activeParagraphIndex.clamp(0, paras.length - 1);
    final text = paras[idx].trim();
    if (text.isEmpty) return;
    setState(() => _isSpeaking = true);
    try {
      await _tts.speak(text);
    } catch (_) {
      if (mounted) setState(() => _isSpeaking = false);
    }
  }

  Future<void> _openSpacingRepairScanner() async {
    SpacingRepairScope scope = SpacingRepairScope.currentChapter;
    List<SpacingChangeItem> items = CleanbookPipeline.scanSpacingChanges(
      chapters: _chapters,
      currentChapterIndex: _chapterIndex,
      scope: scope,
    );

    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final selectedCount = items.where((i) => i.accepted).length;
          return SizedBox(
            height: 490,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Quét & sửa lỗi khoảng trắng dính chữ',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('Chương này',
                              style: TextStyle(fontSize: 11.5)),
                          selected: scope == SpacingRepairScope.currentChapter,
                          onSelected: (_) => setD(() {
                            scope = SpacingRepairScope.currentChapter;
                            items = CleanbookPipeline.scanSpacingChanges(
                              chapters: _chapters,
                              currentChapterIndex: _chapterIndex,
                              scope: scope,
                            );
                          }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('Toàn bộ sách',
                              style: TextStyle(fontSize: 11.5)),
                          selected: scope == SpacingRepairScope.wholeBook,
                          onSelected: (_) => setD(() {
                            scope = SpacingRepairScope.wholeBook;
                            items = CleanbookPipeline.scanSpacingChanges(
                              chapters: _chapters,
                              currentChapterIndex: _chapterIndex,
                              scope: scope,
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: items.isEmpty
                        ? const Center(
                            child: Text(
                              'Không phát hiện lỗi khoảng trắng dính chữ nào.',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          )
                        : ListView.separated(
                            itemCount: items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final item = items[i];
                              return NeoCard(
                                padding: const EdgeInsets.all(8),
                                child: NeoTile(child: CheckboxListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.symmetric(horizontal: 12),
                                  value: item.accepted,
                                  onChanged: (v) => setD(() {
                                    items[i] = item.copyWith(accepted: v ?? true);
                                  }),
                                  title: Text(
                                    '${item.chapterTitle} · Đoạn #${item.paragraphIndex + 1}',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800),
                                  ),
                                  subtitle: Text(
                                    '${item.before}\n→ ${item.after}',
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                )),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: NeoSurfacePillButton(
                          text: 'Đóng',
                          onTap: () => Navigator.of(ctx).pop(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: NeoPrimaryButton(
                          text: 'Áp dụng ($selectedCount)',
                          enabled: selectedCount > 0,
                          onTap: () {
                            _pushUndo('Sửa khoảng trắng ($selectedCount đoạn)');
                            for (final it in items) {
                              if (!it.accepted) continue;
                              final paras = List<String>.from(
                                  _chapters[it.chapterIndex].currentParagraphs);
                              if (it.paragraphIndex < paras.length) {
                                paras[it.paragraphIndex] = it.after;
                                _chapters[it.chapterIndex] =
                                    _chapters[it.chapterIndex]
                                        .copyWith(currentParagraphs: paras);
                              }
                            }
                            setState(() {});
                            Navigator.of(ctx).pop();
                            _showToast(
                                'Đã sửa khoảng trắng cho $selectedCount đoạn');
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openTocSheet() async {
    int sheetTab = 0; // 0: Mục lục, 1: Dấu trang
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _sepiaBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          initialChildSize: 0.72,
          maxChildSize: 0.92,
          minChildSize: 0.45,
          expand: false,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _sepiaDivider,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    ChoiceChip(
                      label: Text('Mục lục (${_chapters.length})'),
                      selected: sheetTab == 0,
                      onSelected: (_) => setSheet(() => sheetTab = 0),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('Dấu trang (${_bookmarks.length})'),
                      selected: sheetTab == 1,
                      onSelected: (_) => setSheet(() => sheetTab = 1),
                    ),
                    const Spacer(),
                    if (sheetTab == 0)
                      IconButton(
                        tooltip: 'Thêm chương mới',
                        icon: const Icon(Icons.add_circle_outline_rounded,
                            color: _sepiaAccent),
                        onPressed: () {
                          _pushUndo('Thêm chương mới');
                          final nextIdx = _chapters.length;
                          setState(() {
                            _chapters.add(ManualChapterContent(
                              index: nextIdx,
                              title: 'Chương ${nextIdx + 1}',
                              originalParagraphs: const [''],
                              currentParagraphs: const [''],
                            ));
                          });
                          setSheet(() {});
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: sheetTab == 0
                      ? ListView.separated(
                          controller: scrollCtrl,
                          itemCount: _chapters.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 1, color: _sepiaDivider),
                          itemBuilder: (_, i) {
                            final ch = _chapters[i];
                            final active = i == _chapterIndex;
                            return NeoTile(child: ListTile(
                              dense: true,
                              selected: active,
                              selectedTileColor: _sepiaActivePara,
                              title: Text(
                                ch.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: active
                                      ? FontWeight.w900
                                      : FontWeight.w600,
                                  color: _sepiaInk,
                                ),
                              ),
                              subtitle: Text(
                                '${ch.currentParagraphs.length} đoạn',
                                style: const TextStyle(
                                    fontSize: 11, color: _sepiaSubtle),
                              ),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                _jumpToChapter(i);
                              },
                              trailing: PopupMenuButton<String>(
                                icon: const Icon(Icons.more_vert_rounded,
                                    size: 18, color: _sepiaSubtle),
                                onSelected: (action) async {
                                  if (action == 'rename') {
                                    final ctrl =
                                        TextEditingController(text: ch.title);
                                    final name = await showDialog<String>(
                                      context: ctx,
                                      builder: (dCtx) => AlertDialog(
                                        title: const Text('Đổi tên chương'),
                                        content: TextField(controller: ctrl),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(dCtx).pop(),
                                            child: const Text('Hủy'),
                                          ),
                                          TextButton(
                                            onPressed: () => Navigator.of(dCtx)
                                                .pop(ctrl.text.trim()),
                                            child: const Text('Lưu'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (name != null && name.isNotEmpty) {
                                      _pushUndo('Đổi tên chương');
                                      setState(() {
                                        _chapters[i] = ch.copyWith(title: name);
                                      });
                                      setSheet(() {});
                                    }
                                  } else if (action == 'merge_next' &&
                                      i + 1 < _chapters.length) {
                                    _pushUndo('Gộp chương ${i + 1} và ${i + 2}');
                                    final next = _chapters[i + 1];
                                    setState(() {
                                      _chapters[i] = ch.copyWith(
                                        originalParagraphs: [
                                          ...ch.originalParagraphs,
                                          ...next.originalParagraphs,
                                        ],
                                        currentParagraphs: [
                                          ...ch.currentParagraphs,
                                          ...next.currentParagraphs,
                                        ],
                                      );
                                      _chapters.removeAt(i + 1);
                                      _reindexChapters();
                                    });
                                    setSheet(() {});
                                  } else if (action == 'delete' &&
                                      _chapters.length > 1) {
                                    _pushUndo('Xóa chương ${ch.title}');
                                    setState(() {
                                      _chapters.removeAt(i);
                                      _reindexChapters();
                                    });
                                    setSheet(() {});
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'rename',
                                    child: Text('Đổi tên chương'),
                                  ),
                                  if (i + 1 < _chapters.length)
                                    const PopupMenuItem(
                                      value: 'merge_next',
                                      child: Text('Gộp với chương kế tiếp'),
                                    ),
                                  if (_chapters.length > 1)
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Xóa chương này'),
                                    ),
                                ],
                              ),
                            ));
                          },
                        )
                      : _bookmarks.isEmpty
                          ? const Center(
                              child: Text(
                                'Chưa có dấu trang. Nhấn giữ vào một đoạn văn để đánh dấu.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 12.5, color: _sepiaSubtle),
                              ),
                            )
                          : ListView.separated(
                              controller: scrollCtrl,
                              itemCount: _bookmarks.length,
                              separatorBuilder: (_, __) => const Divider(
                                  height: 1, color: _sepiaDivider),
                              itemBuilder: (_, i) {
                                final bm = _bookmarks[i];
                                return NeoTile(child: ListTile(
                                  dense: true,
                                  title: Text(
                                    '${_chapters[bm.chapterIndex.clamp(0, _chapters.length - 1)].title} · Đoạn #${bm.paragraphIndex + 1}',
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: _sepiaInk),
                                  ),
                                  subtitle: Text(
                                    bm.preview,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 11.5, color: _sepiaSubtle),
                                  ),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline,
                                        size: 18),
                                    onPressed: () {
                                      setState(() => _bookmarks.removeAt(i));
                                      setSheet(() {});
                                    },
                                  ),
                                  onTap: () {
                                    Navigator.of(ctx).pop();
                                    _jumpToChapter(bm.chapterIndex,
                                        paragraphIndex: bm.paragraphIndex);
                                  },
                                ));
                              },
                            ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _reindexChapters() {
    for (var i = 0; i < _chapters.length; i++) {
      _chapters[i] = _chapters[i].copyWith(index: i);
    }
    _chapterIndex = _chapterIndex.clamp(0, _chapters.length - 1);
  }

  Future<void> _handleSavePressed() async {
    _commitInlineParagraphEdit();

    // If opened directly from Book Library Reader -> save directly back to Library Book
    if (widget.libraryBookId != null) {
      final libChapters = _chapters
          .map((c) => LibraryChapterContent(
                index: c.index,
                title: c.title,
                paragraphs: c.currentParagraphs
                    .where((p) => p.trim().isNotEmpty)
                    .toList(),
              ))
          .toList();
      await widget.cleanbookController.libraryController
          .saveEditedChaptersForBook(
        bookId: widget.libraryBookId!,
        chapters: libChapters,
        title: _metadata.title,
        author: _metadata.author,
      );
      await widget.cleanbookController
          .applyCoverToLibraryBook(widget.libraryBookId!, _metadata);
      await widget.cleanbookController.discardDrafts(widget.libraryBookId!);
      _hasUnsavedChanges = false;
      widget.onLibraryBookUpdated?.call();
      _showToast('Đã lưu thay đổi trực tiếp vào sách trong Thư viện');
      return;
    }

    _openSaveModeDialog();
  }

  void _openSaveModeDialog() {
    showCleanbookSaveModeDialog(
      context: context,
      onSelectMode: (mode) async {
        final wasUnsaved = _hasUnsavedChanges;
        _hasUnsavedChanges = false;
        final entry = await widget.cleanbookController.saveChaptersOutput(
          chapters: _chapters,
          metadata: _metadata,
          mode: mode,
          sourceFilePath: widget.sourceFilePath,
          sourceType: widget.sourceType,
          historyId: _draftId,
        );
        if (entry == null) _hasUnsavedChanges = wasUnsaved;
        if (entry != null) {
          _showToast('Đã lưu thành công "${_metadata.title}"');
          if (mode == CleanbookSaveMode.importToLibrary && mounted) {
            widget.onSavedToLibrary?.call(entry.libraryBookId);
          }
        }
      },
    );
  }

  void _openMoreMenu() {
    showNeoMenu(context, [
      NeoMenuItem('So sánh bản gốc', Icons.compare_rounded, () {
        _commitInlineParagraphEdit();
        setState(() {
          _isCompareMode = !_isCompareMode;
          if (_isCompareMode) _isEditMode = false;
        });
      }),
      NeoMenuItem(
          'Tăng cỡ chữ',
          Icons.text_increase_rounded,
          () => setState(() => _fontSize = (_fontSize + 1.5).clamp(13, 48))),
      NeoMenuItem(
          'Giảm cỡ chữ',
          Icons.text_decrease_rounded,
          () => setState(() => _fontSize = (_fontSize - 1.5).clamp(13, 48))),
      NeoMenuItem(
          _readingMode == ManualReadingMode.verticalScroll
              ? 'Chuyển chế độ Lướt ngang'
              : 'Chuyển chế độ Cuộn dọc',
          Icons.swap_horiz_rounded,
          () => setState(() {
                _readingMode = _readingMode == ManualReadingMode.verticalScroll
                    ? ManualReadingMode.horizontalSwipe
                    : ManualReadingMode.verticalScroll;
              })),
      NeoMenuItem('Sửa Metadata sách', Icons.edit_rounded, () {
        showCleanbookMetadataDialog(
          context: context,
          initialMetadata: _metadata,
          confirmButtonLabel: 'Cập nhật',
          onConfirm: (m) => setState(() {
            _metadata = m;
            _hasUnsavedChanges = true;
          }),
        );
      }),
      NeoMenuItem('Lưu bản nháp', Icons.save_outlined, () async {
          _commitInlineParagraphEdit();
          await _saveDraft();
          if (mounted) _showToast('Đã lưu bản nháp');
        }),
    ]);
  }

  void _applyLibraryRules() {
    final rules = widget.cleanbookController.errorMemoryRules;
    if (rules.isEmpty) {
      _showToast('Thư viện thay thế đang trống');
      return;
    }
    _commitInlineParagraphEdit();
    _pushUndo('Thay bằng Thư viện thay thế');
    var count = 0;
    for (var ci = 0; ci < _chapters.length; ci++) {
      final paras = List<String>.from(_chapters[ci].currentParagraphs);
      for (var pi = 0; pi < paras.length; pi++) {
        for (final rule in rules) {
          final found = rule.wrongText.allMatches(paras[pi]).length;
          if (found == 0) continue;
          count += found;
          paras[pi] = paras[pi].replaceAll(rule.wrongText, rule.correctText);
        }
      }
      _chapters[ci] = _chapters[ci].copyWith(currentParagraphs: paras);
    }
    setState(() {});
    _showToast('Đã thay thế $count vị trí bằng Thư viện');
  }

  Future<void> _openRuleLibrary() async {
    final c = widget.cleanbookController;
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => AnimatedBuilder(
        animation: c,
        builder: (ctx, _) => ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              Text('Thư viện thay thế (${c.errorMemoryRules.length})',
                  style: const TextStyle(fontSize: 17)),
              const SizedBox(height: 8),
              for (final rule in c.errorMemoryRules)
                Row(
                  children: [
                    Expanded(
                        child:
                            Text('${rule.wrongText} → ${rule.correctText}')),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 19),
                      onPressed: () => c.deleteErrorMemoryRule(rule.id),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              NeoBlockButton(
                text: 'Nhập từ tệp JSON',
                icon: Icons.file_open_rounded,
                height: 34,
                onTap: c.importErrorMemoryJson,
              ),
              const SizedBox(height: 10),
              NeoBlockButton(
                text: 'Xuất ra tệp JSON',
                icon: Icons.ios_share_rounded,
                height: 34,
                onTap: c.exportErrorMemoryJson,
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Widget _bulkField(TextEditingController ctrl, String hint) => Container(
        decoration:
            neoRaised(context, color: _sepiaBg, radius: 12),
        child: TextField(
          controller: ctrl,
          style: const TextStyle(fontSize: 13, color: _sepiaInk),
          decoration: InputDecoration(
            isDense: true,
            filled: false,
            hintText: hint,
            hintStyle: const TextStyle(color: _sepiaSubtle),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
        ),
      );

  Widget _buildBulkCard() {
    final ruleCount = widget.cleanbookController.errorMemoryRules.length;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 8, 12, 4),
      padding: const EdgeInsets.all(10),
      decoration: neoRaised(context, color: _sepiaActivePara, radius: 18),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Thay thế hàng loạt',
                    style: TextStyle(fontSize: 14, color: _sepiaInk)),
              ),
              NeoBlockButton(
                text: 'Thư viện ($ruleCount)',
                height: 32,
                onTap: _openRuleLibrary,
              ),
              const SizedBox(width: 8),
              NeoBlockButton(
                icon: _bulkOpen
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                height: 32,
                onTap: () => setState(() => _bulkOpen = !_bulkOpen),
              ),
            ],
          ),
          if (_bulkOpen) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                    child: _bulkField(_bulkFindCtrl, 'Ô nhập từ lỗi...')),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.arrow_forward_rounded,
                      size: 16, color: _sepiaSubtle),
                ),
                Expanded(
                    child:
                        _bulkField(_bulkReplaceCtrl, 'Thay thế thành...')),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                NeoBlockButton(
                  text: _bulkWholeBook ? 'Cả sách' : 'Chương',
                  height: 38,
                  onTap: () =>
                      setState(() => _bulkWholeBook = !_bulkWholeBook),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NeoBlockButton(
                    text: 'Thay hàng loạt',
                    fill: BooknewColors.cobaltBlue,
                    height: 38,
                    onTap: () => _applyBulkReplace(
                      _bulkFindCtrl.text,
                      _bulkReplaceCtrl.text,
                      wholeBook: _bulkWholeBook,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NeoBlockButton(
                    text: 'Lưu thư viện',
                    height: 38,
                    onTap: () async {
                      final added = await widget.cleanbookController
                          .memorizeErrorPairs([
                        (_bulkFindCtrl.text, _bulkReplaceCtrl.text)
                      ]);
                      if (!mounted) return;
                      setState(() {});
                      _showToast(added > 0
                          ? 'Đã lưu vào Thư viện thay thế'
                          : 'Chưa lưu: từ trống hoặc đã có');
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: NeoBlockButton(
                text: 'Thay thế toàn bộ với Thư viện thay thế ($ruleCount)',
                height: 34,
                onTap: _applyLibraryRules,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chapter = _currentChapter;
    return Scaffold(
      backgroundColor: _sepiaBg,
      body: SafeArea(
        child: Column(
          children: [
            // Thanh công cụ khối nổi
            Container(
              width: double.infinity,
              color: _sepiaCard,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Row(
                  children: [
                    NeoBlockButton(
                      icon: Icons.menu_rounded,
                      height: 34,
                      radius: 10,
                      onTap: _openTocSheet,
                    ),
                    const SizedBox(width: 7),
                    NeoBlockButton(
                      text: 'Lưu',
                      fill: BooknewColors.cobaltBlue,
                      height: 34,
                      radius: 10,
                      onTap: _handleSavePressed,
                    ),
                    const SizedBox(width: 7),
                    NeoBlockButton(
                      icon: Icons.save_as_rounded,
                      height: 34,
                      radius: 10,
                      onTap: () {
                        _commitInlineParagraphEdit();
                        _openSaveModeDialog();
                      },
                    ),
                    const SizedBox(width: 7),
                    NeoBlockButton(
                      icon: Icons.home_rounded,
                      height: 34,
                      radius: 10,
                      onTap: () {
                        _commitInlineParagraphEdit();
                        Navigator.of(context)
                            .popUntil((route) => route.isFirst);
                      },
                    ),
                    const SizedBox(width: 7),
                    NeoBlockButton(
                      icon: Icons.undo_rounded,
                      height: 34,
                      radius: 10,
                      enabled: _undoStack.isNotEmpty,
                      onTap: _performUndo,
                    ),
                    const SizedBox(width: 7),
                    NeoBlockButton(
                      text: 'Sửa',
                      fill: _isEditMode ? BooknewColors.cobaltBlue : null,
                      height: 34,
                      radius: 10,
                      onTap: () {
                        _commitInlineParagraphEdit();
                        setState(() {
                          _isEditMode = !_isEditMode;
                          if (_isEditMode) _isCompareMode = false;
                        });
                      },
                    ),
                    const SizedBox(width: 7),
                    NeoBlockButton(
                      text: 'Khoảng trắng',
                      icon: Icons.auto_fix_high_rounded,
                      fill: BooknewColors.amberGold,
                      height: 34,
                      radius: 10,
                      onTap: _openSpacingRepairScanner,
                    ),
                  ],
                ),
              ),
            ),

            // Dòng vị trí chương và công cụ phụ
            Container(
              padding: const EdgeInsets.fromLTRB(12, 0, 4, 4),
              decoration: const BoxDecoration(
                color: _sepiaCard,
                border: Border(
                    bottom: BorderSide(color: _sepiaDivider, width: 1.2)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_chapterIndex + 1}/${_chapters.length} · ${chapter.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: _sepiaInk),
                    ),
                  ),
                  if (_isEditMode)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 3),
                      decoration: neoRaised(context,
                          color: BooknewColors.amberGold, radius: 99),
                      child: const Text('Đang sửa',
                          style:
                              TextStyle(fontSize: 11, color: Colors.black87)),
                    ),
                  NeoCircleIconButton(
                    size: 30,
                    onTap: () =>
                        setState(() => _showSearchBar = !_showSearchBar),
                    child: Icon(Icons.search_rounded, size: 15, color: _showSearchBar ? _sepiaAccent : null),
                  ),
                  const SizedBox(width: 7),
                  NeoCircleIconButton(
                    size: 30,
                    onTap: _toggleSpeakActiveParagraph,
                    child: Icon(_isSpeaking
                            ? Icons.stop_circle_rounded
                            : Icons.volume_up_rounded, size: 15, color: _isSpeaking ? BooknewColors.coralRed : null),
                  ),
                  const SizedBox(width: 7),
                  NeoCircleIconButton(
                    size: 30,
                    onTap: _openMoreMenu,
                    child: Icon(Icons.more_vert_rounded, size: 15),
                  ),
                ],
              ),
            ),

            // Status Toast Banner
            if (_statusToast != null)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                color: _sepiaAccent,
                child: Text(
                  _statusToast!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),

            // Find & Replace Bar
            if (_showSearchBar)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                decoration: const BoxDecoration(
                  color: _sepiaCard,
                  border: Border(
                      bottom: BorderSide(color: _sepiaDivider, width: 1)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchFindCtrl,
                            onSubmitted: (_) => _runSearch(),
                            style: const TextStyle(
                                fontSize: 12.5, color: _sepiaInk),
                            decoration: const InputDecoration(
                              isDense: true,
                              hintText: 'Tìm từ / cụm từ…',
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _searchReplaceCtrl,
                            style: const TextStyle(
                                fontSize: 12.5, color: _sepiaInk),
                            decoration: const InputDecoration(
                              isDense: true,
                              hintText: 'Thay thế bằng…',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        InkWell(
                          onTap: () => setState(
                              () => _searchWholeBook = !_searchWholeBook),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _searchWholeBook
                                    ? Icons.check_box_rounded
                                    : Icons.check_box_outline_blank_rounded,
                                size: 17,
                                color: _sepiaAccent,
                              ),
                              const SizedBox(width: 4),
                              const Text('Toàn sách',
                                  style: TextStyle(
                                      fontSize: 11.5, color: _sepiaInk)),
                            ],
                          ),
                        ),
                        const Spacer(),
                        if (_searchMatches.isNotEmpty) ...[
                          Text(
                            '${_searchCursor + 1}/${_searchMatches.length}',
                            style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: _sepiaAccent),
                          ),
                          NeoCircleIconButton(
                    size: 30,
                    onTap: () => _stepSearchMatch(-1),
                    child: Icon(Icons.keyboard_arrow_up_rounded, size: 15),
                  ),
                          NeoCircleIconButton(
                    size: 30,
                    onTap: () => _stepSearchMatch(1),
                    child: Icon(Icons.keyboard_arrow_down_rounded, size: 15),
                  ),
                        ],
                        TextButton(
                          onPressed: _runSearch,
                          child: const Text('Tìm',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: _sepiaAccent)),
                        ),
                        TextButton(
                          onPressed: () => _applyBulkReplace(
                            _searchFindCtrl.text,
                            _searchReplaceCtrl.text,
                            wholeBook: _searchWholeBook,
                          ),
                          child: const Text('Thay hết',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: BooknewColors.coralRed)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

            // Thẻ thay thế hàng loạt
            if (_isEditMode && !_showSearchBar) _buildBulkCard(),

            // Main Reading / Editing / Compare Body
            Expanded(
              child: _isCompareMode
                  ? _buildCompareBody(chapter)
                  : _readingMode == ManualReadingMode.horizontalSwipe
                      ? PageView.builder(
                          controller: _pageCtrl,
                          itemCount: _chapters.length,
                          onPageChanged: (i) {
                            _commitInlineParagraphEdit();
                            setState(() {
                              _chapterIndex = i;
                              _activeParagraphIndex = 0;
                            });
                          },
                          itemBuilder: (_, i) => _buildChapterList(_chapters[i]),
                        )
                      : _buildChapterList(chapter),
            ),

            // Bottom Chapter Navigation Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: const BoxDecoration(
                color: _sepiaCard,
                border: Border(
                    top: BorderSide(color: _sepiaDivider, width: 1.2)),
              ),
              child: Row(
                children: [
                  NeoBlockButton(
                    text: 'Chương trước',
                    icon: Icons.chevron_left_rounded,
                    height: 34,
                    enabled: _chapterIndex > 0,
                    onTap: () => _jumpToChapter(_chapterIndex - 1),
                  ),
                  Expanded(
                    child: Text(
                      '${_chapterIndex + 1} / ${_chapters.length}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: _sepiaSubtle,
                      ),
                    ),
                  ),
                  NeoBlockButton(
                    text: 'Chương sau',
                    icon: Icons.chevron_right_rounded,
                    height: 34,
                    enabled: _chapterIndex + 1 < _chapters.length,
                    onTap: () => _jumpToChapter(_chapterIndex + 1),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChapterList(ManualChapterContent ch) {
    return ListView.builder(
      controller: _mainScrollCtrl,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
      itemCount: ch.currentParagraphs.length + 1,
      itemBuilder: (_, idx) {
        if (idx == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              ch.title,
              style: TextStyle(
                fontSize: _fontSize + 4,
                fontWeight: FontWeight.w900,
                color: _sepiaInk,
                height: 1.35,
              ),
            ),
          );
        }
        final pIdx = idx - 1;
        final text = ch.currentParagraphs[pIdx];
        final isActive = pIdx == _activeParagraphIndex;
        final isEditingThis = _editingParagraphIndex == pIdx;

        if (isEditingThis) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(boxShadow: neoDrop(context),
              color: _sepiaActivePara,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _sepiaAccent, width: 1.4),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _paraEditCtrl,
                  maxLines: null,
                  autofocus: true,
                  style: TextStyle(
                    fontSize: _fontSize,
                    color: _sepiaInk,
                    height: 1.55,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
enabledBorder: InputBorder.none,
focusedBorder: InputBorder.none,
filled: false,
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _SepiaToolChip(
                      label: 'Xong',
                      active: true,
                      onTap: _commitInlineParagraphEdit,
                    ),
                    _SepiaToolChip(
                      label: '+ Đoạn dưới',
                      active: false,
                      onTap: () {
                        _commitInlineParagraphEdit();
                        _insertParagraphBelow(pIdx);
                      },
                    ),
                    if (pIdx + 1 < ch.currentParagraphs.length)
                      _SepiaToolChip(
                        label: 'Gộp đoạn dưới',
                        active: false,
                        onTap: () {
                          _commitInlineParagraphEdit();
                          _mergeWithNextParagraph(pIdx);
                        },
                      ),
                    if (ch.currentParagraphs.length > 1)
                      _SepiaToolChip(
                        label: 'Xóa đoạn',
                        active: false,
                        onTap: () => _deleteParagraph(pIdx),
                      ),
                  ],
                ),
              ],
            ),
          );
        }

        return GestureDetector(
          onTap: () {
            if (_isEditMode) {
              _startInlineEdit(pIdx);
            } else {
              setState(() => _activeParagraphIndex = pIdx);
            }
          },
          onLongPress: () => _showParagraphQuickActions(pIdx, text),
          child: Container(
            margin: const EdgeInsets.only(bottom: 11),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: isActive ? _sepiaActivePara : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: _isEditMode
                  ? Border.all(color: _sepiaDivider, width: 0.9)
                  : null,
            ),
            child: Text(
              text,
              textAlign: TextAlign.justify,
              style: TextStyle(
                fontSize: _fontSize,
                height: 1.65,
                color: _sepiaInk,
              ),
            ),
          ),
        );
      },
    );
  }

  void _showParagraphQuickActions(int pIdx, String text) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _sepiaBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NeoTile(child: ListTile(
                dense: true,
                leading: const Icon(Icons.edit_rounded, color: _sepiaAccent),
                title: const Text('Sửa đoạn văn này'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  setState(() => _isEditMode = true);
                  _startInlineEdit(pIdx);
                },
              )),
              NeoTile(child: ListTile(
                dense: true,
                leading: const Icon(Icons.bookmark_add_rounded,
                    color: _sepiaAccent),
                title: const Text('Đánh dấu đoạn này'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  setState(() {
                    _bookmarks.add(_ManualBookmark(
                      chapterIndex: _chapterIndex,
                      paragraphIndex: pIdx,
                      preview: text,
                    ));
                  });
                  _showToast('Đã đánh dấu đoạn #${pIdx + 1}');
                },
              )),
              NeoTile(child: ListTile(
                dense: true,
                leading:
                    const Icon(Icons.volume_up_rounded, color: _sepiaAccent),
                title: const Text('Đọc thử đoạn này (TTS)'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  setState(() => _activeParagraphIndex = pIdx);
                  _toggleSpeakActiveParagraph();
                },
              )),
              if (pIdx > 0)
                NeoTile(child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.call_split_rounded,
                      color: _sepiaAccent),
                  title: const Text('Tách thành chương mới từ đoạn này'),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _pushUndo('Tách chương tại đoạn #${pIdx + 1}');
                    final beforeCurr =
                        _currentChapter.currentParagraphs.sublist(0, pIdx);
                    final afterCurr =
                        _currentChapter.currentParagraphs.sublist(pIdx);
                    setState(() {
                      _chapters[_chapterIndex] = _currentChapter.copyWith(
                        currentParagraphs: beforeCurr,
                      );
                      _chapters.insert(
                        _chapterIndex + 1,
                        ManualChapterContent(
                          index: _chapterIndex + 1,
                          title: '${_currentChapter.title} (Phần 2)',
                          originalParagraphs: List<String>.from(afterCurr),
                          currentParagraphs: afterCurr,
                        ),
                      );
                      _reindexChapters();
                    });
                    _showToast('Đã tách thành chương mới');
                  },
                )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompareBody(ManualChapterContent ch) {
    final maxLen = ch.currentParagraphs.length > ch.originalParagraphs.length
        ? ch.currentParagraphs.length
        : ch.originalParagraphs.length;

    return Row(
      children: [
        // Left: Original
        Expanded(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 5),
                color: BooknewColors.coralRedSoft,
                child: const Text(
                  'BẢN GỐC',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: BooknewColors.coralRed,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: _compareOrigScrollCtrl,
                  padding: const EdgeInsets.all(10),
                  itemCount: maxLen,
                  itemBuilder: (_, i) {
                    final orig = i < ch.originalParagraphs.length
                        ? ch.originalParagraphs[i]
                        : '';
                    final curr = i < ch.currentParagraphs.length
                        ? ch.currentParagraphs[i]
                        : '';
                    final changed = orig != curr;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: changed
                            ? BooknewColors.coralRedSoft
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        orig.isEmpty ? '—' : orig,
                        style: TextStyle(
                          fontSize: (_fontSize - 2.5).clamp(11.5, 22),
                          color: _sepiaInk,
                          height: 1.5,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1, color: _sepiaDivider),
        // Right: Current cleaned/edited
        Expanded(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 5),
                color: BooknewColors.emeraldGreenSoft,
                child: const Text(
                  'BẢN SẠCH (HIỆN TẠI)',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: BooknewColors.emeraldGreen,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: _compareCurrScrollCtrl,
                  padding: const EdgeInsets.all(10),
                  itemCount: maxLen,
                  itemBuilder: (_, i) {
                    final orig = i < ch.originalParagraphs.length
                        ? ch.originalParagraphs[i]
                        : '';
                    final curr = i < ch.currentParagraphs.length
                        ? ch.currentParagraphs[i]
                        : '';
                    final changed = orig != curr;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: changed
                            ? BooknewColors.emeraldGreenSoft
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        curr.isEmpty ? '(Đã xóa / gộp)' : curr,
                        style: TextStyle(
                          fontSize: (_fontSize - 2.5).clamp(11.5, 22),
                          fontWeight:
                              changed ? FontWeight.w700 : FontWeight.w400,
                          color: _sepiaInk,
                          height: 1.5,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SepiaToolChip extends StatelessWidget {
  const _SepiaToolChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(boxShadow: neoDrop(context),
          color: active ? const Color(0xFF8B5A2B) : const Color(0xFFE8D8B5),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: const Color(0xFF8B5A2B), width: 1),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: active ? Colors.white : const Color(0xFF2B2118),
          ),
        ),
      ),
    );
  }
}
