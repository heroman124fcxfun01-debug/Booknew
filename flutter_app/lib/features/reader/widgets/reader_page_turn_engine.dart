import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../models/reader_models.dart';

/// Interactive 3D Page Turn Engine ported from `ReaderPageTurnEngine.kt`:
/// - Supports all 6 page effects:
///   1. `curl3D` — lật giấy từ góc: nếp gấp chéo, mặt sau thấy chữ mờ in
///      ngược, có bóng đổ; góc giấy đi theo ngón tay bằng lò xo (co giãn)
///   2. `slide` — side-by-side push slide
///   3. `cover` — top page lifts away revealing next page underneath with shadow
///   4. `flip3D` — 3D perspective card flip (`Matrix4.rotateY`)
///   5. `fade` — smooth opacity dissolve
///   6. `none` — instant page switch
/// - Tap zones: 30% left (Prev) | 40% center (Toggle HUD) | 30% right (Next)
/// - `disableTapNavigation` locks tap-zone flipping during active TTS audio mode
class ReaderPageTurnEngine extends StatefulWidget {
  const ReaderPageTurnEngine({
    super.key,
    required this.currentPage,
    required this.totalPages,
    required this.effect,
    required this.turnDurationMs,
    required this.paperColor,
    required this.isDarkPaper,
    required this.canGoPrev,
    required this.canGoNext,
    required this.onGoPrev,
    required this.onGoNext,
    required this.onToggleHud,
    required this.pageBuilder,
    this.disableTapNavigation = false,
  });

  final int currentPage;
  final int totalPages;
  final ReaderPageEffect effect;
  final int turnDurationMs;
  final Color paperColor;
  final bool isDarkPaper;
  final bool canGoPrev;
  final bool canGoNext;
  final VoidCallback onGoPrev;
  final VoidCallback onGoNext;
  final VoidCallback onToggleHud;
  final Widget Function(int pageIndex) pageBuilder;
  final bool disableTapNavigation;

  @override
  State<ReaderPageTurnEngine> createState() => _ReaderPageTurnEngineState();
}

class _ReaderPageTurnEngineState extends State<ReaderPageTurnEngine>
    with TickerProviderStateMixin {
  late final AnimationController _animCtrl;
  int _direction = 0; // +1 = going next, -1 = going prev, 0 = idle
  double _progress = 0.0; // 0..1
  double _touchYFraction = 0.78;
  bool _dragging = false;
  bool _committing = false;
  double _animFrom = 0.0;
  double _animTo = 0.0;

  // --- Lật giấy: góc giấy (x, độ lệch dọc) chạy theo đích bằng lò xo.
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  Size _size = Size.zero;
  double _x = 0, _dy = 0, _vx = 0, _vy = 0;
  double _goalX = 0, _goalDy = 0;
  bool _topCorner = false;
  Offset _start = Offset.zero;
  double _startX = 0;

  /// null: đang giữ ngón tay; true: lật hẳn; false: trả giấy về.
  bool? _release;

  /// Đang nhấn giữ mép phải, góc giấy mới hé lên.
  bool _peeking = false;

  bool get _curl => widget.effect == ReaderPageEffect.curl3D;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _animCtrl = AnimationController(
      vsync: this,
      duration: Duration(
          milliseconds: widget.turnDurationMs.clamp(140, 750).toInt()),
    )..addListener(() {
        setState(() {
          _progress = _animFrom + (_animTo - _animFrom) * _animCtrl.value;
        });
      });
    _animCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        final dir = _direction;
        final committed = _committing;
        setState(() {
          _direction = 0;
          _progress = 0.0;
          _committing = false;
        });
        if (committed) {
          if (dir > 0) widget.onGoNext();
          if (dir < 0) widget.onGoPrev();
        }
      }
    });
  }

  @override
  void didUpdateWidget(covariant ReaderPageTurnEngine oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Trang bị đổi từ bên ngoài (nghe sách tự sang trang) thì bỏ lượt lật dở.
    if (oldWidget.currentPage != widget.currentPage && _ticker.isActive) {
      _ticker.stop();
      _direction = 0;
      _peeking = false;
    }
    if (oldWidget.turnDurationMs != widget.turnDurationMs) {
      _animCtrl.duration =
          Duration(
              milliseconds: widget.turnDurationMs.clamp(140, 750).toInt());
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _animCtrl.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ lật giấy

  /// Đặt góc giấy ở vị trí xuất phát của lượt lật.
  void _beginCurl(int dir, {required bool top}) {
    _direction = dir;
    _topCorner = top;
    // Sang trang: góc bắt đầu ở mép phải. Về trang: trang cũ nằm sát gáy.
    _x = dir > 0 ? _size.width : -_size.width;
    _goalX = _x;
    _dy = _goalDy = _vx = _vy = 0;
    _release = null;
    _peeking = false;
  }

  void _run() {
    if (!_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _finish(bool commit) {
    _release = commit;
    _goalDy = 0;
    final full = _direction > 0 ? -_size.width : _size.width;
    final back = _direction > 0 ? _size.width : -_size.width;
    _goalX = commit ? full : back;
    _run();
  }

  void _onTick(Duration now) {
    var dt = (now - _lastTick).inMicroseconds / 1e6;
    _lastTick = now;
    if (_direction == 0 && !_dragging) {
      _ticker.stop();
      return;
    }
    if (dt <= 0 || _direction == 0) return;
    dt = math.min(dt, 1 / 30);
    // Lò xo hơi thiếu cản nên giấy trễ theo tay và nảy nhẹ.
    final speed = (340 / widget.turnDurationMs.clamp(140, 750)).toDouble();
    final k = (_release == null ? 420.0 : 230.0) * speed * speed;
    final c = (_release == null ? 29.0 : 22.0) * speed;
    const steps = 4;
    final h = dt / steps;
    for (var i = 0; i < steps; i++) {
      _vx += (k * (_goalX - _x) - c * _vx) * h;
      _x += _vx * h;
      _vy += (k * (_goalDy - _dy) - c * _vy) * h;
      _dy += _vy * h;
    }

    final w = _size.width;
    final release = _release;
    var done = false;
    if (release == true) {
      done = _direction > 0 ? _x <= -w * 0.9 : _x >= w * 0.985;
    } else if (release == false) {
      done = (_x - _goalX).abs() < 1.5 && _vx.abs() < 40 && _dy.abs() < 1.5;
    }
    if (!done) {
      setState(() {});
      return;
    }
    _ticker.stop();
    final dir = _direction;
    setState(() {
      _direction = 0;
      _peeking = false;
    });
    if (release == true) {
      if (dir > 0) widget.onGoNext();
      if (dir < 0) widget.onGoPrev();
    }
  }

  void _curlDragStart(DragStartDetails d) {
    // Đang chạy nốt lượt trước thì chờ; đang hé góc thì kéo tiếp luôn.
    if (_direction != 0 && !_peeking && _release != false) return;
    _start = d.localPosition;
    if (!_peeking) _direction = 0;
    _startX = _direction == 0 ? 0 : _x;
    _dragging = true;
  }

  void _curlDragUpdate(DragUpdateDetails d) {
    if (!_dragging || _size.isEmpty) return;
    final move = d.localPosition - _start;
    final w = _size.width;
    if (_peeking && _direction != 0) {
      // Đang hé góc thì kéo tiếp từ chỗ đó.
      _peeking = false;
      _release = null;
    } else if (_direction == 0) {
      final top = _start.dy < _size.height * 0.4;
      _peeking = false;
      if (move.dx < -1.5 && widget.canGoNext) {
        _beginCurl(1, top: top);
        _startX = _x;
      } else if (move.dx > 1.5 && widget.canGoPrev) {
        _beginCurl(-1, top: top);
        _startX = _x;
      } else {
        return;
      }
    }
    _goalX = (_startX + move.dx * 1.75).clamp(-w, w).toDouble();
    _goalDy = (move.dy * 0.7)
        .clamp(-_size.height * 0.3, _size.height * 0.3)
        .toDouble();
    _run();
  }

  void _curlDragEnd(DragEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    if (_direction == 0) return;
    final vx = d.velocity.pixelsPerSecond.dx;
    final w = _size.width;
    final commit = _direction > 0
        ? vx < -320 || (_goalX < w * 0.5 && vx < 320)
        : vx > 320 || (_goalX > -w * 0.5 && vx > -320);
    _vx += (vx * 0.6).clamp(-2200.0, 2200.0);
    _finish(commit);
  }

  /// Nhấn mép phải: góc giấy hé lên trước khi lật.
  void _onTapDown(TapDownDetails d) {
    if (!_curl ||
        widget.disableTapNavigation ||
        _direction != 0 ||
        !widget.canGoNext ||
        _size.isEmpty ||
        d.localPosition.dx <= _size.width * 0.70) {
      return;
    }
    setState(() {
      _beginCurl(1, top: d.localPosition.dy < _size.height * 0.4);
      _peeking = true;
      _goalX = _size.width * 0.80;
    });
    _run();
  }

  void _onTapCancel() {
    // Kéo tiếp sẽ nhận lại góc đang hé; nếu không thì giấy tự xẹp xuống.
    if (_peeking) _finish(false);
  }

  void _triggerProgrammaticTurn(int dir) {
    if (_curl) {
      if (dir > 0 && !widget.canGoNext) return;
      if (dir < 0 && !widget.canGoPrev) return;
      if (_direction != 0 && !_peeking) return;
      setState(() {
        if (!_peeking) _beginCurl(dir, top: false);
        _peeking = false;
      });
      _finish(true);
      return;
    }
    if (_animCtrl.isAnimating) return;
    if (dir > 0 && !widget.canGoNext) return;
    if (dir < 0 && !widget.canGoPrev) return;

    if (widget.effect == ReaderPageEffect.none) {
      if (dir > 0) {
        widget.onGoNext();
      } else {
        widget.onGoPrev();
      }
      return;
    }

    setState(() {
      _direction = dir;
      _touchYFraction = 0.80;
      _animFrom = 0.0;
      _animTo = 1.0;
      _committing = true;
    });
    _animCtrl.forward(from: 0.0);
  }

  void _onDragStart(DragStartDetails details, Size size) {
    if (_animCtrl.isAnimating) return;
    _dragging = true;
    _touchYFraction = (details.localPosition.dy / size.height).clamp(0.15, 0.95);
  }

  void _onDragUpdate(DragUpdateDetails details, Size size) {
    if (!_dragging || size.width <= 0) return;
    final dx = details.delta.dx;
    if (_direction == 0) {
      if (dx < -1.5 && widget.canGoNext) {
        _direction = 1;
      } else if (dx > 1.5 && widget.canGoPrev) {
        _direction = -1;
      } else {
        return;
      }
    }
    final step = (-dx * _direction) / size.width;
    setState(() {
      _progress = (_progress + step).clamp(0.0, 1.0);
      _touchYFraction =
          (details.localPosition.dy / size.height).clamp(0.15, 0.95);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    if (_direction == 0) return;
    final vx = details.velocity.pixelsPerSecond.dx;
    final shouldCommit = _progress > 0.24 ||
        (_direction > 0 && vx < -320) ||
        (_direction < 0 && vx > 320);

    _animFrom = _progress;
    _animTo = shouldCommit ? 1.0 : 0.0;
    _committing = shouldCommit;
    _animCtrl.forward(from: 0.0);
  }

  void _onTapUp(TapUpDetails details, Size size) {
    if (widget.disableTapNavigation) {
      widget.onToggleHud();
      return;
    }
    final xRatio = details.localPosition.dx / size.width;
    if (xRatio < 0.30) {
      _triggerProgrammaticTurn(-1);
    } else if (xRatio > 0.70) {
      _triggerProgrammaticTurn(1);
    } else {
      widget.onToggleHud();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        _size = size;
        final currentWidget = widget.pageBuilder(widget.currentPage);

        final int? targetPage = _direction > 0
            ? (widget.currentPage + 1 < widget.totalPages
                ? widget.currentPage + 1
                : null)
            : _direction < 0
                ? (widget.currentPage - 1 >= 0 ? widget.currentPage - 1 : null)
                : null;

        final Widget? underWidget = targetPage != null
            ? widget.pageBuilder(targetPage)
            : (_curl && _direction != 0
                ? ColoredBox(color: widget.paperColor)
                : null);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _onTapDown,
          onTapCancel: _onTapCancel,
          onTapUp: (d) => _onTapUp(d, size),
          onHorizontalDragStart: (d) =>
              _curl ? _curlDragStart(d) : _onDragStart(d, size),
          onHorizontalDragUpdate: (d) =>
              _curl ? _curlDragUpdate(d) : _onDragUpdate(d, size),
          onHorizontalDragEnd: (d) => _curl ? _curlDragEnd(d) : _onDragEnd(d),
          child: ClipRect(
            child: _direction == 0 || underWidget == null
                ? currentWidget
                : _buildTransition(
                    size: size,
                    currentWidget: currentWidget,
                    targetWidget: underWidget,
                  ),
          ),
        );
      },
    );
  }

  Widget _buildTransition({
    required Size size,
    required Widget currentWidget,
    required Widget targetWidget,
  }) {
    final p = _progress.clamp(0.0, 1.0);
    switch (widget.effect) {
      case ReaderPageEffect.none:
        return p >= 0.5 ? targetWidget : currentWidget;

      case ReaderPageEffect.fade:
        return Stack(
          fit: StackFit.expand,
          children: [
            targetWidget,
            Opacity(opacity: (1.0 - p).clamp(0.0, 1.0), child: currentWidget),
          ],
        );

      case ReaderPageEffect.slide:
        final offsetCurr = _direction > 0 ? -size.width * p : size.width * p;
        final offsetNext =
            _direction > 0 ? size.width * (1 - p) : -size.width * (1 - p);
        return Stack(
          fit: StackFit.expand,
          children: [
            Transform.translate(
              offset: Offset(offsetNext, 0),
              child: targetWidget,
            ),
            Transform.translate(
              offset: Offset(offsetCurr, 0),
              child: currentWidget,
            ),
          ],
        );

      case ReaderPageEffect.cover:
        if (_direction > 0) {
          final dx = -size.width * p;
          return Stack(
            fit: StackFit.expand,
            children: [
              targetWidget,
              Transform.translate(
                offset: Offset(dx, 0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28 * (1 - p)),
                        blurRadius: 18,
                        offset: const Offset(6, 0),
                      ),
                    ],
                  ),
                  child: currentWidget,
                ),
              ),
            ],
          );
        } else {
          final dx = -size.width * (1 - p);
          return Stack(
            fit: StackFit.expand,
            children: [
              currentWidget,
              Transform.translate(
                offset: Offset(dx, 0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28 * p),
                        blurRadius: 18,
                        offset: const Offset(6, 0),
                      ),
                    ],
                  ),
                  child: targetWidget,
                ),
              ),
            ],
          );
        }

      case ReaderPageEffect.flip3D:
        final angle = p * math.pi;
        final showTarget = angle >= math.pi / 2;
        final rotY = showTarget
            ? (_direction > 0 ? (math.pi - angle) : -(math.pi - angle))
            : (_direction > 0 ? -angle : angle);
        final matrix = Matrix4.identity()
          ..setEntry(3, 2, 0.0011)
          ..rotateY(rotY);
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: widget.paperColor),
            Transform(
              alignment: Alignment.center,
              transform: matrix,
              child: showTarget ? targetWidget : currentWidget,
            ),
          ],
        );

      case ReaderPageEffect.curl3D:
        // Sang trang: trang hiện tại bị lật đi. Về trang: trang trước lật lại.
        return _buildCurl(
          size,
          _direction > 0 ? currentWidget : targetWidget,
          _direction > 0 ? targetWidget : currentWidget,
        );
    }
  }

  Widget _buildCurl(Size size, Widget top, Widget bottom) {
    final fold = _Fold.compute(
        size: size, x: _x, dy: _dy, topCorner: _topCorner);
    final Widget page = ColoredBox(color: widget.paperColor, child: top);
    if (fold == null) {
      // Giấy còn phẳng (chưa lật) hoặc đã lật hết.
      return _x > 0 ? page : bottom;
    }
    final dark = widget.isDarkPaper;
    return Stack(
      fit: StackFit.expand,
      children: [
        bottom,
        CustomPaint(painter: _UnderShadow(fold, dark)),
        ClipPath(clipper: _PolygonClipper(fold.front), child: page),
        CustomPaint(painter: _FlapShadow(fold, dark)),
        ClipPath(
          clipper: _PolygonClipper(fold.flap),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: widget.paperColor),
              // Chữ mặt trước in ngược, mờ như giấy mỏng.
              Opacity(
                opacity: 0.14,
                child: Transform(
                  transform: fold.mirror,
                  child: RepaintBoundary(child: page),
                ),
              ),
              CustomPaint(painter: _FlapSheen(fold, dark)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Hình học một nếp gấp: nếp là đường trung trực giữa góc gốc và góc đang kéo.
class _Fold {
  const _Fold({
    required this.front,
    required this.peeled,
    required this.flap,
    required this.middle,
    required this.normal,
    required this.depth,
    required this.mirror,
  });

  /// Phần trang còn nằm phẳng.
  final List<Offset> front;

  /// Phần đã nhấc lên, để lộ trang dưới.
  final List<Offset> peeled;

  /// Mặt sau tờ giấy (ảnh của [peeled] qua nếp gấp).
  final List<Offset> flap;
  final Offset middle;

  /// Hướng vuông góc nếp gấp, chỉ về phía góc gốc.
  final Offset normal;

  /// Khoảng cách từ nếp gấp tới mép giấy lật.
  final double depth;
  final Matrix4 mirror;

  static _Fold? compute({
    required Size size,
    required double x,
    required double dy,
    required bool topCorner,
  }) {
    final w = size.width;
    final h = size.height;
    final corner = Offset(w, topCorner ? 0 : h);
    final t = ((w - x) / (2 * w)).clamp(0.0, 1.0);
    // Góc giấy nhấc theo hình vòng cung nên nếp gấp luôn hơi chéo.
    final lift = math.sin(math.pi * t) * h * 0.11 * (topCorner ? -1 : 1);
    var point = Offset(x.clamp(-w, w).toDouble(), corner.dy - lift + dy);

    // Gáy sách giữ tờ giấy: góc kéo không xa gáy hơn kích thước thật của tờ.
    Offset hold(Offset p, Offset anchor, double radius) {
      final v = p - anchor;
      return v.distance <= radius ? p : anchor + v * (radius / v.distance);
    }

    point = hold(point, Offset(0, corner.dy), w);
    point = hold(
        point, Offset(0, h - corner.dy), math.sqrt(w * w + h * h));

    final diff = corner - point;
    final distance = diff.distance;
    if (distance < 2) return null;
    final n = diff / distance;
    final m = (corner + point) / 2;
    final page = <Offset>[Offset.zero, Offset(w, 0), Offset(w, h), Offset(0, h)];
    final front = _clip(page, m, n, keepPositive: false);
    final peeled = _clip(page, m, n, keepPositive: true);
    if (peeled.length < 3) return null;

    double side(Offset q) => (q.dx - m.dx) * n.dx + (q.dy - m.dy) * n.dy;
    final flap = [for (final q in peeled) q - n * (2 * side(q))];
    final k = 2 * (m.dx * n.dx + m.dy * n.dy);
    // Ma trận đối xứng qua nếp gấp (cột nối tiếp cột).
    final mirror = Matrix4(
      1 - 2 * n.dx * n.dx, -2 * n.dx * n.dy, 0, 0, //
      -2 * n.dx * n.dy, 1 - 2 * n.dy * n.dy, 0, 0, //
      0, 0, 1, 0, //
      k * n.dx, k * n.dy, 0, 1,
    );
    return _Fold(
      front: front,
      peeled: peeled,
      flap: flap,
      middle: m,
      normal: n,
      depth: distance / 2,
      mirror: mirror,
    );
  }

  /// Cắt đa giác theo nửa mặt phẳng (Sutherland-Hodgman).
  static List<Offset> _clip(List<Offset> polygon, Offset origin, Offset n,
      {required bool keepPositive}) {
    double side(Offset q) =>
        ((q.dx - origin.dx) * n.dx + (q.dy - origin.dy) * n.dy) *
        (keepPositive ? 1 : -1);
    final out = <Offset>[];
    for (var i = 0; i < polygon.length; i++) {
      final a = polygon[i];
      final b = polygon[(i + 1) % polygon.length];
      final da = side(a);
      final db = side(b);
      if (da >= 0) out.add(a);
      if ((da >= 0) != (db >= 0)) out.add(Offset.lerp(a, b, da / (da - db))!);
    }
    return out;
  }
}

Path _pathOf(List<Offset> points) => Path()..addPolygon(points, true);

class _PolygonClipper extends CustomClipper<Path> {
  const _PolygonClipper(this.points);
  final List<Offset> points;

  @override
  Path getClip(Size size) =>
      points.length < 3 ? Path() : _pathOf(points);

  @override
  bool shouldReclip(covariant _PolygonClipper oldClipper) => true;
}

/// Bóng trong lòng nếp gấp, đổ xuống trang bên dưới.
class _UnderShadow extends CustomPainter {
  const _UnderShadow(this.fold, this.dark);
  final _Fold fold;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final width = math.min(fold.depth * 0.9, size.width * 0.22) + 6;
    canvas.drawPath(
      _pathOf(fold.peeled),
      Paint()
        ..shader = ui.Gradient.linear(
          fold.middle,
          fold.middle + fold.normal * width,
          [
            Colors.black.withValues(alpha: dark ? 0.55 : 0.30),
            Colors.black.withValues(alpha: dark ? 0.18 : 0.08),
            Colors.transparent,
          ],
          const [0, 0.45, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _UnderShadow old) => true;
}

/// Bóng mềm quanh tờ giấy đang nhấc.
class _FlapShadow extends CustomPainter {
  const _FlapShadow(this.fold, this.dark);
  final _Fold fold;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      _pathOf(fold.flap).shift(const Offset(-5, 3)),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.5 : 0.2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
  }

  @override
  bool shouldRepaint(covariant _FlapShadow old) => true;
}

/// Độ cong của mặt sau: sẫm ở nếp gấp, sáng phần lưng, hơi tối ở mép.
class _FlapSheen extends CustomPainter {
  const _FlapSheen(this.fold, this.dark);
  final _Fold fold;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _pathOf(fold.flap);
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          fold.middle,
          fold.middle - fold.normal * math.max(fold.depth, 1),
          [
            Colors.black.withValues(alpha: 0.13),
            Colors.white.withValues(alpha: dark ? 0.10 : 0.34),
            Colors.white.withValues(alpha: dark ? 0.03 : 0.10),
            Colors.black.withValues(alpha: 0.07),
          ],
          const [0, 0.22, 0.65, 1],
        ),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = (dark ? Colors.white : Colors.black).withValues(alpha: 0.10),
    );
  }

  @override
  bool shouldRepaint(covariant _FlapSheen old) => true;
}
