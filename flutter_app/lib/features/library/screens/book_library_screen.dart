import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../ui/widgets/neo_components.dart';
import '../../../ui/widgets/neo_liquid_droplet.dart';
import '../../cleanbook/state/cleanbook_controller.dart';
import '../../reader/screens/book_reader_screen.dart';
import '../../sync/screens/sync_settings_screen.dart';
import '../../sync/state/cloud_sync_controller.dart';
import '../models/library_models.dart';
import '../state/library_controller.dart';
import '../widgets/library_audiobooks_section.dart';
import '../widgets/library_book_cover.dart';
import '../widgets/library_dialogs.dart';
import '../widgets/library_view_modes.dart';

/// Complete Book Library Screen ("Thư viện sách") ported from `BookLibraryScreen.kt`.
/// Includes:
/// - Main header with info stats, multi-select, cloud sync sheet, multi-format import & quick menu
/// - Search bar with Vietnamese diacritic-insensitive matching & Glide Search match navigator
/// - 2-row 7-tab Neo-Brutalist filter bar (Kho sách, Sách, Tác giả, Sách nói, Thể loại, Định dạng, Sưu tập)
/// - 5 Book Display Modes (List, 3-col Grid, 2-col Large Grid, 3D Bookshelf, Card Deck)
/// - Multi-version duplicate detector ("Kho sách") with keep/dismiss/restore & batch cleanup
/// - Drill-downs for Authors, Genres, Formats, and Collections (with inline collection search)
/// - Independent External Audiobooks ("Sách nói") with playback & collections
/// - Reactive multi-format import wizard & per-book CleanBook / Pre-Translate workflows
class BookLibraryScreen extends StatefulWidget {
  const BookLibraryScreen({
    super.key,
    required this.controller,
    this.cleanbookController,
    this.cloudSyncController,
  });

  final LibraryController controller;
  final CleanbookController? cleanbookController;
  final CloudSyncController? cloudSyncController;

  @override
  State<BookLibraryScreen> createState() => _BookLibraryScreenState();
}

class _BookLibraryScreenState extends State<BookLibraryScreen> {
  LibraryFilterMode _filterMode = LibraryFilterMode.books;
  LibrarySortOption _sortOption = LibrarySortOption.recent;
  LibraryReadStatusFilter _readStatusFilter = LibraryReadStatusFilter.all;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _collectionSearchController = TextEditingController();
  final TextEditingController _importCollectionNameController = TextEditingController();

  String _searchQuery = '';
  bool _collectionSearchOpen = false;
  String _collectionSearchQuery = '';
  int _glideMatchIndex = 0;

  // Contextual navigation states
  String? _openedCollectionId;
  String? _drillDownCategory; // Selected Author / Genre / Format

  // Multi-select batch state
  bool _isMultiSelectMode = false;
  final Set<String> _selectedBookIds = {};

  // Duplicate cleanup ("Kho sách") state
  final Set<String> _selectedDuplicateIds = {};
  final Set<String> _dismissedDuplicateGroupKeys = {};

  String? _lastShownStatusMessage;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _searchController.dispose();
    _collectionSearchController.dispose();
    _importCollectionNameController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final msg = widget.controller.statusMessage;
    if (msg != null && msg != _lastShownStatusMessage && mounted) {
      _lastShownStatusMessage = msg;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(msg),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
        widget.controller.clearStatusMessage();
        _lastShownStatusMessage = null;
      });
    }
  }

  BookCollection? get _openedCollection {
    if (_openedCollectionId == null) return null;
    for (final c in widget.controller.collections) {
      if (c.id == _openedCollectionId) return c;
    }
    return null;
  }

  void _exitMultiSelect() {
    setState(() {
      _isMultiSelectMode = false;
      _selectedBookIds.clear();
    });
  }

  void _toggleBookSelection(String bookId) {
    setState(() {
      if (_selectedBookIds.contains(bookId)) {
        _selectedBookIds.remove(bookId);
      } else {
        _selectedBookIds.add(bookId);
      }
    });
  }

  List<LibraryBook> _applyStatusAndSort(List<LibraryBook> input) {
    final filtered = input.where((b) {
      final pct = b.progressPercent;
      switch (_readStatusFilter) {
        case LibraryReadStatusFilter.all:
          return true;
        case LibraryReadStatusFilter.reading:
          return (pct > 0 && pct < 100) ||
              (b.readingStatus == BookReadingStatus.reading && pct > 0 && pct < 100);
        case LibraryReadStatusFilter.unread:
          return pct == 0 && b.readingStatus != BookReadingStatus.completed;
        case LibraryReadStatusFilter.completed:
          return pct >= 100 || b.readingStatus == BookReadingStatus.completed;
      }
    }).toList();

    switch (_sortOption) {
      case LibrarySortOption.recent:
        filtered.sort((a, b) {
          final cmp = b.lastOpenedAtMillis.compareTo(a.lastOpenedAtMillis);
          return cmp != 0 ? cmp : b.addedAtMillis.compareTo(a.addedAtMillis);
        });
      case LibrarySortOption.newest:
        filtered.sort((a, b) => b.addedAtMillis.compareTo(a.addedAtMillis));
      case LibrarySortOption.titleAz:
        filtered.sort((a, b) => normalizeVietnameseQuery(a.title)
            .compareTo(normalizeVietnameseQuery(b.title)));
      case LibrarySortOption.authorAz:
        filtered.sort((a, b) => normalizeVietnameseQuery(a.author)
            .compareTo(normalizeVietnameseQuery(b.author)));
      case LibrarySortOption.progressDesc:
        filtered.sort((a, b) => b.progressPercent.compareTo(a.progressPercent));
    }
    return filtered;
  }

  bool _bookMatchesQuery(LibraryBook book, String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    return normalizeVietnameseQuery(book.title).contains(normalizedQuery) ||
        normalizeVietnameseQuery(book.author).contains(normalizedQuery) ||
        normalizeVietnameseQuery(book.genre).contains(normalizedQuery) ||
        normalizeVietnameseQuery(book.sourceType).contains(normalizedQuery);
  }

  void _openBookReader(LibraryBook book) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdvancedBookReaderScreen(
          book: book,
          libraryController: widget.controller,
          cleanbookController: widget.cleanbookController,
        ),
      ),
    );
  }

  void _openEditBookDialog(LibraryBook book) {
    showEditLibraryBookDialog(
      context: context,
      initialTitle: book.title,
      initialAuthor: book.author,
      initialGenre: book.genre,
      initialStatus: book.readingStatus,
      initialCoverPath: book.coverPath,
      initialTemplateKey: book.coverTemplateKey,
      initialAccentArgb: book.coverAccentArgb,
      onSave: ({
        required title,
        required author,
        required genre,
        required status,
        template,
        customCoverPath,
        accentArgb,
      }) {
        widget.controller.updateBookMetadataAndCover(
          bookId: book.id,
          title: title,
          author: author,
          genre: genre,
          readingStatus: status,
          template: template,
          customCoverPath: customCoverPath,
          coverAccentArgb: accentArgb,
        );
      },
    );
  }

  void _openPickCollectionForBooks(List<String> bookIds, {bool moveFromOpened = false}) {
    final c = widget.controller;
    final openedCol = _openedCollection;
    showPickCollectionDialog(
      context: context,
      dialogTitle: moveFromOpened
          ? 'Chuyển ${bookIds.length} sách sang bộ sưu tập'
          : 'Thêm ${bookIds.length} sách vào bộ sưu tập',
      collections: c.collections,
      onSelectCollection: (target) async {
        await c.addBooksToCollection(target.id, bookIds);
        if (moveFromOpened && openedCol != null && openedCol.id != target.id) {
          final remaining = openedCol.bookIds
              .where((id) => !bookIds.contains(id))
              .toSet();
          await c.setCollectionBooks(openedCol.id, remaining);
        }
        if (_isMultiSelectMode) _exitMultiSelect();
      },
      onCreateNew: () {
        showCreateCollectionDialog(
          context: context,
          onConfirm: (name) async {
            await c.createCollection(name, initialBookIds: bookIds);
            if (_isMultiSelectMode) _exitMultiSelect();
          },
        );
      },
    );
  }

  void _openCloudSyncScreen() {
    final syncCtrl = widget.cloudSyncController;
    if (syncCtrl == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SyncSettingsScreen(controller: syncCtrl),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final neo = context.neo;
        final cs = Theme.of(context).colorScheme;

        if (!c.initialized) {
          return const Center(child: CircularProgressIndicator());
        }

        final allDuplicateGroups = c.detectDuplicateGroups();
        final visibleDuplicateGroups = allDuplicateGroups
            .where((g) => !_dismissedDuplicateGroupKeys.contains(g.groupKey))
            .toList();
        final duplicateBadgeCount = visibleDuplicateGroups.length;

        final openedCol = _openedCollection;
        final isInsideCollection = openedCol != null;
        final isInsideDrillDown = _drillDownCategory != null && !isInsideCollection;
        final isInsideVault = _filterMode == LibraryFilterMode.bookVault &&
            !isInsideCollection &&
            !isInsideDrillDown;

        // Compute displayed book list for current context
        final activeSearchRaw =
            isInsideCollection ? _collectionSearchQuery : _searchQuery;
        final activeNormQuery = normalizeVietnameseQuery(activeSearchRaw);

        List<LibraryBook> baseContextBooks;
        if (isInsideCollection) {
          final idSet = openedCol.bookIds.toSet();
          baseContextBooks = c.books.where((b) => idSet.contains(b.id)).toList();
        } else if (isInsideDrillDown) {
          baseContextBooks = c.books.where((b) {
            switch (_filterMode) {
              case LibraryFilterMode.authors:
                return b.author == _drillDownCategory;
              case LibraryFilterMode.genres:
                final g = b.genre.trim().isEmpty ? 'Chưa phân loại' : b.genre.trim();
                return g == _drillDownCategory;
              case LibraryFilterMode.formats:
                return b.sourceType.toUpperCase() == _drillDownCategory;
              default:
                return true;
            }
          }).toList();
        } else {
          baseContextBooks = List<LibraryBook>.from(c.books);
        }

        final sortedBooks = _applyStatusAndSort(baseContextBooks);
        final useGlideMode = c.viewMode.isGlideSearchMode &&
            (isInsideCollection ||
                isInsideDrillDown ||
                _filterMode == LibraryFilterMode.books);

        final matchedBooks = activeNormQuery.isEmpty
            ? const <LibraryBook>[]
            : sortedBooks.where((b) => _bookMatchesQuery(b, activeNormQuery)).toList();

        final displayBooks = (!useGlideMode && activeNormQuery.isNotEmpty)
            ? matchedBooks
            : sortedBooks;

        final safeGlideIdx = matchedBooks.isEmpty
            ? 0
            : _glideMatchIndex.clamp(0, matchedBooks.length - 1);
        final highlightedBookId =
            useGlideMode && matchedBooks.isNotEmpty ? matchedBooks[safeGlideIdx].id : null;
        final matchedIdSet = matchedBooks.map((b) => b.id).toSet();

        final callbacks = LibraryBookCallbacks(
          onOpenBook: _openBookReader,
          onToggleSelect: _toggleBookSelection,
          onEditBook: _openEditBookDialog,
          onPreTranslateBook: c.requestPreTranslateBook,
          onCleanBook: c.startCleanBookInPlace,
          onAddToCollection: (book) => _openPickCollectionForBooks([book.id]),
          onExportBook: c.exportOrShareBook,
          onDeleteBook: (bookId) {
            if (isInsideCollection) {
              final next = openedCol.bookIds.where((id) => id != bookId).toSet();
              c.setCollectionBooks(openedCol.id, next);
            } else {
              c.deleteBook(bookId);
            }
          },
          deleteLabel:
              isInsideCollection ? 'Gỡ khỏi bộ sưu tập' : 'Xóa khỏi thư viện',
        );

        return Stack(
          children: [
            SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Header (Main vs Collection vs DrillDown vs Vault)
                        if (isInsideCollection)
                          _buildCollectionHeader(context, openedCol)
                        else if (isInsideDrillDown)
                          _buildDrillDownHeader(context, _drillDownCategory!, sortedBooks.length)
                        else if (isInsideVault)
                          _buildVaultHeader(context, visibleDuplicateGroups.length)
                        else
                          _buildMainHeader(context, c),

                        const SizedBox(height: 8),

                        // 2. Search Bar + Filter Tune button (Main views)
                        if (!isInsideCollection && !isInsideVault) ...[
                          _buildSearchAndTuneRow(
                            context: context,
                            controller: _searchController,
                            query: _searchQuery,
                            onQueryChanged: (v) => setState(() {
                              _searchQuery = v;
                              _glideMatchIndex = 0;
                            }),
                            useGlideNav: useGlideMode && activeNormQuery.isNotEmpty,
                            matchCount: matchedBooks.length,
                            currentMatchIndex: safeGlideIdx,
                            onPrevMatch: () {
                              if (matchedBooks.isEmpty) return;
                              setState(() {
                                _glideMatchIndex =
                                    (safeGlideIdx - 1 + matchedBooks.length) %
                                        matchedBooks.length;
                              });
                            },
                            onNextMatch: () {
                              if (matchedBooks.isEmpty) return;
                              setState(() {
                                _glideMatchIndex =
                                    (safeGlideIdx + 1) % matchedBooks.length;
                              });
                            },
                            showTuneButton: _filterMode != LibraryFilterMode.audiobooks,
                          ),
                          const SizedBox(height: 8),
                        ],

                        // Inline collection search bar
                        if (isInsideCollection && _collectionSearchOpen) ...[
                          _buildSearchAndTuneRow(
                            context: context,
                            controller: _collectionSearchController,
                            query: _collectionSearchQuery,
                            onQueryChanged: (v) => setState(() {
                              _collectionSearchQuery = v;
                              _glideMatchIndex = 0;
                            }),
                            useGlideNav: useGlideMode && activeNormQuery.isNotEmpty,
                            matchCount: matchedBooks.length,
                            currentMatchIndex: safeGlideIdx,
                            onPrevMatch: () {
                              if (matchedBooks.isEmpty) return;
                              setState(() {
                                _glideMatchIndex =
                                    (safeGlideIdx - 1 + matchedBooks.length) %
                                        matchedBooks.length;
                              });
                            },
                            onNextMatch: () {
                              if (matchedBooks.isEmpty) return;
                              setState(() {
                                _glideMatchIndex =
                                    (safeGlideIdx + 1) % matchedBooks.length;
                              });
                            },
                            showTuneButton: false,
                            hintText: 'Tìm sách trong "${openedCol.name}"…',
                          ),
                          const SizedBox(height: 8),
                        ],

                        // 3. Two-row 7-tab Neo-Brutalist Filter Bar (only at top level)
                        if (!isInsideCollection && !isInsideDrillDown && !isInsideVault) ...[
                          _buildFilterTabsBar(context, duplicateBadgeCount),
                          const SizedBox(height: 8),
                        ],

                        // 4. Multi-Select Batch Action Toolbar
                        if (_isMultiSelectMode) ...[
                          _buildMultiSelectToolbar(
                            context: context,
                            visibleBooks: displayBooks,
                            openedCollection: openedCol,
                          ),
                          const SizedBox(height: 8),
                        ],

                        // 5. Post-Import Audiobook Collection Prompt Banner
                        if (_filterMode == LibraryFilterMode.audiobooks &&
                            c.pendingImportedAudiobookIds.isNotEmpty) ...[
                          _buildAudiobookPostImportBanner(context, c),
                          const SizedBox(height: 8),
                        ],

                        // 6. Main Dynamic Content Area
                        Expanded(
                          child: _buildBodyContent(
                            context: context,
                            controller: c,
                            neo: neo,
                            cs: cs,
                            isInsideCollection: isInsideCollection,
                            isInsideDrillDown: isInsideDrillDown,
                            isInsideVault: isInsideVault,
                            displayBooks: displayBooks,
                            callbacks: callbacks,
                            highlightedBookId: highlightedBookId,
                            matchedIdSet: matchedIdSet,
                            allDuplicateGroups: allDuplicateGroups,
                            visibleDuplicateGroups: visibleDuplicateGroups,
                            activeNormQuery: activeNormQuery,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Reactive Import Flow Modal Overlay
            if (c.importFlowState.step != ImportFlowStep.idle)
              _buildImportFlowOverlay(context, c),

            // Reactive Per-Book Action Modal Overlay (Translate / CleanBook)
            if (c.bookActionState.step != BookActionStep.idle)
              _buildBookActionOverlay(context, c),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // HEADERS
  // ---------------------------------------------------------------------------

  Widget _buildMainHeader(BuildContext context, LibraryController c) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Thư viện sách',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(width: 6),
            NeoCircleIconButton(
              onTap: () => showLibraryInfoStatsDialog(
                context: context,
                controller: c,
                onOpenReaderSettings: () => showReaderGeneralSettingsSheet(
                  context: context,
                  controller: c,
                ),
              ),
              size: 26,
              child: const Icon(Icons.priority_high_rounded, size: 14),
            ),
            const Spacer(),
            // 4-icon Neo-Brutalist Quick Action Pill
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: neo.paperSurface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: neo.inkBorder, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: neo.hardShadow,
                    offset: const Offset(2.5, 2.5),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _QuickPillIconBtn(
                    icon: _isMultiSelectMode
                        ? Icons.close_rounded
                        : Icons.checklist_rounded,
                    tooltip: 'Chọn nhiều sách',
                    active: _isMultiSelectMode,
                    onTap: () {
                      setState(() {
                        _isMultiSelectMode = !_isMultiSelectMode;
                        _selectedBookIds.clear();
                      });
                    },
                  ),
                  _QuickPillIconBtn(
                    icon: Icons.cloud_sync_rounded,
                    tooltip: 'Đồng bộ đám mây',
                    iconColor: BookTifloColors.cloudAccent,
                    onTap: _openCloudSyncScreen,
                  ),
                  _QuickPillIconBtn(
                    icon: Icons.add_rounded,
                    tooltip: 'Nhập sách mới',
                    iconColor: BookTifloColors.cobaltBlue,
                    onTap: () => c.pickAndImportBooks(asCollection: false),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Tùy chọn thư viện',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 195),
                    icon: const Icon(Icons.link_rounded, size: 18),
                    onSelected: (value) {
                      switch (value) {
                        case 'reader_settings':
                          showReaderGeneralSettingsSheet(
                            context: context,
                            controller: c,
                          );
                        case 'new_collection':
                          showCreateCollectionDialog(
                            context: context,
                            onConfirm: (name) => c.createCollection(name),
                          );
                        case 'import_multi':
                          c.pickAndImportBooks(asCollection: false);
                        case 'import_collection':
                          c.pickAndImportBooks(asCollection: true);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'reader_settings',
                        child: Row(
                          children: [
                            Icon(Icons.settings_rounded, size: 18),
                            SizedBox(width: 8),
                            Text('Cài đặt đọc sách', style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'new_collection',
                        child: Row(
                          children: [
                            Icon(Icons.create_new_folder_rounded, size: 18),
                            SizedBox(width: 8),
                            Text('Tạo bộ sưu tập', style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'import_multi',
                        child: Row(
                          children: [
                            Icon(Icons.library_add_rounded, size: 18),
                            SizedBox(width: 8),
                            Text('Nhập nhiều sách', style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'import_collection',
                        child: Row(
                          children: [
                            Icon(Icons.folder_zip_rounded, size: 18),
                            SizedBox(width: 8),
                            Text('Nhập bộ sưu tập', style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '${c.books.length} cuốn sách • ${c.collections.length} bộ sưu tập • ${c.viewMode.label}',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildCollectionHeader(BuildContext context, BookCollection col) {
    final c = widget.controller;
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;

    return Row(
      children: [
        NeoCircleIconButton(
          onTap: () => setState(() {
            _openedCollectionId = null;
            _collectionSearchOpen = false;
            _collectionSearchQuery = '';
            _collectionSearchController.clear();
            _exitMultiSelect();
          }),
          size: 34,
          child: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                col.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              Text(
                '${col.bookIds.length} cuốn sách trong bộ sưu tập',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
        NeoCircleIconButton(
          onTap: () => setState(() {
            _collectionSearchOpen = !_collectionSearchOpen;
            if (!_collectionSearchOpen) {
              _collectionSearchQuery = '';
              _collectionSearchController.clear();
            }
          }),
          size: 34,
          highlighted: _collectionSearchOpen,
          highlightBg: BookTifloColors.amberGold,
          child: Icon(
            _collectionSearchOpen ? Icons.close_rounded : Icons.search_rounded,
            size: 16,
            color: _collectionSearchOpen ? BookTifloColors.neoInkLight : cs.onSurface,
          ),
        ),
        const SizedBox(width: 6),
        NeoCircleIconButton(
          onTap: () => setState(() {
            _isMultiSelectMode = !_isMultiSelectMode;
            _selectedBookIds.clear();
          }),
          size: 34,
          highlighted: _isMultiSelectMode,
          highlightBg: neo.accentBlue,
          child: Icon(
            Icons.checklist_rounded,
            size: 16,
            color: _isMultiSelectMode ? Colors.white : cs.onSurface,
          ),
        ),
        const SizedBox(width: 6),
        NeoBrutalistPressBox(
          onTap: () => showAddBooksToCollectionDialog(
            context: context,
            collection: col,
            allBooks: c.books,
            onSaveSelection: (ids) => c.setCollectionBooks(col.id, ids),
          ),
          isPill: true,
          height: 34,
          shadowOffset: 2,
          containerColor: BookTifloColors.amberGold,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_rounded, size: 15, color: BookTifloColors.neoInkLight),
              SizedBox(width: 3),
              Text(
                'Thêm sách',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: BookTifloColors.neoInkLight,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDrillDownHeader(BuildContext context, String groupTitle, int count) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        NeoCircleIconButton(
          onTap: () => setState(() {
            _drillDownCategory = null;
            _exitMultiSelect();
          }),
          size: 34,
          child: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                groupTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              Text(
                '${_filterMode.label} • $count cuốn sách',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVaultHeader(BuildContext context, int groupCount) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        NeoCircleIconButton(
          onTap: () => setState(() {
            _filterMode = LibraryFilterMode.books;
            _selectedDuplicateIds.clear();
          }),
          size: 34,
          child: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Kho sách · Dọn bản trùng',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              Text(
                groupCount == 0
                    ? 'Không phát hiện đầu sách nhiều phiên bản'
                    : 'Phát hiện $groupCount nhóm sách có nhiều phiên bản',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // SEARCH BAR & TWO-ROW 7-TAB FILTER BAR
  // ---------------------------------------------------------------------------

  Widget _buildSearchAndTuneRow({
    required BuildContext context,
    required TextEditingController controller,
    required String query,
    required ValueChanged<String> onQueryChanged,
    required bool useGlideNav,
    required int matchCount,
    required int currentMatchIndex,
    required VoidCallback onPrevMatch,
    required VoidCallback onNextMatch,
    required bool showTuneButton,
    String hintText = 'Tìm sách, tác giả, thể loại…',
  }) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;

    return Row(
      children: [
        Expanded(
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: neo.paperSurface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: neo.inkBorder, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: neo.hardShadow,
                  offset: const Offset(2.5, 2.5),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 7),
                Expanded(
                  child: TextField(
                    controller: controller,
                    onChanged: onQueryChanged,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: hintText,
                      hintStyle: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                if (useGlideNav) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: matchCount > 0
                          ? BookTifloColors.amberGoldSoft
                          : BookTifloColors.coralRedSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      matchCount > 0
                          ? '${currentMatchIndex + 1}/$matchCount'
                          : '0',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: BookTifloColors.neoInkLight,
                      ),
                    ),
                  ),
                  if (matchCount > 1) ...[
                    InkWell(
                      onTap: onPrevMatch,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 2),
                        child: Icon(Icons.keyboard_arrow_up_rounded, size: 18),
                      ),
                    ),
                    InkWell(
                      onTap: onNextMatch,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 2),
                        child: Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                      ),
                    ),
                  ],
                ],
                if (query.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      controller.clear();
                      onQueryChanged('');
                    },
                    child: Icon(Icons.cancel_rounded,
                        size: 16, color: cs.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ),
        if (showTuneButton) ...[
          const SizedBox(width: 8),
          NeoCircleIconButton(
            onTap: () => showLibrarySortFilterSheet(
              context: context,
              statusFilter: _readStatusFilter,
              sortOption: _sortOption,
              viewMode: widget.controller.viewMode,
              onStatusChanged: (v) => setState(() => _readStatusFilter = v),
              onSortChanged: (v) => setState(() => _sortOption = v),
              onViewModeChanged: widget.controller.setViewMode,
              onOpenReaderSettings: () => showReaderGeneralSettingsSheet(
                context: context,
                controller: widget.controller,
              ),
            ),
            size: 40,
            highlighted: _readStatusFilter != LibraryReadStatusFilter.all ||
                _sortOption != LibrarySortOption.recent,
            highlightBg: BookTifloColors.amberGold,
            child: Icon(
              Icons.tune_rounded,
              size: 18,
              color: (_readStatusFilter != LibraryReadStatusFilter.all ||
                      _sortOption != LibrarySortOption.recent)
                  ? BookTifloColors.neoInkLight
                  : cs.onSurface,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFilterTabsBar(BuildContext context, int duplicateBadgeCount) {
    final neo = context.neo;
    const row1Tabs = [
      LibraryFilterMode.books,
      LibraryFilterMode.authors,
      LibraryFilterMode.audiobooks,
    ];
    const row2Tabs = [
      LibraryFilterMode.genres,
      LibraryFilterMode.formats,
      LibraryFilterMode.collections,
    ];

    return Column(
      children: [
        // Row 1: "Kho sách" pill + [Sách, Tác giả, Sách nói]
        Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                NeoBrutalistPressBox(
                  onTap: () => setState(() {
                    _filterMode = LibraryFilterMode.bookVault;
                    _drillDownCategory = null;
                    _openedCollectionId = null;
                    _exitMultiSelect();
                  }),
                  isPill: true,
                  height: 35,
                  shadowOffset: 2,
                  containerColor: duplicateBadgeCount > 0
                      ? BookTifloColors.coralRedSoft
                      : neo.paperSurface,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.inventory_2_rounded,
                        size: 13,
                        color: duplicateBadgeCount > 0
                            ? BookTifloColors.coralRed
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Kho sách',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: duplicateBadgeCount > 0
                              ? BookTifloColors.coralRed
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                if (duplicateBadgeCount > 0)
                  Positioned(
                    right: -4,
                    top: -5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: BookTifloColors.coralRed,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: neo.inkBorder, width: 1.2),
                      ),
                      child: Text(
                        '$duplicateBadgeCount',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 7),
            Expanded(
              child: _SegmentedFilterCapsule(
                modes: row1Tabs,
                selected: _filterMode,
                onSelect: (m) => setState(() {
                  _filterMode = m;
                  _drillDownCategory = null;
                  _openedCollectionId = null;
                  _exitMultiSelect();
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Row 2: [Thể loại, Định dạng, Sưu tập]
        _SegmentedFilterCapsule(
          modes: row2Tabs,
          selected: _filterMode,
          onSelect: (m) => setState(() {
            _filterMode = m;
            _drillDownCategory = null;
            _openedCollectionId = null;
            _exitMultiSelect();
          }),
        ),
      ],
    );
  }

  Widget _buildMultiSelectToolbar({
    required BuildContext context,
    required List<LibraryBook> visibleBooks,
    required BookCollection? openedCollection,
  }) {
    final c = widget.controller;
    final allVisibleIds = visibleBooks.map((b) => b.id).toSet();
    final allSelected =
        allVisibleIds.isNotEmpty && _selectedBookIds.containsAll(allVisibleIds);

    return NeoCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      backgroundColor: BookTifloColors.amberGoldSoft,
      child: Row(
        children: [
          GestureDetector(
            onTap: () => setState(() {
              if (allSelected) {
                _selectedBookIds.clear();
              } else {
                _selectedBookIds.addAll(allVisibleIds);
              }
            }),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  allSelected
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  size: 18,
                  color: BookTifloColors.neoInkLight,
                ),
                const SizedBox(width: 4),
                Text(
                  '${_selectedBookIds.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: BookTifloColors.neoInkLight,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          if (_selectedBookIds.isNotEmpty) ...[
            NeoSurfacePillButton(
              text: openedCollection != null ? 'Chuyển đi' : 'Sưu tập',
              height: 30,
              onTap: () => _openPickCollectionForBooks(
                _selectedBookIds.toList(),
                moveFromOpened: openedCollection != null,
              ),
            ),
            const SizedBox(width: 6),
            TwoTapDeletePillButton(
              label: openedCollection != null ? 'Gỡ' : 'Xóa',
              onConfirmedDelete: () async {
                if (openedCollection != null) {
                  final next = openedCollection.bookIds
                      .where((id) => !_selectedBookIds.contains(id))
                      .toSet();
                  await c.setCollectionBooks(openedCollection.id, next);
                } else {
                  await c.deleteBooks(Set<String>.from(_selectedBookIds));
                }
                _exitMultiSelect();
              },
            ),
            const SizedBox(width: 6),
          ],
          TextButton(
            onPressed: _exitMultiSelect,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(40, 30),
            ),
            child: const Text(
              'Xong',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: BookTifloColors.neoInkLight,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudiobookPostImportBanner(BuildContext context, LibraryController c) {
    final ids = c.pendingImportedAudiobookIds;
    return NeoCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      backgroundColor: BookTifloColors.amberGoldSoft,
      child: Row(
        children: [
          const Icon(Icons.headphones_rounded,
              size: 18, color: BookTifloColors.neoInkLight),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Vừa thêm ${ids.length} sách nói. Đưa vào bộ sưu tập?',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: BookTifloColors.neoInkLight,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              showCreateCollectionDialog(
                context: context,
                title: 'Tạo bộ sưu tập sách nói',
                onConfirm: (name) =>
                    c.createAudiobookCollection(name, initialIds: ids),
              );
            },
            child: const Text('Tạo mới',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 16),
            onPressed: c.dismissPendingAudiobookImportPrompt,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // BODY CONTENT BY TAB / CONTEXT
  // ---------------------------------------------------------------------------

  Widget _buildBodyContent({
    required BuildContext context,
    required LibraryController controller,
    required NeoBrutalistTokens neo,
    required ColorScheme cs,
    required bool isInsideCollection,
    required bool isInsideDrillDown,
    required bool isInsideVault,
    required List<LibraryBook> displayBooks,
    required LibraryBookCallbacks callbacks,
    required String? highlightedBookId,
    required Set<String> matchedIdSet,
    required List<DuplicateBookGroup> allDuplicateGroups,
    required List<DuplicateBookGroup> visibleDuplicateGroups,
    required String activeNormQuery,
  }) {
    if (isInsideVault) {
      return _buildDuplicateVaultView(
        context: context,
        allGroups: allDuplicateGroups,
        visibleGroups: visibleDuplicateGroups,
      );
    }

    if (isInsideCollection || isInsideDrillDown) {
      return _buildBooksOrEmpty(
        context: context,
        books: displayBooks,
        callbacks: callbacks,
        highlightedBookId: highlightedBookId,
        matchedIdSet: matchedIdSet,
        emptyTitle: isInsideCollection
            ? 'Bộ sưu tập chưa có sách nào'
            : 'Không tìm thấy sách phù hợp',
        emptySubtitle: isInsideCollection
            ? 'Bấm "+ Thêm sách" ở góc phải trên để chọn sách đưa vào bộ sưu tập này.'
            : 'Thử thay đổi từ khóa tìm kiếm hoặc bộ lọc trạng thái.',
      );
    }

    switch (_filterMode) {
      case LibraryFilterMode.bookVault:
        return _buildDuplicateVaultView(
          context: context,
          allGroups: allDuplicateGroups,
          visibleGroups: visibleDuplicateGroups,
        );
      case LibraryFilterMode.books:
        return _buildBooksOrEmpty(
          context: context,
          books: displayBooks,
          callbacks: callbacks,
          highlightedBookId: highlightedBookId,
          matchedIdSet: matchedIdSet,
          emptyTitle: 'Thư viện đang trống',
          emptySubtitle:
              'Bấm nút "+" phía trên để nhập sách EPUB, PDF, TXT, MOBI, AZW3, FB2 hoặc truyện tranh CBZ/CBR.',
        );
      case LibraryFilterMode.authors:
        return _buildGroupedCategoryList(
          context: context,
          books: displayBooks,
          groupOf: (b) => b.author.trim().isEmpty ? 'Không rõ tác giả' : b.author.trim(),
          icon: Icons.person_rounded,
          emptyLabel: 'Chưa có tác giả nào',
        );
      case LibraryFilterMode.genres:
        return _buildGroupedCategoryList(
          context: context,
          books: displayBooks,
          groupOf: (b) => b.genre.trim().isEmpty ? 'Chưa phân loại' : b.genre.trim(),
          icon: Icons.category_rounded,
          emptyLabel: 'Chưa có thể loại nào',
        );
      case LibraryFilterMode.formats:
        return _buildGroupedCategoryList(
          context: context,
          books: displayBooks,
          groupOf: (b) => b.sourceType.toUpperCase(),
          icon: Icons.description_rounded,
          emptyLabel: 'Chưa có định dạng sách nào',
        );
      case LibraryFilterMode.audiobooks:
        return LibraryAudiobooksSection(
          controller: controller,
          searchQuery: _searchQuery,
        );
      case LibraryFilterMode.collections:
        return _buildCollectionsTab(context, controller, activeNormQuery);
    }
  }

  Widget _buildBooksOrEmpty({
    required BuildContext context,
    required List<LibraryBook> books,
    required LibraryBookCallbacks callbacks,
    required String? highlightedBookId,
    required Set<String> matchedIdSet,
    required String emptyTitle,
    required String emptySubtitle,
  }) {
    final cs = Theme.of(context).colorScheme;
    if (books.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 96),
        child: NeoPaperStackContainer(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.auto_stories_rounded,
                  size: 32, color: cs.onSurfaceVariant),
              const SizedBox(height: 10),
              Text(
                emptyTitle,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                emptySubtitle,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
              NeoPrimaryButton(
                text: '+ Nhập sách ngay',
                height: 38,
                onTap: () => widget.controller.pickAndImportBooks(),
              ),
            ],
          ),
        ),
      );
    }

    return LibraryBooksDisplaySwitch(
      viewMode: widget.controller.viewMode,
      books: books,
      isMultiSelectMode: _isMultiSelectMode,
      selectedBookIds: _selectedBookIds,
      callbacks: callbacks,
      highlightedBookId: highlightedBookId,
      matchedBookIds: matchedIdSet,
    );
  }

  Widget _buildGroupedCategoryList({
    required BuildContext context,
    required List<LibraryBook> books,
    required String Function(LibraryBook) groupOf,
    required IconData icon,
    required String emptyLabel,
  }) {
    final cs = Theme.of(context).colorScheme;
    final neo = context.neo;
    final map = <String, List<LibraryBook>>{};
    for (final b in books) {
      map.putIfAbsent(groupOf(b), () => []).add(b);
    }
    final entries = map.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 96),
        child: NeoPaperStackContainer(
          child: Center(
            child: Text(emptyLabel,
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 104),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (ctx, idx) {
        final entry = entries[idx];
        final sampleBook = entry.value.first;
        return NeoBrutalistPressBox(
          onTap: () => setState(() => _drillDownCategory = entry.key),
          cornerRadius: 14,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              LibraryBookCoverThumbnail(
                title: sampleBook.title,
                author: sampleBook.author,
                coverPath: sampleBook.coverPath,
                coverTemplateKey: sampleBook.coverTemplateKey,
                coverAccentArgb: sampleBook.coverAccentArgb,
                width: 38,
                height: 54,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, size: 14, color: neo.accentBlue),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            entry.key,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${entry.value.length} cuốn sách',
                      style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 20),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCollectionsTab(
    BuildContext context,
    LibraryController c,
    String normQuery,
  ) {
    final cs = Theme.of(context).colorScheme;
    final filteredCols = normQuery.isEmpty
        ? c.collections
        : c.collections
            .where((col) => normalizeVietnameseQuery(col.name).contains(normQuery))
            .toList();

    return Column(
      children: [
        NeoSurfacePillButton(
          text: '+ Tạo bộ sưu tập mới',
          height: 38,
          leadingIcon: const Icon(Icons.create_new_folder_rounded,
              size: 16, color: BookTifloColors.cobaltBlue),
          onTap: () => showCreateCollectionDialog(
            context: context,
            onConfirm: (name) => c.createCollection(name),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: filteredCols.isEmpty
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 96),
                  child: NeoPaperStackContainer(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.collections_bookmark_rounded,
                            size: 30, color: cs.onSurfaceVariant),
                        const SizedBox(height: 8),
                        const Text(
                          'Chưa có bộ sưu tập nào',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Nhóm các bộ truyện dài kỳ hoặc chủ đề yêu thích vào từng bộ sưu tập có màu sắc riêng.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 104),
                  itemCount: filteredCols.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final col = filteredCols[i];
                    final colBooks = c.books
                        .where((b) => col.bookIds.contains(b.id))
                        .toList();
                    final cardBg = col.colorArgb != null
                        ? Color(col.colorArgb!)
                        : context.neo.paperSurface;

                    return NeoBrutalistPressBox(
                      onTap: () => setState(() => _openedCollectionId = col.id),
                      cornerRadius: 14,
                      containerColor: cardBg,
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          if (colBooks.isNotEmpty)
                            LibraryBookCoverThumbnail(
                              title: colBooks.first.title,
                              author: colBooks.first.author,
                              coverPath: colBooks.first.coverPath,
                              coverTemplateKey: colBooks.first.coverTemplateKey,
                              coverAccentArgb: colBooks.first.coverAccentArgb,
                              width: 40,
                              height: 56,
                            )
                          else
                            Container(
                              width: 40,
                              height: 56,
                              decoration: BoxDecoration(
                                color: context.neo.secondaryPaper,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: context.neo.inkBorder, width: 1.2),
                              ),
                              child: const Icon(Icons.folder_rounded,
                                  color: BookTifloColors.cloudAccent),
                            ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  col.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${colBooks.length} cuốn sách',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.more_vert_rounded, size: 20),
                            onPressed: () => _showCollectionActionsSheet(context, col),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _showCollectionActionsSheet(BuildContext context, BookCollection col) {
    final c = widget.controller;
    showNeoFloatingDialog(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(col.name,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            ListTile(
              dense: true,
              leading: const Icon(Icons.library_add_rounded),
              title: const Text('Thêm / chọn sách trong bộ sưu tập'),
              onTap: () {
                Navigator.of(ctx).pop();
                showAddBooksToCollectionDialog(
                  context: context,
                  collection: col,
                  allBooks: c.books,
                  onSaveSelection: (ids) => c.setCollectionBooks(col.id, ids),
                );
              },
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.edit_rounded),
              title: const Text('Đổi tên bộ sưu tập'),
              onTap: () {
                Navigator.of(ctx).pop();
                showRenameCollectionDialog(
                  context: context,
                  currentName: col.name,
                  onConfirm: (name) => c.renameCollection(col.id, name),
                );
              },
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.palette_rounded),
              title: const Text('Đổi màu thẻ bộ sưu tập'),
              onTap: () {
                Navigator.of(ctx).pop();
                showCollectionColorPickerDialog(
                  context: context,
                  collection: col,
                  onSelectColor: (argb) => c.updateCollectionColor(col.id, argb),
                );
              },
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Đóng'),
                ),
                TwoTapDeletePillButton(
                  label: 'Xóa sưu tập',
                  onConfirmedDelete: () {
                    Navigator.of(ctx).pop();
                    c.deleteCollection(col.id);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // "KHO SÁCH" — MULTI-VERSION / DUPLICATE CLEANUP SCREEN
  // ---------------------------------------------------------------------------

  Widget _buildDuplicateVaultView({
    required BuildContext context,
    required List<DuplicateBookGroup> allGroups,
    required List<DuplicateBookGroup> visibleGroups,
  }) {
    final c = widget.controller;
    final cs = Theme.of(context).colorScheme;
    final hiddenCount = allGroups.length - visibleGroups.length;

    return Column(
      children: [
        if (hiddenCount > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: NeoSurfacePillButton(
              text: 'Hiện lại $hiddenCount nhóm đã ẩn',
              height: 34,
              onTap: () => setState(() => _dismissedDuplicateGroupKeys.clear()),
            ),
          ),
        if (_selectedDuplicateIds.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: NeoCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              backgroundColor: BookTifloColors.coralRedSoft,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Đã chọn ${_selectedDuplicateIds.length} bản trùng',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: BookTifloColors.coralRed,
                      ),
                    ),
                  ),
                  TwoTapDeletePillButton(
                    label: 'Xóa đã chọn',
                    onConfirmedDelete: () async {
                      await c.deleteBooks(Set<String>.from(_selectedDuplicateIds));
                      setState(() => _selectedDuplicateIds.clear());
                    },
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: visibleGroups.isEmpty
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 96),
                  child: NeoPaperStackContainer(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.verified_rounded,
                            size: 34, color: BookTifloColors.emeraldGreen),
                        const SizedBox(height: 10),
                        const Text(
                          'Thư viện hoàn toàn gọn gàng!',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Không tìm thấy cuốn sách nào có nhiều phiên bản trùng lặp.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 104),
                  itemCount: visibleGroups.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final group = visibleGroups[idx];
                    return NeoCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${group.displayTitle} (${group.books.length} bản)',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => setState(() {
                                  _dismissedDuplicateGroupKeys.add(group.groupKey);
                                  for (final b in group.books) {
                                    _selectedDuplicateIds.remove(b.id);
                                  }
                                }),
                                child: const Text('Giữ tất cả',
                                    style: TextStyle(fontSize: 11.5)),
                              ),
                            ],
                          ),
                          const Divider(height: 10),
                          ...group.books.map((b) {
                            final checked = _selectedDuplicateIds.contains(b.id);
                            return CheckboxListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              activeColor: BookTifloColors.coralRed,
                              value: checked,
                              title: Text(b.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12.5, fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                '${b.sourceType} • ${b.chapterCount} chương • ${formatBytesCompact(b.fileSizeBytes)} • ${b.progressPercent}%',
                                style: const TextStyle(fontSize: 11),
                              ),
                              onChanged: (_) => setState(() {
                                if (checked) {
                                  _selectedDuplicateIds.remove(b.id);
                                } else {
                                  _selectedDuplicateIds.add(b.id);
                                }
                              }),
                            );
                          }),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // REACTIVE OVERLAYS: IMPORT FLOW & PER-BOOK ACTIONS
  // ---------------------------------------------------------------------------

  Widget _buildImportFlowOverlay(BuildContext context, LibraryController c) {
    final st = c.importFlowState;
    return _NeoModalBackdrop(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: _buildImportStepBody(context, c, st),
      ),
    );
  }

  Widget _buildImportStepBody(
    BuildContext context,
    LibraryController c,
    LibraryImportFlowState st,
  ) {
    switch (st.step) {
      case ImportFlowStep.collectionNamePrompt:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Tên bộ sưu tập mới',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text(
              'Bạn đã chọn ${st.pendingItems.length} tệp sách. Đặt tên bộ sưu tập chứa các sách này:',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _importCollectionNameController,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Ví dụ: Tiên hiệp, Trinh thám…',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: NeoSurfacePillButton(
                    text: 'Hủy',
                    onTap: c.dismissImportFlow,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NeoPrimaryButton(
                    text: 'Tiếp tục',
                    onTap: () {
                      final name = _importCollectionNameController.text.trim();
                      if (name.isNotEmpty) {
                        _importCollectionNameController.clear();
                        c.confirmCollectionImportName(name);
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        );

      case ImportFlowStep.textBookScanChoice:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Nhập ${st.pendingItems.length} cuốn sách',
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            const Text(
              'Bạn có muốn chạy bộ lọc CleanBook (dọn link quảng cáo, chuẩn hóa khoảng trắng & dấu câu) ngay khi nhập không?',
              style: TextStyle(fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 14),
            NeoPrimaryButton(
              text: 'Quét làm sạch ngay (Khuyên dùng)',
              onTap: c.chooseScanCleanImport,
            ),
            const SizedBox(height: 8),
            NeoSurfacePillButton(
              text: 'Bỏ qua quét · Nhập nhanh',
              onTap: c.chooseSkipScanImport,
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: c.dismissImportFlow,
              child: const Text('Hủy'),
            ),
          ],
        );

      case ImportFlowStep.nonEpubFormatChoice:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Định dạng không phải EPUB',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            const Text(
              'Phát hiện tệp PDF / TXT / MOBI / AZW3 / FB2. Bạn muốn giữ định dạng gốc hay chuyển đổi sang EPUB chuẩn hóa?',
              style: TextStyle(fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 14),
            NeoPrimaryButton(
              text: 'Chuyển sang EPUB chuẩn hóa',
              onTap: c.chooseConvertToEpubImport,
            ),
            const SizedBox(height: 8),
            NeoSurfacePillButton(
              text: 'Giữ nguyên định dạng gốc',
              onTap: c.chooseKeepOriginalImport,
            ),
            TextButton(
              onPressed: c.dismissImportFlow,
              child: const Text('Hủy'),
            ),
          ],
        );

      case ImportFlowStep.importingProgress:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Đang nhập sách vào thư viện…',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: st.progress),
            const SizedBox(height: 10),
            Text(st.statusDetail, style: const TextStyle(fontSize: 12)),
          ],
        );

      case ImportFlowStep.completedSummary:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.check_circle_rounded,
                    color: BookTifloColors.emeraldGreen, size: 22),
                SizedBox(width: 8),
                Text('Nhập sách hoàn tất',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900)),
              ],
            ),
            const SizedBox(height: 8),
            Text(st.summaryMessage, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 14),
            if (st.importedBooks.length == 1) ...[
              NeoPrimaryButton(
                text: 'Mở đọc ngay',
                onTap: () {
                  final b = st.importedBooks.first;
                  c.dismissImportFlow();
                  _openBookReader(b);
                },
              ),
              const SizedBox(height: 8),
            ],
            NeoSurfacePillButton(
              text: 'Đóng',
              onTap: c.dismissImportFlow,
            ),
          ],
        );

      case ImportFlowStep.error:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Không thể nhập sách',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: BookTifloColors.coralRed)),
            const SizedBox(height: 8),
            Text(st.errorMessage, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 14),
            NeoPrimaryButton(text: 'Đóng', onTap: c.dismissImportFlow),
          ],
        );

      case ImportFlowStep.idle:
        return const SizedBox.shrink();
    }
  }

  Widget _buildBookActionOverlay(BuildContext context, LibraryController c) {
    final st = c.bookActionState;
    return _NeoModalBackdrop(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: _buildBookActionBody(context, c, st),
      ),
    );
  }

  Widget _buildBookActionBody(
    BuildContext context,
    LibraryController c,
    LibraryBookActionState st,
  ) {
    switch (st.step) {
      case BookActionStep.translateModeChoice:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Dịch toàn bộ "${st.book?.title ?? ""}"',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            const Text(
              'Chọn chế độ hiển thị bản dịch khi đọc sách:',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            NeoPrimaryButton(
              text: 'Dịch song ngữ (Gốc + Việt)',
              onTap: () => c.startPreTranslateBook(
                st.book!,
                ReaderTranslationMode.bilingual,
              ),
            ),
            const SizedBox(height: 8),
            NeoSurfacePillButton(
              text: 'Dịch đè toàn văn tiếng Việt',
              onTap: () => c.startPreTranslateBook(
                st.book!,
                ReaderTranslationMode.replace,
              ),
            ),
            TextButton(onPressed: c.dismissBookAction, child: const Text('Hủy')),
          ],
        );

      case BookActionStep.translating:
      case BookActionStep.cleaning:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              st.step == BookActionStep.cleaning
                  ? 'Đang làm sạch CleanBook…'
                  : 'Đang chuẩn bị bản dịch…',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: st.progress),
            const SizedBox(height: 10),
            Text(st.statusDetail, style: const TextStyle(fontSize: 12)),
          ],
        );

      case BookActionStep.translateCompleted:
      case BookActionStep.cleanCompleted:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.check_circle_rounded,
                    color: BookTifloColors.emeraldGreen, size: 22),
                SizedBox(width: 8),
                Text('Hoàn tất xử lý',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
              ],
            ),
            const SizedBox(height: 8),
            Text(st.summary, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 14),
            if (st.book != null) ...[
              NeoPrimaryButton(
                text: 'Mở đọc sách',
                onTap: () {
                  final b = st.book!;
                  c.dismissBookAction();
                  _openBookReader(b);
                },
              ),
              const SizedBox(height: 8),
            ],
            NeoSurfacePillButton(text: 'Đóng', onTap: c.dismissBookAction),
          ],
        );

      case BookActionStep.error:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Không thể thực hiện',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: BookTifloColors.coralRed)),
            const SizedBox(height: 8),
            Text(st.errorMessage, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 14),
            NeoPrimaryButton(text: 'Đóng', onTap: c.dismissBookAction),
          ],
        );

      case BookActionStep.idle:
        return const SizedBox.shrink();
    }
  }
}

class _QuickPillIconBtn extends StatelessWidget {
  const _QuickPillIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.iconColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 30,
          height: 28,
          decoration: active
              ? BoxDecoration(
                  color: BookTifloColors.amberGold,
                  borderRadius: BorderRadius.circular(999),
                )
              : null,
          child: Icon(
            icon,
            size: 18,
            color: active
                ? BookTifloColors.neoInkLight
                : (iconColor ?? Theme.of(context).colorScheme.onSurface),
          ),
        ),
      ),
    );
  }
}

class _SegmentedFilterCapsule extends StatelessWidget {
  const _SegmentedFilterCapsule({
    required this.modes,
    required this.selected,
    required this.onSelect,
  });

  final List<LibraryFilterMode> modes;
  final LibraryFilterMode selected;
  final ValueChanged<LibraryFilterMode> onSelect;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final selectedIndex = modes.indexOf(selected);

    return Container(
      height: 35,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: neo.paperSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: neo.inkBorder, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: neo.hardShadow,
            offset: const Offset(2, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segWidth = constraints.maxWidth / modes.length;
          return Stack(
            children: [
              if (selectedIndex >= 0)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutBack,
                  left: segWidth * selectedIndex,
                  top: 0,
                  bottom: 0,
                  width: segWidth,
                  child: const NeoLiquidGlassDropletPill(
                    borderWidth: 1.1,
                    shadowOffset: 1.0,
                  ),
                ),
              Row(
                children: modes.map((mode) {
                  final active = mode == selected;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(mode),
                      child: Center(
                        child: Text(
                          mode.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.2,
                            fontWeight: active ? FontWeight.w900 : FontWeight.w600,
                            color: active
                                ? (neo.isDark
                                    ? Colors.white
                                    : BookTifloColors.neoInkLight)
                                : Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _NeoModalBackdrop extends StatelessWidget {
  const _NeoModalBackdrop({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.45),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: neo.paperSurface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: neo.inkBorder, width: 1.8),
                boxShadow: [
                  BoxShadow(
                    color: neo.hardShadow,
                    offset: const Offset(4, 4),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
