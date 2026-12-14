import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../ui/widgets/neo_components.dart';
import '../models/library_models.dart';
import 'library_book_cover.dart';

/// Callbacks shared across all 5 Library book display view modes.
class LibraryBookCallbacks {
  const LibraryBookCallbacks({
    required this.onOpenBook,
    required this.onToggleSelect,
    required this.onEditBook,
    required this.onPreTranslateBook,
    required this.onCleanBook,
    required this.onAddToCollection,
    required this.onExportBook,
    required this.onDeleteBook,
    this.deleteLabel = 'Xóa khỏi thư viện',
  });

  final ValueChanged<LibraryBook> onOpenBook;
  final ValueChanged<String> onToggleSelect;
  final ValueChanged<LibraryBook> onEditBook;
  final ValueChanged<LibraryBook> onPreTranslateBook;
  final ValueChanged<LibraryBook> onCleanBook;
  final ValueChanged<LibraryBook> onAddToCollection;
  final ValueChanged<LibraryBook> onExportBook;
  final ValueChanged<String> onDeleteBook;
  final String deleteLabel;
}

/// Switches cleanly between all 5 display layouts:
/// 1. Danh sách (List)
/// 2. Bìa sách (3 cột)
/// 3. Bìa lớn (2 cột)
/// 4. Kệ sách 3D (Bookshelf 3D Carousel)
/// 5. Thẻ bài (Card Deck)
class LibraryBooksDisplaySwitch extends StatelessWidget {
  const LibraryBooksDisplaySwitch({
    super.key,
    required this.viewMode,
    required this.books,
    required this.isMultiSelectMode,
    required this.selectedBookIds,
    required this.callbacks,
    this.highlightedBookId,
    this.matchedBookIds = const {},
  });

  final LibraryViewMode viewMode;
  final List<LibraryBook> books;
  final bool isMultiSelectMode;
  final Set<String> selectedBookIds;
  final LibraryBookCallbacks callbacks;
  final String? highlightedBookId;
  final Set<String> matchedBookIds;

  @override
  Widget build(BuildContext context) {
    switch (viewMode) {
      case LibraryViewMode.list:
        return _LibraryListView(
          books: books,
          isMultiSelectMode: isMultiSelectMode,
          selectedBookIds: selectedBookIds,
          callbacks: callbacks,
        );
      case LibraryViewMode.grid3Col:
        return _LibraryCoverGridView(
          columns: 3,
          books: books,
          isMultiSelectMode: isMultiSelectMode,
          selectedBookIds: selectedBookIds,
          callbacks: callbacks,
          highlightedBookId: highlightedBookId,
          matchedBookIds: matchedBookIds,
        );
      case LibraryViewMode.grid2Col:
        return _LibraryCoverGridView(
          columns: 2,
          books: books,
          isMultiSelectMode: isMultiSelectMode,
          selectedBookIds: selectedBookIds,
          callbacks: callbacks,
          highlightedBookId: highlightedBookId,
          matchedBookIds: matchedBookIds,
        );
      case LibraryViewMode.bookshelf3D:
        return _LibraryBookshelf3DView(
          books: books,
          isMultiSelectMode: isMultiSelectMode,
          selectedBookIds: selectedBookIds,
          callbacks: callbacks,
          highlightedBookId: highlightedBookId,
        );
      case LibraryViewMode.cardDeck:
        return _LibraryCardDeckView(
          books: books,
          isMultiSelectMode: isMultiSelectMode,
          selectedBookIds: selectedBookIds,
          callbacks: callbacks,
          highlightedBookId: highlightedBookId,
        );
    }
  }
}

void _showBookActionSheet(
  BuildContext context,
  LibraryBook book,
  LibraryBookCallbacks callbacks,
) {
  final neo = context.neo;
  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              LibraryBookCoverThumbnail(
                title: book.title,
                author: book.author,
                coverPath: book.coverPath,
                coverTemplateKey: book.coverTemplateKey,
                coverAccentArgb: book.coverAccentArgb,
                width: 40,
                height: 56,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${book.author} • ${book.sourceType} • ${book.chapterCount} chương',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: neo.inkBorder.withValues(alpha: 0.16)),
          _MenuSheetTile(
            icon: Icons.edit_rounded,
            label: 'Sửa thông tin & bìa sách',
            color: neo.accentBlue,
            onTap: () {
              Navigator.of(ctx).pop();
              callbacks.onEditBook(book);
            },
          ),
          _MenuSheetTile(
            icon: Icons.translate_rounded,
            label: 'Dịch toàn bộ sách',
            color: BookTifloColors.emeraldGreen,
            onTap: () {
              Navigator.of(ctx).pop();
              callbacks.onPreTranslateBook(book);
            },
          ),
          _MenuSheetTile(
            icon: Icons.auto_fix_high_rounded,
            label: 'Làm sạch tại chỗ (CleanBook)',
            color: BookTifloColors.cloudAccent,
            onTap: () {
              Navigator.of(ctx).pop();
              callbacks.onCleanBook(book);
            },
          ),
          _MenuSheetTile(
            icon: Icons.collections_bookmark_rounded,
            label: 'Thêm vào bộ sưu tập',
            color: BookTifloColors.cobaltBlue,
            onTap: () {
              Navigator.of(ctx).pop();
              callbacks.onAddToCollection(book);
            },
          ),
          _MenuSheetTile(
            icon: Icons.share_rounded,
            label: 'Xuất / Chia sẻ sách',
            color: Theme.of(ctx).colorScheme.onSurface,
            onTap: () {
              Navigator.of(ctx).pop();
              callbacks.onExportBook(book);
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
                label: callbacks.deleteLabel,
                armedLabel: 'Bấm lại để xóa',
                onConfirmedDelete: () {
                  Navigator.of(ctx).pop();
                  callbacks.onDeleteBook(book.id);
                },
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _MenuSheetTile extends StatelessWidget {
  const _MenuSheetTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 18),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 1. LIST VIEW ("Danh sách")
// -----------------------------------------------------------------------------

class _LibraryListView extends StatelessWidget {
  const _LibraryListView({
    required this.books,
    required this.isMultiSelectMode,
    required this.selectedBookIds,
    required this.callbacks,
  });

  final List<LibraryBook> books;
  final bool isMultiSelectMode;
  final Set<String> selectedBookIds;
  final LibraryBookCallbacks callbacks;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;

    return ListView.separated(
      padding: const EdgeInsets.only(top: 2, bottom: 104),
      itemCount: books.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final book = books[index];
        final isSelected = selectedBookIds.contains(book.id);
        final pct = book.progressPercent;

        return NeoBrutalistPressBox(
          onTap: () {
            if (isMultiSelectMode) {
              callbacks.onToggleSelect(book.id);
            } else {
              callbacks.onOpenBook(book);
            }
          },
          cornerRadius: 14,
          shadowOffset: 3,
          pressDepth: 2,
          containerColor: isSelected
              ? BookTifloColors.amberGoldSoft
              : neo.paperSurface,
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              if (isMultiSelectMode) ...[
                Checkbox(
                  value: isSelected,
                  activeColor: BookTifloColors.coralRed,
                  onChanged: (_) => callbacks.onToggleSelect(book.id),
                ),
              ],
              Stack(
                clipBehavior: Clip.none,
                children: [
                  LibraryBookCoverThumbnail(
                    title: book.title,
                    author: book.author,
                    coverPath: book.coverPath,
                    coverTemplateKey: book.coverTemplateKey,
                    coverAccentArgb: book.coverAccentArgb,
                    width: 48,
                    height: 68,
                  ),
                  if (pct >= 100)
                    const Positioned(
                      right: -2,
                      top: -4,
                      child: BookCompletedCheckBadge(size: 17),
                    ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      book.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: neo.secondaryPaper,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: neo.inkBorder, width: 1),
                          ),
                          child: Text(
                            book.sourceType,
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${book.chapterCount} chương • $pct%',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        if (book.genre.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '• ${book.genre}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: neo.accentBlue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: pct / 100.0,
                        minHeight: 4,
                        backgroundColor: neo.secondaryPaper,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          pct >= 100
                              ? BookTifloColors.emeraldGreen
                              : neo.accentBlue,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.more_vert_rounded, size: 20),
                onPressed: () => _showBookActionSheet(context, book, callbacks),
              ),
            ],
          ),
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// 2 & 3. COVER GRID VIEWS ("Bìa sách 3 cột" & "Bìa lớn 2 cột")
// -----------------------------------------------------------------------------

class _LibraryCoverGridView extends StatelessWidget {
  const _LibraryCoverGridView({
    required this.columns,
    required this.books,
    required this.isMultiSelectMode,
    required this.selectedBookIds,
    required this.callbacks,
    this.highlightedBookId,
    this.matchedBookIds = const {},
  });

  final int columns;
  final List<LibraryBook> books;
  final bool isMultiSelectMode;
  final Set<String> selectedBookIds;
  final LibraryBookCallbacks callbacks;
  final String? highlightedBookId;
  final Set<String> matchedBookIds;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;

    return GridView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 104),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: columns == 2 ? 12 : 9,
        mainAxisSpacing: columns == 2 ? 14 : 12,
        childAspectRatio: columns == 2 ? 0.57 : 0.54,
      ),
      itemCount: books.length,
      itemBuilder: (context, index) {
        final book = books[index];
        final isSelected = selectedBookIds.contains(book.id);
        final isHighlighted = highlightedBookId == book.id;
        final isMatched = matchedBookIds.contains(book.id);
        final pct = book.progressPercent;

        return GestureDetector(
          onTap: () {
            if (isMultiSelectMode) {
              callbacks.onToggleSelect(book.id);
            } else {
              callbacks.onOpenBook(book);
            }
          },
          onLongPress: () => _showBookActionSheet(context, book, callbacks),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: isHighlighted
                  ? BookTifloColors.amberGoldSoft
                  : (isSelected ? BookTifloColors.coralRedSoft : neo.paperSurface),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: isHighlighted
                    ? BookTifloColors.amberGold
                    : (isMatched ? neo.accentBlue : neo.inkBorder),
                width: isHighlighted ? 2.4 : 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: neo.hardShadow,
                  offset: const Offset(2.5, 2.5),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      LayoutBuilder(
                        builder: (_, c) => LibraryBookCoverThumbnail(
                          title: book.title,
                          author: book.author,
                          coverPath: book.coverPath,
                          coverTemplateKey: book.coverTemplateKey,
                          coverAccentArgb: book.coverAccentArgb,
                          width: c.maxWidth,
                          height: c.maxHeight,
                          showFullTypography: columns == 2,
                        ),
                      ),
                      if (pct >= 100)
                        const Positioned(
                          top: 4,
                          right: 4,
                          child: BookCompletedCheckBadge(size: 18),
                        ),
                      if (isMultiSelectMode)
                        Positioned(
                          top: 4,
                          left: 4,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? BookTifloColors.coralRed
                                  : Colors.white.withValues(alpha: 0.9),
                              shape: BoxShape.circle,
                              border: Border.all(color: neo.inkBorder, width: 1.4),
                            ),
                            child: isSelected
                                ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                                : null,
                          ),
                        ),
                      Positioned(
                        right: 2,
                        bottom: 4,
                        child: GestureDetector(
                          onTap: () => _showBookActionSheet(context, book, callbacks),
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: neo.paperSurface.withValues(alpha: 0.92),
                              shape: BoxShape.circle,
                              border: Border.all(color: neo.inkBorder, width: 1.2),
                            ),
                            child: const Icon(Icons.more_vert_rounded, size: 14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: columns == 2 ? 12 : 10.5,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$pct% • ${book.sourceType}',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// 4. 3D BOOKSHELF CAROUSEL ("Kệ sách 3D")
// -----------------------------------------------------------------------------

class _LibraryBookshelf3DView extends StatefulWidget {
  const _LibraryBookshelf3DView({
    required this.books,
    required this.isMultiSelectMode,
    required this.selectedBookIds,
    required this.callbacks,
    this.highlightedBookId,
  });

  final List<LibraryBook> books;
  final bool isMultiSelectMode;
  final Set<String> selectedBookIds;
  final LibraryBookCallbacks callbacks;
  final String? highlightedBookId;

  @override
  State<_LibraryBookshelf3DView> createState() => _LibraryBookshelf3DViewState();
}

class _LibraryBookshelf3DViewState extends State<_LibraryBookshelf3DView> {
  late final PageController _pageController;
  double _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: 0.58)
      ..addListener(() {
        if (mounted) {
          setState(() => _currentPage = _pageController.page ?? 0);
        }
      });
  }

  @override
  void didUpdateWidget(covariant _LibraryBookshelf3DView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.highlightedBookId != null &&
        widget.highlightedBookId != oldWidget.highlightedBookId) {
      final idx = widget.books.indexWhere((b) => b.id == widget.highlightedBookId);
      if (idx >= 0 && _pageController.hasClients) {
        _pageController.animateToPage(
          idx,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;
    final activeIdx = _currentPage.round().clamp(0, widget.books.length - 1);
    final activeBook = widget.books[activeIdx];

    return Padding(
      padding: const EdgeInsets.only(bottom: 92),
      child: Column(
        children: [
          // Warm shelf ambient lamp arch
          Container(
            height: 22,
            width: 140,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.topCenter,
                radius: 1.1,
                colors: [
                  BookTifloColors.amberGold.withValues(alpha: 0.45),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: widget.books.length,
              itemBuilder: (context, index) {
                final book = widget.books[index];
                final delta = index - _currentPage;
                final absDelta = delta.abs().clamp(0.0, 1.0);
                final scale = 1.0 - absDelta * 0.16;
                final angleY = (delta.clamp(-1.0, 1.0)) * 0.28;

                return Center(
                  child: GestureDetector(
                    onTap: () {
                      if (widget.isMultiSelectMode) {
                        widget.callbacks.onToggleSelect(book.id);
                      } else {
                        widget.callbacks.onOpenBook(book);
                      }
                    },
                    onLongPress: () =>
                        _showBookActionSheet(context, book, widget.callbacks),
                    child: Transform.scale(
                      scale: scale,
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0014)
                          ..rotateY(angleY),
                        child: SizedBox(
                        width: 176,
                        height: 258,
                        child: LibraryBookCoverThumbnail(
                          title: book.title,
                          author: book.author,
                          coverPath: book.coverPath,
                          coverTemplateKey: book.coverTemplateKey,
                          coverAccentArgb: book.coverAccentArgb,
                          width: 176,
                          height: 258,
                          cornerRadius: 12,
                          showFullTypography: true,
                        ),
                      ),
                    ),
                  ),
                ),
              );
              },
            ),
          ),
          // 3D Wooden Bookshelf Plank
          Container(
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: neo.isDark
                    ? const [Color(0xFF4A3728), Color(0xFF2B1F16)]
                    : const [Color(0xFFD7B284), Color(0xFFA97E4D)],
              ),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: neo.inkBorder, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: neo.hardShadow,
                  offset: const Offset(0, 3),
                  blurRadius: 0,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Active Book Details Card
          NeoCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        activeBook.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${activeBook.author} • ${activeBook.progressPercent}% • ${activeBook.chapterCount} chương',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.more_vert_rounded, size: 20),
                  onPressed: () =>
                      _showBookActionSheet(context, activeBook, widget.callbacks),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 5. STACKED CARD DECK VIEW ("Thẻ bài")
// -----------------------------------------------------------------------------

class _LibraryCardDeckView extends StatefulWidget {
  const _LibraryCardDeckView({
    required this.books,
    required this.isMultiSelectMode,
    required this.selectedBookIds,
    required this.callbacks,
    this.highlightedBookId,
  });

  final List<LibraryBook> books;
  final bool isMultiSelectMode;
  final Set<String> selectedBookIds;
  final LibraryBookCallbacks callbacks;
  final String? highlightedBookId;

  @override
  State<_LibraryCardDeckView> createState() => _LibraryCardDeckViewState();
}

class _LibraryCardDeckViewState extends State<_LibraryCardDeckView> {
  int _topIndex = 0;

  @override
  void didUpdateWidget(covariant _LibraryCardDeckView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.highlightedBookId != null &&
        widget.highlightedBookId != oldWidget.highlightedBookId) {
      final idx = widget.books.indexWhere((b) => b.id == widget.highlightedBookId);
      if (idx >= 0) setState(() => _topIndex = idx);
    }
    if (_topIndex >= widget.books.length) {
      _topIndex = math.max(0, widget.books.length - 1);
    }
  }

  void _step(int delta) {
    if (widget.books.isEmpty) return;
    setState(() {
      _topIndex = (_topIndex + delta + widget.books.length) % widget.books.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;
    final visibleCount = math.min(3, widget.books.length);

    return Padding(
      padding: const EdgeInsets.only(bottom: 96),
      child: Column(
        children: [
          Expanded(
            child: GestureDetector(
              onHorizontalDragEnd: (details) {
                final v = details.primaryVelocity ?? 0;
                if (v < -120) _step(1);
                if (v > 120) _step(-1);
              },
              child: Center(
                child: Stack(
                  alignment: Alignment.center,
                  children: List.generate(visibleCount, (stackPos) {
                    final depth = visibleCount - 1 - stackPos;
                    final bookIndex = (_topIndex + depth) % widget.books.length;
                    final book = widget.books[bookIndex];
                    final offsetY = depth * 12.0;
                    final scale = 1.0 - depth * 0.05;

                    return Transform.translate(
                      offset: Offset(0, offsetY),
                      child: Transform.scale(
                        scale: scale,
                        child: GestureDetector(
                          onTap: depth == 0
                              ? () {
                                  if (widget.isMultiSelectMode) {
                                    widget.callbacks.onToggleSelect(book.id);
                                  } else {
                                    widget.callbacks.onOpenBook(book);
                                  }
                                }
                              : null,
                          child: Container(
                            width: 270,
                            height: 360,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: neo.paperSurface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: neo.inkBorder, width: 1.8),
                              boxShadow: [
                                BoxShadow(
                                  color: neo.hardShadow,
                                  offset: const Offset(4, 4),
                                  blurRadius: 0,
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                Expanded(
                                  child: LibraryBookCoverThumbnail(
                                    title: book.title,
                                    author: book.author,
                                    coverPath: book.coverPath,
                                    coverTemplateKey: book.coverTemplateKey,
                                    coverAccentArgb: book.coverAccentArgb,
                                    width: 195,
                                    height: 255,
                                    cornerRadius: 12,
                                    showFullTypography: true,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  book.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${book.author} • ${book.progressPercent}%',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              NeoCircleIconButton(
                onTap: () => _step(-1),
                size: 38,
                child: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              const SizedBox(width: 16),
              Text(
                '${_topIndex + 1} / ${widget.books.length}',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
              const SizedBox(width: 16),
              NeoCircleIconButton(
                onTap: () => _step(1),
                size: 38,
                child: const Icon(Icons.chevron_right_rounded, size: 20),
              ),
              const SizedBox(width: 12),
              NeoCircleIconButton(
                onTap: () => _showBookActionSheet(
                  context,
                  widget.books[_topIndex],
                  widget.callbacks,
                ),
                size: 38,
                child: const Icon(Icons.more_vert_rounded, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
