import '../../../core/widgets/lumia_dots.dart';
import 'dart:async';
import '../../../core/services/reading_stats.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/widgets/overlay_icon_button.dart';
import '../../extensions/widgets/ext_reader_options.dart';
import '../../extensions/state/ext_store.dart';
import '../../library/data/comic_archive.dart';
import '../models/reader_models.dart';
import '../widgets/reader_page_turn_engine.dart';

/// Ảnh một trang trong tệp nén. So sánh theo chính trang đó nên vẽ lại màn
/// hình không giải mã lại (trước đây mỗi lần vẽ lại là một lần nháy).
class _ComicPage extends ImageProvider<_ComicPage> {
  const _ComicPage(this.file);

  final ArchiveFile file;

  @override
  Future<_ComicPage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_ComicPage>(this);

  @override
  ImageStreamCompleter loadImage(_ComicPage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _decode(decode), scale: 1);

  Future<ui.Codec> _decode(ImageDecoderCallback decode) async => decode(
      await ui.ImmutableBuffer.fromUint8List(file.content as Uint8List));

  @override
  bool operator ==(Object other) =>
      other is _ComicPage && identical(other.file, file);

  @override
  int get hashCode => identityHashCode(file);
}

/// Đọc truyện tranh nhập vào máy (CBZ / CBR kiểu ZIP / ZIP ảnh), tràn màn hình:
/// cuộn dọc hoặc lật ngang kiểu lật sách 3D; thanh nút tự ẩn khi đọc.
class ComicReaderView extends StatefulWidget {
  const ComicReaderView({
    super.key,
    required this.path,
    required this.title,
    required this.bookId,
  });

  final String path;
  final String title;
  final String bookId;

  @override
  State<ComicReaderView> createState() => _ComicReaderViewState();
}

class _ComicReaderViewState extends State<ComicReaderView> {
  static const _modeKey = 'comic_horizontal';
  static const _center = ValueKey('comic_start');

  InputFileStream? _input;
  List<ArchiveFile> _pages = const [];
  List<({String title, int page})> _toc = const [];
  String? _error;
  int _index = 0;

  /// Trang đặt ở đầu danh sách cuộn dọc khi mở.
  int _start = 0;
  bool _horizontal = false;
  bool _bars = true;
  final Map<int, GlobalKey> _keys = {};

  /// Chiều cao đã biết của trang (cuộn dọc) để giữ chỗ, không giật.
  final Map<int, double> _heights = {};

  /// Tăng mỗi lần nhảy trang để dựng lại danh sách cuộn.
  int _jump = 0;
  final _zoom = TransformationController();
  bool _zoomed = false;
  Offset _down = Offset.zero;
  Timer? _autoHide;

  String get _prefKey => 'comic_page_${widget.bookId}';

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    ReadingStats.instance.setReading(true);
    _load();
  }

  Future<void> _load() async {
    try {
      final comic = await openComic(widget.path);
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) {
        await comic.input.close();
        return;
      }
      setState(() {
        _input = comic.input;
        _pages = comic.pages;
        _toc = comic.toc;
        _horizontal = prefs.getBool(_modeKey) ?? false;
        _index = (prefs.getInt(_prefKey) ?? 0).clamp(0, _pages.length - 1).toInt();
        _start = _index;
      });
      _precache();
      // Mở truyện xong thì thanh nút tự lui đi.
      _autoHide = Timer(const Duration(milliseconds: 2500), _hideBars);
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            e is FormatException ? e.message : 'Không mở được truyện: $e');
      }
    }
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    ReadingStats.instance.setReading(false);
    _autoHide?.cancel();
    _zoom.dispose();
    _input?.close();
    super.dispose();
  }

  Future<void> _remember(int i) async {
    if (i == _index) return;
    setState(() => _index = i);
    _precache();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefKey, i);
  }

  /// Trang nào đang nằm giữa màn hình khi cuộn dọc.
  void _findCurrent() {
    final middle = MediaQuery.sizeOf(context).height / 2;
    for (final e in _keys.entries) {
      final box = e.value.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top <= middle && top + box.size.height > middle) {
        _remember(e.key);
        return;
      }
    }
  }

  void _hideBars() {
    if (mounted && _bars) setState(() => _bars = false);
  }

  void _toggleBars() {
    _autoHide?.cancel();
    setState(() => _bars = !_bars);
  }

  void _restart() {
    setState(() {
      _start = _index;
      _jump++;
      _keys.clear();
      _zoom.value = Matrix4.identity();
      _zoomed = false;
    });
    _precache();
  }

  Future<void> _toggleMode() async {
    _horizontal = !_horizontal;
    _restart();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_modeKey, _horizontal);
  }

  /// Ảnh trang dùng cho chế độ lật ngang (đủ nét khi phóng to vừa phải).
  ImageProvider _sheetImage(int i) {
    final media = MediaQuery.of(context);
    return ResizeImage(_ComicPage(_pages[i]),
        width: (media.size.width * media.devicePixelRatio * 1.5).round());
  }

  /// Giải mã sẵn trang trước và sau để lật không bị trắng.
  void _precache() {
    if (!_horizontal || !mounted) return;
    for (final i in [_index, _index + 1, _index - 1]) {
      if (i >= 0 && i < _pages.length) {
        precacheImage(_sheetImage(i), context, onError: (_, __) {});
      }
    }
  }

  Future<void> _openToc() async {
    var current = 0;
    for (var i = 0; i < _toc.length; i++) {
      if (_toc[i].page <= _index) current = i;
    }
    final picked = await showExtToc(
        context, [for (final c in _toc) ExtChapter(c.title, '')], current);
    if (picked == null || !mounted) return;
    await _remember(_toc[picked].page);
    _restart();
  }

  static const _broken = Center(
      child: Text('Trang ảnh bị hỏng',
          style: TextStyle(color: Colors.white70)));

  Widget _strip(int i) {
    final width = MediaQuery.sizeOf(context).width;
    final key = _keys.putIfAbsent(i, GlobalKey.new);
    return KeyedSubtree(
      key: key,
      child: Image(
        image: ResizeImage(_ComicPage(_pages[i]),
            width: (width * MediaQuery.devicePixelRatioOf(context)).round()),
        width: width,
        fit: BoxFit.fitWidth,
        gaplessPlayback: true,
        // Giữ chỗ trong lúc giải mã để danh sách không dựng hết mọi trang.
        frameBuilder: (_, child, frame, sync) {
          if (!sync && frame == null) {
            return SizedBox(height: _heights[i] ?? width * 1.4);
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final box = key.currentContext?.findRenderObject();
            if (box is RenderBox && box.hasSize) _heights[i] = box.size.height;
          });
          return child;
        },
        errorBuilder: (_, __, ___) =>
            const SizedBox(height: 220, child: _broken),
      ),
    );
  }

  Widget _vertical() => NotificationListener<ScrollEndNotification>(
        onNotification: (_) {
          _findCurrent();
          return false;
        },
        // Dựng từ trang đang đọc: lên trên là trang trước, xuống là trang sau.
        child: CustomScrollView(
          key: ValueKey(_jump),
          center: _center,
          // Giải mã trước hơn một màn hình để lướt không gặp ô trống.
          cacheExtent: MediaQuery.sizeOf(context).height * 1.5,
          slivers: [
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) => _strip(_start - 1 - i),
                childCount: _start,
              ),
            ),
            SliverList(
              key: _center,
              delegate: SliverChildBuilderDelegate(
                (_, i) => _strip(_start + i),
                childCount: _pages.length - _start,
              ),
            ),
          ],
        ),
      );

  Widget _sheet(int i) => ColoredBox(
        color: Colors.black,
        child: SizedBox.expand(
          child: Image(
            image: _sheetImage(i),
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => _broken,
          ),
        ),
      );

  void _turn(int page) {
    _autoHide?.cancel();
    _bars = false;
    _remember(page);
  }

  void _checkZoom() {
    final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.02;
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  /// Lật ngang như lật sách. Chụm hai ngón để phóng to; đang phóng to thì
  /// kéo để xem chứ không lật trang.
  Widget _sideways() => InteractiveViewer(
        transformationController: _zoom,
        maxScale: 4,
        panEnabled: _zoomed,
        onInteractionUpdate: (_) => _checkZoom(),
        onInteractionEnd: (_) => _checkZoom(),
        child: IgnorePointer(
          ignoring: _zoomed,
          child: ReaderPageTurnEngine(
            currentPage: _index,
            totalPages: _pages.length,
            effect: ReaderPageEffect.curl3D,
            turnDurationMs: 340,
            paperColor: const Color(0xFFF3EFE6),
            isDarkPaper: false,
            canGoPrev: _index > 0,
            canGoNext: _index + 1 < _pages.length,
            onGoPrev: () => _turn(_index - 1),
            onGoNext: () => _turn(_index + 1),
            onToggleHud: _toggleBars,
            pageBuilder: _sheet,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white)),
              ),
            )
          else if (_pages.isEmpty)
            const Center(child: LumiaDots())
          else
            // Bắt đầu lướt là ẩn thanh nút, chạm thì hiện lại.
            Listener(
              onPointerDown: (e) => _down = e.position,
              onPointerMove: (e) {
                if (_bars && (e.position - _down).distance > 18) {
                  _autoHide?.cancel();
                  _hideBars();
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleBars,
                child: _horizontal ? _sideways() : _vertical(),
              ),
            ),
          if (_bars || _error != null)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: ColoredBox(
                color: const Color(0xCC000000),
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    children: [
                      OverlayIconButton(
                        tooltip: 'Quay lại',
                        icon: Icons.arrow_back_rounded,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: Text(widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w800)),
                      ),
                      if (_pages.isNotEmpty)
                        Text('${_index + 1}/${_pages.length}',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12)),
                      if (_toc.length > 1)
                        OverlayIconButton(
                          tooltip: 'Mục lục',
                          icon: Icons.format_list_bulleted_rounded,
                          onTap: _openToc,
                        ),
                      OverlayIconButton(
                        tooltip:
                            _horizontal ? 'Đổi sang cuộn dọc' : 'Đổi sang lật ngang',
                        icon: _horizontal
                            ? Icons.swap_vert_rounded
                            : Icons.swap_horiz_rounded,
                        onTap: _toggleMode,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
