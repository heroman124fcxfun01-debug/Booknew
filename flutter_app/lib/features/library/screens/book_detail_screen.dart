import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/entrance_animations.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../cleanbook/state/cleanbook_controller.dart';
import '../../reader/screens/book_reader_screen.dart';
import '../../settings/widgets/reading_surface.dart';
import '../models/library_models.dart';
import '../state/library_controller.dart';
import '../widgets/library_book_cover.dart';

/// Trang giới thiệu sách: bấm một cuốn trong thư viện thì hiện ra đây trước,
/// có bìa, thể loại, tiến độ, vài dòng đầu sách và nút Đọc / Nghe.
class BookDetailScreen extends StatefulWidget {
  const BookDetailScreen({
    super.key,
    required this.book,
    required this.libraryController,
    this.cleanbookController,
  });

  final LibraryBook book;
  final LibraryController libraryController;
  final CleanbookController? cleanbookController;

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  String? _excerpt;
  int _chapters = 0;

  @override
  void initState() {
    super.initState();
    _loadExcerpt();
  }

  Future<void> _loadExcerpt() async {
    String text = '';
    var total = widget.book.chapterCount;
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
            if (buf.length >= 420) break;
          }
          text = buf.toString();
          if (text.length > 420) {
            text = '${text.substring(0, 420).trimRight()}…';
          }
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _excerpt = text;
      _chapters = total;
    });
  }

  bool get _started =>
      widget.book.lastOpenedAtMillis > 0 ||
      widget.book.lastChapterIndex > 0 ||
      widget.book.lastParagraphIndex > 0;

  void _open({required bool listen}) {
    Navigator.of(context).push(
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
    final pct = book.progressPercent;
    final total = _chapters > 0 ? _chapters : book.chapterCount;
    final chapterNow = (book.lastChapterIndex + 1).clamp(1, total > 0 ? total : 1);

    Widget card(Widget child) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: neoRaised(context, radius: 18),
          child: child,
        );

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: NeoDropletButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  size: 44,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                children: [
                  // Bìa bay lên giữa màn hình trước, thông tin hiện ra sau.
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 560),
                    curve: Curves.easeOutBack,
                    builder: (context, t, child) => Opacity(
                      opacity: (t * 2.5).clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, (1 - t) * 220),
                        child: Transform.scale(
                            scale: 0.5 + 0.5 * t, child: child),
                      ),
                    ),
                    child: Center(
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [
                            BoxShadow(
                                color: Color(0x40000000),
                                blurRadius: 18,
                                offset: Offset(0, 8)),
                          ],
                        ),
                        child: LibraryBookCoverThumbnail(
                          title: book.title,
                          author: book.author,
                          coverPath: book.coverPath,
                          coverTemplateKey: book.coverTemplateKey,
                          coverAccentArgb: book.coverAccentArgb,
                          width: 170,
                          height: 244,
                          cornerRadius: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  StaggerIn(
                    index: 0,
                    delay: const Duration(milliseconds: 420),
                    child: Column(
                      children: [
                        Text(book.title,
                            textAlign: TextAlign.center,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 21, fontWeight: FontWeight.w900)),
                        if (meta.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(meta,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurfaceVariant)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  StaggerIn(
                    index: 0,
                    delay: const Duration(milliseconds: 540),
                    child: card(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('TIẾN ĐỘ ĐỌC',
                              style: TextStyle(
                                  fontSize: 10.5,
                                  letterSpacing: 1.1,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurfaceVariant)),
                          const SizedBox(height: 4),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(_started ? '$pct%' : 'Chưa đọc',
                                  style: const TextStyle(
                                      fontSize: 26, fontWeight: FontWeight.w900)),
                              const Spacer(),
                              if (total > 0)
                                Text(
                                    _started
                                        ? 'Chương $chapterNow / $total'
                                        : '$total chương',
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: cs.onSurfaceVariant)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              minHeight: 6,
                              value: _started ? pct / 100 : 0,
                              backgroundColor:
                                  cs.onSurface.withValues(alpha: 0.12),
                              color: BooknewColors.cobaltBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  StaggerIn(
                    index: 0,
                    delay: const Duration(milliseconds: 660),
                    child: card(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('NỘI DUNG',
                              style: TextStyle(
                                  fontSize: 10.5,
                                  letterSpacing: 1.1,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurfaceVariant)),
                          const SizedBox(height: 6),
                          if (genre.isNotEmpty)
                            Text('Thể loại: $genre',
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w800)),
                          if (genre.isNotEmpty) const SizedBox(height: 4),
                          Text(
                            _excerpt == null
                                ? 'Đang đọc vài dòng đầu…'
                                : _excerpt!.isEmpty
                                    ? (book.isComic
                                        ? 'Truyện tranh, mở ra để xem.'
                                        : 'Chưa có đoạn văn nào để giới thiệu.')
                                    : _excerpt!,
                            style: TextStyle(
                                fontSize: 13,
                                height: 1.5,
                                fontStyle: FontStyle.italic,
                                color: neo.isDark
                                    ? Colors.white70
                                    : const Color(0xFF3F3A34)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            StaggerIn(
              index: 0,
              delay: const Duration(milliseconds: 780),
              child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
              child: Row(
                children: [
                  Expanded(
                    child: NeoPrimaryButton(
                      text: _started ? 'Đọc tiếp' : 'Đọc ngay',
                      height: 48,
                      leadingIcon: const Icon(Icons.menu_book_rounded,
                          size: 18, color: Colors.white),
                      onTap: () => _open(listen: false),
                    ),
                  ),
                  if (canListen) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: NeoPrimaryButton(
                        text: _started ? 'Nghe tiếp' : 'Nghe ngay',
                        height: 48,
                        color: BooknewColors.coralRed,
                        leadingIcon: const Icon(Icons.headphones_rounded,
                            size: 18, color: Colors.white),
                        onTap: () => _open(listen: true),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Trang giới thiệu hiện bằng mờ dần để bìa bay lên là điểm nhấn.
class BookDetailRoute<T> extends PageRouteBuilder<T> {
  BookDetailRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: const Duration(milliseconds: 220),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          opaque: true,
          pageBuilder: (context, _, __) => Theme(
            // Nền đặc để không lộ thư viện phía sau.
            data: BooknewTheme.of(Theme.of(context).brightness, solid: true),
            child: Builder(builder: builder),
          ),
          transitionsBuilder: (context, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        );
}
