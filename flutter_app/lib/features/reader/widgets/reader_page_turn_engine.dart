import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/reader_models.dart';

/// Interactive 3D Page Turn Engine ported from `ReaderPageTurnEngine.kt`:
/// - Supports all 6 page effects:
///   1. `curl3D` — authentic bottom-right 3D Corner Page Curl with
///      Sutherland-Hodgman half-plane polygon clipping, curved crease shadow,
///      folded back-paper texture & cylindrical sheen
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
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  int _direction = 0; // +1 = going next, -1 = going prev, 0 = idle
  double _progress = 0.0; // 0..1
  double _touchYFraction = 0.78;
  bool _dragging = false;
  bool _committing = false;
  double _animFrom = 0.0;
  double _animTo = 0.0;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.turnDurationMs.clamp(140, 750)),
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
    if (oldWidget.turnDurationMs != widget.turnDurationMs) {
      _animCtrl.duration =
          Duration(milliseconds: widget.turnDurationMs.clamp(140, 750));
    }
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  void _triggerProgrammaticTurn(int dir) {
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
        final currentWidget = widget.pageBuilder(widget.currentPage);

        final int? targetPage = _direction > 0
            ? (widget.currentPage + 1 < widget.totalPages
                ? widget.currentPage + 1
                : null)
            : _direction < 0
                ? (widget.currentPage - 1 >= 0 ? widget.currentPage - 1 : null)
                : null;

        final Widget? underWidget =
            targetPage != null ? widget.pageBuilder(targetPage) : null;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _onTapUp(d, size),
          onHorizontalDragStart: (d) => _onDragStart(d, size),
          onHorizontalDragUpdate: (d) => _onDragUpdate(d, size),
          onHorizontalDragEnd: _onDragEnd,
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
        // Going Next: current page curls away from bottom-right revealing target below.
        // Going Prev: target page uncurls back over current page.
        final Widget topPage = _direction > 0 ? currentWidget : targetWidget;
        final Widget bottomPage = _direction > 0 ? targetWidget : currentWidget;
        final double curlT = _direction > 0 ? p : (1.0 - p);

        final geom = _CornerCurlGeometry.compute(
          size: size,
          progress: curlT,
          touchYFraction: _touchYFraction,
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            bottomPage,
            ClipPath(
              clipper: _PolygonClipper(geom.frontPolygon),
              child: topPage,
            ),
            CustomPaint(
              size: size,
              painter: _CornerCurlPainter(
                geom: geom,
                paperColor: widget.paperColor,
                isDarkPaper: widget.isDarkPaper,
              ),
            ),
          ],
        );
    }
  }
}

/// Computes the Sutherland-Hodgman half-plane clip polygons for a realistic
/// bottom-right 3D corner page curl.
class _CornerCurlGeometry {
  const _CornerCurlGeometry({
    required this.frontPolygon,
    required this.backPolygon,
    required this.foldPoint,
    required this.normal,
    required this.progress,
  });

  final List<Offset> frontPolygon;
  final List<Offset> backPolygon;
  final Offset foldPoint;
  final Offset normal; // unit vector pointing from fold line toward peeled corner
  final double progress;

  static _CornerCurlGeometry compute({
    required Size size,
    required double progress,
    required double touchYFraction,
  }) {
    final w = size.width;
    final h = size.height;
    final p = progress.clamp(0.001, 0.999);

    // Bottom-right corner origin C = (w, h)
    final corner = Offset(w, h);
    // Dragged corner target moves smoothly from (w, h) across to (-w * 0.65, y)
    final targetX = w - p * (w * 1.65);
    final yLift = (1.0 - touchYFraction).clamp(0.08, 0.55) * h * math.sin(p * math.pi);
    final targetY = (h - yLift).clamp(h * 0.25, h);
    final dragged = Offset(targetX, targetY);

    final diff = corner - dragged;
    final dist = diff.distance.clamp(1.0, double.infinity);
    final normal = Offset(diff.dx / dist, diff.dy / dist);
    final midpoint = Offset(
      (corner.dx + dragged.dx) * 0.5,
      (corner.dy + dragged.dy) * 0.5,
    );

    final rectPoly = <Offset>[
      Offset.zero,
      Offset(w, 0),
      Offset(w, h),
      Offset(0, h),
    ];

    // Front visible page: half-plane (P - midpoint) · normal <= 0
    final front = _clipPolygonHalfPlane(rectPoly, midpoint, normal, keepNegative: true);

    // Peeled corner region: half-plane (P - midpoint) · normal >= 0
    final peeled = _clipPolygonHalfPlane(rectPoly, midpoint, normal, keepNegative: false);

    // Reflect peeled vertices across the fold line to get the curled back-side flap
    final back = peeled.map((pt) {
      final rel = pt - midpoint;
      final d = rel.dx * normal.dx + rel.dy * normal.dy;
      return Offset(pt.dx - 2 * d * normal.dx, pt.dy - 2 * d * normal.dy);
    }).toList();

    return _CornerCurlGeometry(
      frontPolygon: front,
      backPolygon: back,
      foldPoint: midpoint,
      normal: normal,
      progress: p,
    );
  }

  /// Sutherland-Hodgman polygon clipping against line `(P - origin) · normal = 0`.
  static List<Offset> _clipPolygonHalfPlane(
    List<Offset> poly,
    Offset origin,
    Offset normal, {
    required bool keepNegative,
  }) {
    if (poly.isEmpty) return const [];
    final out = <Offset>[];
    double signedDist(Offset pt) {
      final d = (pt.dx - origin.dx) * normal.dx + (pt.dy - origin.dy) * normal.dy;
      return keepNegative ? -d : d;
    }

    for (var i = 0; i < poly.length; i++) {
      final a = poly[i];
      final b = poly[(i + 1) % poly.length];
      final da = signedDist(a);
      final db = signedDist(b);
      final insideA = da >= 0;
      final insideB = db >= 0;

      if (insideA && insideB) {
        out.add(b);
      } else if (insideA && !insideB) {
        final t = da / (da - db);
        out.add(Offset(a.dx + (b.dx - a.dx) * t, a.dy + (b.dy - a.dy) * t));
      } else if (!insideA && insideB) {
        final t = da / (da - db);
        out.add(Offset(a.dx + (b.dx - a.dx) * t, a.dy + (b.dy - a.dy) * t));
        out.add(b);
      }
    }
    return out;
  }
}

class _PolygonClipper extends CustomClipper<Path> {
  const _PolygonClipper(this.points);
  final List<Offset> points;

  @override
  Path getClip(Size size) {
    final path = Path();
    if (points.isEmpty) return path;
    path.moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant _PolygonClipper oldClipper) => true;
}

class _CornerCurlPainter extends CustomPainter {
  const _CornerCurlPainter({
    required this.geom,
    required this.paperColor,
    required this.isDarkPaper,
  });

  final _CornerCurlGeometry geom;
  final Color paperColor;
  final bool isDarkPaper;

  @override
  void paint(Canvas canvas, Size size) {
    if (geom.backPolygon.length < 3) return;

    final backPath = Path()
      ..moveTo(geom.backPolygon.first.dx, geom.backPolygon.first.dy);
    for (var i = 1; i < geom.backPolygon.length; i++) {
      backPath.lineTo(geom.backPolygon[i].dx, geom.backPolygon[i].dy);
    }
    backPath.close();

    // 1. Drop shadow cast by curled flap onto the revealed next page
    canvas.drawShadow(
      backPath,
      Colors.black.withValues(alpha: isDarkPaper ? 0.65 : 0.42),
      14.0,
      true,
    );

    // 2. Folded back-side paper fill with cylindrical crease gradient
    final creaseStart = geom.foldPoint;
    final creaseEnd = Offset(
      geom.foldPoint.dx - geom.normal.dx * (size.width * 0.45),
      geom.foldPoint.dy - geom.normal.dy * (size.width * 0.45),
    );
    final backBase = isDarkPaper
        ? Color.lerp(paperColor, Colors.white, 0.10)!
        : Color.lerp(paperColor, const Color(0xFFD6C8B0), 0.35)!;
    final backHighlight = isDarkPaper
        ? Color.lerp(paperColor, Colors.white, 0.20)!
        : Color.lerp(paperColor, Colors.white, 0.55)!;
    final backCreaseDark = isDarkPaper
        ? Colors.black.withValues(alpha: 0.72)
        : const Color(0xFFB5A38A);

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.center,
        end: Alignment.centerLeft,
        colors: [backCreaseDark, backHighlight, backBase],
        stops: const [0.0, 0.24, 1.0],
      ).createShader(Rect.fromPoints(creaseStart, creaseEnd));

    canvas.drawPath(backPath, fillPaint);

    // 3. Subtle crisp border along the curled paper edge
    final strokePaint = Paint()
      ..color = (isDarkPaper ? Colors.white : Colors.black)
          .withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(backPath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _CornerCurlPainter oldDelegate) => true;
}
