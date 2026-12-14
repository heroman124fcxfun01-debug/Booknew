import 'package:flutter/material.dart';

/// A single rendered paragraph slice on a paginated reader screen.
/// Preserves exact `paragraphIndex` and `charOffset` so TTS word highlighting,
/// bookmarks, and notes map cleanly across page boundaries.
class ReaderPageSlice {
  const ReaderPageSlice({
    required this.paragraphIndex,
    required this.charOffset,
    required this.text,
    this.isChapterTitle = false,
    this.isContinuation = false,
  });

  final int paragraphIndex;
  final int charOffset;
  final String text;
  final bool isChapterTitle;
  final bool isContinuation;
}

class ReaderPageData {
  const ReaderPageData({
    required this.pageIndex,
    required this.slices,
  });

  final int pageIndex;
  final List<ReaderPageSlice> slices;

  int get firstParagraphIndex {
    for (final s in slices) {
      if (!s.isChapterTitle) return s.paragraphIndex;
    }
    return 0;
  }
}

/// Accurate `TextPainter`-based Line Paginator ported from `ReaderLinePaginator.kt`.
/// Measures each paragraph line-by-line against the real viewport dimensions so
/// text never overflows or clips on any font size, line height, or margin combo.
class ReaderLinePaginator {
  static List<ReaderPageData> paginateChapter({
    required String chapterTitle,
    required List<String> paragraphs,
    required double maxWidth,
    required double maxHeight,
    required TextStyle bodyStyle,
    required TextStyle titleStyle,
    required double paragraphSpacing,
    required bool firstLineIndent,
  }) {
    if (maxWidth <= 40 || maxHeight <= 60) {
      return [
        ReaderPageData(
          pageIndex: 0,
          slices: [
            ReaderPageSlice(
              paragraphIndex: -1,
              charOffset: 0,
              text: chapterTitle,
              isChapterTitle: true,
            ),
            ...paragraphs.asMap().entries.map((e) => ReaderPageSlice(
                  paragraphIndex: e.key,
                  charOffset: 0,
                  text: e.value,
                )),
          ],
        ),
      ];
    }

    final pages = <ReaderPageData>[];
    var currentSlices = <ReaderPageSlice>[];
    double usedHeight = 0;

    void flushPage() {
      if (currentSlices.isNotEmpty) {
        pages.add(ReaderPageData(
          pageIndex: pages.length,
          slices: currentSlices,
        ));
        currentSlices = <ReaderPageSlice>[];
        usedHeight = 0;
      }
    }

    // 1. Measure Chapter Title
    if (chapterTitle.trim().isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(text: chapterTitle.trim(), style: titleStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);
      currentSlices.add(ReaderPageSlice(
        paragraphIndex: -1,
        charOffset: 0,
        text: chapterTitle.trim(),
        isChapterTitle: true,
      ));
      usedHeight += tp.height + paragraphSpacing * 1.4;
      tp.dispose();
    }

    // 2. Measure & Split Paragraphs across pages cleanly by line metrics
    for (var pIdx = 0; pIdx < paragraphs.length; pIdx++) {
      final raw = paragraphs[pIdx].trim();
      if (raw.isEmpty) continue;

      final prefix = firstLineIndent ? '　　' : '';
      final fullText = '$prefix$raw';
      // Đổi từ vị trí trong chữ hiển thị sang vị trí trong đoạn gốc (để bôi chữ).
      final shift = paragraphs[pIdx].length -
          paragraphs[pIdx].trimLeft().length -
          prefix.length;

      final tp = TextPainter(
        text: TextSpan(text: fullText, style: bodyStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);

      final lineMetrics = tp.computeLineMetrics();
      if (lineMetrics.isEmpty) {
        tp.dispose();
        continue;
      }

      // Fast path: whole paragraph fits on current page
      if (usedHeight + tp.height <= maxHeight) {
        currentSlices.add(ReaderPageSlice(
          paragraphIndex: pIdx,
          charOffset: shift,
          text: fullText,
        ));
        usedHeight += tp.height + paragraphSpacing;
        tp.dispose();
        continue;
      }

      // Otherwise split paragraph cleanly across line boundaries
      int lineStart = 0;
      int sliceStartChar = 0;
      bool isCont = false;

      while (lineStart < lineMetrics.length) {
        double available = maxHeight - usedHeight;
        final singleLineHeight = lineMetrics[lineStart].height;

        if (available < singleLineHeight) {
          flushPage();
          available = maxHeight;
        }

        double blockHeight = 0;
        int lineEnd = lineStart;
        while (lineEnd < lineMetrics.length) {
          final h = lineMetrics[lineEnd].height;
          if (blockHeight + h > available && lineEnd > lineStart) break;
          blockHeight += h;
          lineEnd++;
        }

        // Determine character end offset for the last line that fits
        int sliceEndChar;
        if (lineEnd >= lineMetrics.length) {
          sliceEndChar = fullText.length;
        } else {
          final nextLineY = lineMetrics[lineEnd].baseline -
              lineMetrics[lineEnd].ascent +
              1.0;
          final pos = tp.getPositionForOffset(Offset(0, nextLineY));
          sliceEndChar = pos.offset.clamp(sliceStartChar + 1, fullText.length);
          // Avoid splitting inside a word if whitespace exists nearby
          if (sliceEndChar < fullText.length &&
              fullText[sliceEndChar] != ' ' &&
              fullText[sliceEndChar - 1] != ' ') {
            final lastSpace =
                fullText.lastIndexOf(' ', sliceEndChar - 1);
            if (lastSpace > sliceStartChar + 8) {
              sliceEndChar = lastSpace + 1;
            }
          }
        }

        final piece = fullText.substring(sliceStartChar, sliceEndChar).trimRight();
        if (piece.isNotEmpty) {
          currentSlices.add(ReaderPageSlice(
            paragraphIndex: pIdx,
            charOffset: sliceStartChar + shift,
            text: piece,
            isContinuation: isCont,
          ));
          usedHeight += blockHeight;
        }

        sliceStartChar = sliceEndChar;
        while (sliceStartChar < fullText.length &&
            fullText[sliceStartChar] == ' ') {
          sliceStartChar++;
        }
        lineStart = lineEnd;
        isCont = true;

        if (lineStart < lineMetrics.length) {
          flushPage();
        } else {
          usedHeight += paragraphSpacing;
        }
      }

      tp.dispose();
    }

    flushPage();
    if (pages.isEmpty) {
      pages.add(ReaderPageData(
        pageIndex: 0,
        slices: [
          ReaderPageSlice(
            paragraphIndex: -1,
            charOffset: 0,
            text: chapterTitle,
            isChapterTitle: true,
          ),
        ],
      ));
    }
    return pages;
  }

  /// Trang chứa đúng chữ thứ [char] của đoạn (đoạn dài nằm trên nhiều trang).
  static int pageIndexFor(
    List<ReaderPageData> pages,
    int paragraphIndex,
    int char,
  ) {
    var found = -1;
    for (var i = 0; i < pages.length; i++) {
      for (final s in pages[i].slices) {
        if (s.isChapterTitle || s.paragraphIndex != paragraphIndex) continue;
        if (found < 0 || s.charOffset <= char) found = i;
      }
    }
    return found >= 0 ? found : pageIndexForParagraph(pages, paragraphIndex);
  }

  /// Finds the page index containing the given `paragraphIndex`.
  static int pageIndexForParagraph(
    List<ReaderPageData> pages,
    int paragraphIndex,
  ) {
    for (var i = 0; i < pages.length; i++) {
      for (final s in pages[i].slices) {
        if (!s.isChapterTitle && s.paragraphIndex == paragraphIndex) {
          return i;
        }
      }
    }
    return 0;
  }
}
