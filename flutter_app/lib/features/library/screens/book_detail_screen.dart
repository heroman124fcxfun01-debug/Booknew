import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../cleanbook/state/cleanbook_controller.dart';
import '../../reader/screens/book_reader_screen.dart';
import '../../settings/widgets/reading_surface.dart';
import '../models/library_models.dart';
import '../state/library_controller.dart';
import '../widgets/library_book_cover.dart';
import '../widgets/library_view_modes.dart';

/// Hộp giới thiệu sách (popup nửa màn hình, vẫn thấy app phía sau): bấm một
/// cuốn trong thư viện thì hiện ra đây, có tiến độ, vài dòng đầu sách và nút
/// Đọc / Nghe (ngay hoặc tiếp).
class BookDetailScreen extends StatefulWidget {
  const BookDetailScreen({
    super.key,
    required this.book,
    required this.libraryController,
    this.cleanbookController,
    this.callbacks,
  });

  final LibraryBook book;
  final LibraryController libraryController;
  final CleanbookController? cleanbookController;

  /// Có thì hiện nút ba chấm (cài đặt riêng từng cuốn) cạnh tên sách.
  final LibraryBookCallbacks? callbacks;

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  /// Tốc độ nghe ước lượng (ký tự mỗi giây) để tính thời gian dự kiến.
  static const double _charsPerSecond = 14;

  String? _excerpt;
  int _chapters = 0;
  int _totalChars = 0;
  int _heardChars = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var text = '';
    var total = widget.book.chapterCount;
    var totalChars = 0;
    var heardChars = 0;
    try {
      if (!widget.book.isComic && !widget.book.isNativePdf) {
        final chapters =
            await widget.libraryController.loadChaptersForBook(widget.book);
        if (chapters.isNotEmpty) {
          total = chapters.length;
          final buf = StringBuffer();
          for (final p in chapters.first.paragraphs) {
            final t = p.trim();
            if (t.isEmpty) continue;
            if (buf.isNotEmpty) buf.write(' ');
            buf.write(t);
            if (buf.length >= 560) break;
          }
          text = buf.toString();
          if (text.length > 560) {
            text = '${text.substring(0, 560).trimRight()}…';
          }
          final at = widget.book.lastChapterIndex;
          final para = widget.book.lastParagraphIndex;
          for (var i = 0; i < chapters.length; i++) {
            final paras = chapters[i].paragraphs;
            for (var j = 0; j < paras.length; j++) {
              final n = paras[j].length;
              totalChars += n;
              if (i < at || (i == at && j < para)) heardChars += n;
            }
          }
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _excerpt = text;
      _chapters = total;
      _totalChars = totalChars;
      _heardChars = heardChars;
    });
  }

  bool get _started =>
      widget.book.lastOpenedAtMillis > 0 ||
      widget.book.lastChapterIndex > 0 ||
      widget.book.lastParagraphIndex > 0;

  static String _duration(double seconds) {
    final minutes = (seconds / 60).round();
    if (minutes < 60) return '$minutes phút';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '$h giờ' : '$h giờ $m phút';
  }

  void _open({required bool listen}) {
    // Đóng hộp rồi mở sách, để thoát sách là về thẳng thư viện.
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(
      ReadingPageRoute<void>(
        builder: (_) => AdvancedBookReaderScreen(
          book: widget.book,
          libraryController: widget.libraryController,
          cleanbookController: widget.cleanbookController,
          autoListen: listen,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final cs = Theme.of(context).colorScheme;
    final neo = context.neo;
    final canListen = !book.isComic && !book.isNativePdf;
    final genre = book.genre.trim();
    final meta = [
      if (book.author.trim().isNotEmpty) book.author.trim(),
      if (genre.isNotEmpty) genre,
    ].join(' · ');
    final total = _chapters > 0 ? _chapters : book.chapterCount;
    final chapterNow =
        (book.lastChapterIndex + 1).clamp(1, total > 0 ? total : 1);
    final pct = book.progressPercent;
    final muted = cs.onSurfaceVariant;

    final listenLine = (canListen && _totalChars > 0)
        ? 'Đã nghe ${_duration(_heardChars / _charsPerSecond)}'
            ' / dự kiến ${_duration(_totalChars / _charsPerSecond)}'
        : null;

    return Material(
      type: MaterialType.transparency,
      // Chạm ra ngoài hộp thì đóng.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).maybePop(),
        child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              decoration: neoRaised(context, radius: 18),
              child: GestureDetector(
                onTap: () {},
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LibraryBookCoverThumbnail(
                        title: book.title,
                        author: book.author,
                        coverPath: book.coverPath,
                        coverTemplateKey: book.coverTemplateKey,
                        coverAccentArgb: book.coverAccentArgb,
                        width: 48,
                        height: 68,
                        cornerRadius: 4,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(book.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 16.5,
                                    height: 1.2,
                                    fontWeight: FontWeight.w900)),
                            if (meta.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(meta,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: muted)),
                            ],
                          ],
                        ),
                      ),
                      if (widget.callbacks != null)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => showLibraryBookActionSheet(
                              context, book, widget.callbacks!),
                          child: const Padding(
                            padding: EdgeInsets.fromLTRB(8, 0, 0, 8),
                            child: Icon(Icons.more_vert_rounded, size: 22),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Tiến độ: một thanh dài mảnh, số chương hai đầu (không khung).
                  Row(
                    children: [
                      Text(
                          _started
                              ? 'Chương $chapterNow'
                              : 'Chưa đọc',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: muted)),
                      const Spacer(),
                      Text(
                          total > 0
                              ? (_started ? '$pct% · $total chương' : '$total chương')
                              : '',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: muted)),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRect(
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      value: _started ? pct / 100 : 0,
                      backgroundColor: cs.onSurface.withValues(alpha: 0.14),
                      color: neo.accentBlue,
                    ),
                  ),
                  if (listenLine != null) ...[
                    const SizedBox(height: 5),
                    Text(listenLine,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: muted)),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    _excerpt == null
                        ? 'Đang đọc vài dòng đầu…'
                        : _excerpt!.isEmpty
                            ? (book.isComic
                                ? 'Truyện tranh, mở ra để xem.'
                                : 'Chưa có đoạn văn nào để giới thiệu.')
                            : _excerpt!,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        fontStyle: FontStyle.italic,
                        color:
                            neo.isDark ? Colors.white70 : const Color(0xFF3F3A34)),
                  ),
                  const SizedBox(height: 16),
                  // Hai nút xếp dọc, giữa hộp.
                  Center(
                    child: SizedBox(
                      width: 220,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          NeoPrimaryButton(
                            text: _started ? 'Đọc tiếp' : 'Đọc ngay',
                            height: 44,
                            leadingIcon: const Icon(Icons.menu_book_rounded,
                                size: 18, color: Colors.white),
                            onTap: () => _open(listen: false),
                          ),
                          if (canListen) ...[
                            const SizedBox(height: 9),
                            NeoPrimaryButton(
                              text: _started ? 'Nghe tiếp' : 'Nghe ngay',
                              height: 44,
                              color: BooknewColors.coralRed,
                              leadingIcon: const Icon(Icons.headphones_rounded,
                                  size: 18, color: Colors.white),
                              onTap: () => _open(listen: true),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// Hộp nổi lên giữa màn hình, nền sau mờ tối nhẹ vẫn thấy giao diện app.
class BookDetailRoute<T> extends PageRouteBuilder<T> {
  BookDetailRoute({required WidgetBuilder builder})
      : super(
          opaque: false,
          barrierDismissible: true,
          barrierColor: const Color(0x73000000),
          barrierLabel: 'Đóng',
          transitionDuration: const Duration(milliseconds: 240),
          reverseTransitionDuration: const Duration(milliseconds: 180),
          pageBuilder: (context, _, __) => builder(context),
          transitionsBuilder: (context, animation, _, child) {
            final t = CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutBack,
                reverseCurve: Curves.easeIn);
            return FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.88, end: 1).animate(t),
                child: child,
              ),
            );
          },
        );
}
