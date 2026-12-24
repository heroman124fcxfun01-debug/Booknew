import '../../../core/widgets/liquid_glass.dart';
import '../../../core/widgets/neo_controls.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../models/library_models.dart';
import 'library_book_cover.dart';
import 'library_shelf3d.dart';
import 'library_tiered_shelf.dart';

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
    this.menuItems,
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

  /// Menu riêng thay cho menu sách mặc định (dùng cho Tủ truyện).
  final List<NeoMenuItem> Function(LibraryBook book)? menuItems;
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
        return ValueListenableBuilder<int>(
          valueListenable: libraryGridColumns,
          builder: (context, columns, _) => _LibraryCoverGridView(
            columns: columns,
            books: books,
            isMultiSelectMode: isMultiSelectMode,
            selectedBookIds: selectedBookIds,
            callbacks: callbacks,
            highlightedBookId: highlightedBookId,
            matchedBookIds: matchedBookIds,
          ),
        );
      case LibraryViewMode.bookshelf3D:
        return LibraryShelf3D(
          books: books,
          selectedBookIds: selectedBookIds,
          highlightedBookId: highlightedBookId,
          onTapBook: (b) => isMultiSelectMode
              ? callbacks.onToggleSelect(b.id)
              : callbacks.onOpenBook(b),
          onMenu: (b) => _showBookActionSheet(context, b, callbacks),
        );
      case LibraryViewMode.tieredShelf:
        return LibraryTieredShelf(
          books: books,
          selectedBookIds: selectedBookIds,
          highlightedBookId: highlightedBookId,
          onTapBook: (b) => isMultiSelectMode
              ? callbacks.onToggleSelect(b.id)
              : callbacks.onOpenBook(b),
          onMenu: (b) => _showBookActionSheet(context, b, callbacks),
        );
      case LibraryViewMode.cardDeck:
        return LibraryCardDeck3D(
          books: books,
          selectedBookIds: selectedBookIds,
          highlightedBookId: highlightedBookId,
          onTapBook: (b) => isMultiSelectMode
              ? callbacks.onToggleSelect(b.id)
              : callbacks.onOpenBook(b),
          onMenu: (b) => _showBookActionSheet(context, b, callbacks),
        );
    }
  }
}

/// Menu thao tác của một cuốn (dùng lại ở trang giới thiệu sách).
void showLibraryBookActionSheet(BuildContext context, LibraryBook book,
        LibraryBookCallbacks callbacks) =>
    _showBookActionSheet(context, book, callbacks);

void _showBookActionSheet(
  BuildContext context,
  LibraryBook book,
  LibraryBookCallbacks callbacks,
) {
  final custom = callbacks.menuItems;
  if (custom != null) {
    showNeoMenu(context, custom(book));
    return;
  }
  showNeoMenu(context, [
    NeoMenuItem('Đọc sách', Icons.menu_book_rounded,
        () => callbacks.onOpenBook(book),
        color: BooknewColors.cobaltBlue),
    NeoMenuItem('Sửa', Icons.edit_rounded, () => callbacks.onEditBook(book),
        color: BooknewColors.cobaltBlue),
    NeoMenuItem('Dịch sách', Icons.translate_rounded,
        () => callbacks.onPreTranslateBook(book),
        color: BooknewColors.cobaltBlue),
    NeoMenuItem('Làm sạch', Icons.auto_fix_high_rounded,
        () => callbacks.onCleanBook(book),
        color: BooknewColors.amberGold),
    NeoMenuItem('Xuất sách (EPUB) / Chia sẻ', Icons.share_rounded,
        () => callbacks.onExportBook(book),
        color: BooknewColors.emeraldGreen),
    NeoMenuItem('Thêm vào bộ sưu tập', Icons.collections_bookmark_rounded,
        () => callbacks.onAddToCollection(book),
        color: BooknewColors.cobaltBlue),
    NeoMenuItem(callbacks.deleteLabel, Icons.delete_outline_rounded, () {
      showNeoMenu(context, [
        NeoMenuItem('Xác nhận: ${callbacks.deleteLabel}',
            Icons.delete_forever_rounded,
            () => callbacks.onDeleteBook(book.id),
            color: BooknewColors.coralRed, tintText: true),
        NeoMenuItem('Hủy', Icons.close_rounded, () {}),
      ]);
    }, color: BooknewColors.coralRed, tintText: true),
  ]);
}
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
              ? BooknewColors.amberGoldSoft
              : neo.paperSurface,
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              if (isMultiSelectMode) ...[
                Checkbox(
                  value: isSelected,
                  activeColor: BooknewColors.coralRed,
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
                          decoration: BoxDecoration(boxShadow: neoDrop(context),
                            color: neo.secondaryPaper,
                            borderRadius: BorderRadius.circular(neo.r(999)),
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
                      borderRadius: BorderRadius.circular(context.neo.r(999)),
                      child: LinearProgressIndicator(
                        value: pct / 100.0,
                        minHeight: 4,
                        // Thanh tiến độ: đỏ trên nền vàng nhạt.
                        backgroundColor: const Color(0xFFFFF1B8),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFFD32F2F)),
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
            decoration: (isHighlighted || isSelected || isMatched)
                ? BoxDecoration(
              color: isHighlighted
                  ? BooknewColors.amberGoldSoft
                  : (isSelected ? BooknewColors.coralRedSoft : neo.paperSurface),
              borderRadius: BorderRadius.circular(neo.r(13)),
              border: Border.all(
                color: isHighlighted
                    ? BooknewColors.amberGold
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
            )
                : neoBoxDecoration(context, radius: 13, borderWidth: 1.5, shadowOffset: 2.5),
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
                            decoration: BoxDecoration(boxShadow: neoDrop(context),
                              color: isSelected
                                  ? BooknewColors.coralRed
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
                            decoration: BoxDecoration(boxShadow: neoDrop(context),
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
                    fontSize: columns == 2 ? 12 : (columns >= 5 ? 9 : 10.5),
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
