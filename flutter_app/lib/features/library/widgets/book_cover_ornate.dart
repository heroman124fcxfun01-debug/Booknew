import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/library_models.dart';

/// 15 mẫu bìa hoa văn, vẽ hoàn toàn bằng mã trên khung 200x290.
/// Năm mẫu "khung vàng" phủ lên ảnh bìa cũ, mười mẫu còn lại tự vẽ cả nền.
class OrnateCover extends StatelessWidget {
  const OrnateCover({
    super.key,
    required this.template,
    required this.title,
    required this.author,
    required this.accent,
    this.image,
  });

  final BookCoverTemplate template;
  final String title;
  final String author;
  final Color accent;
  final Widget? image;

  @override
  Widget build(BuildContext context) {
    final t = template;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (t.keepsImage) ...[
          image ?? ColoredBox(color: t.swatch),
          // Làm tối mép và chân ảnh để hoa văn, chữ nổi lên.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.center,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xB3000000)],
              ),
            ),
          ),
        ],
        CustomPaint(painter: _OrnatePainter(t, accent)),
        _text(t),
      ],
    );
  }

  /// Ô chữ đặt đúng chỗ hoa văn chừa lại cho từng mẫu.
  Widget _text(BookCoverTemplate t) {
    var area = const Rect.fromLTWH(28, 96, 144, 110);
    var family = 'EBGaramond';
    var size = 23.0;
    var color = Color.lerp(accent, Colors.white, 0.45)!;
    var authorColor = Colors.white70;
    Color? plate;
    Color? plateBorder;
    var shadows = const <Shadow>[
      Shadow(color: Color(0xCC000000), blurRadius: 3, offset: Offset(0, 1.5)),
    ];
    var upper = false;
    switch (t) {
      case BookCoverTemplate.goldFiligree:
      case BookCoverTemplate.decoFrame:
        area = const Rect.fromLTWH(30, 190, 140, 70);
        plate = const Color(0xD9120E0A);
        plateBorder = accent;
        size = 18;
      case BookCoverTemplate.baroque:
        area = const Rect.fromLTWH(34, 188, 132, 68);
        plate = t.swatch.withValues(alpha: 0.9);
        plateBorder = accent;
        size = 18;
      case BookCoverTemplate.sealFrame:
        area = const Rect.fromLTWH(26, 198, 148, 64);
        plate = const Color(0xE6F4E7C8);
        plateBorder = const Color(0xFF9E1B16);
        color = const Color(0xFF5A130F);
        authorColor = const Color(0xFF5A130F);
        shadows = const [];
        size = 18;
      case BookCoverTemplate.neonFrame:
        area = const Rect.fromLTWH(22, 196, 156, 66);
        family = 'BeVietnamPro';
        size = 18;
        upper = true;
        color = Colors.white;
        shadows = [
          const Shadow(color: Color(0xFFFF2BD6), offset: Offset(-2, 0)),
          const Shadow(color: Color(0xFF00F0FF), offset: Offset(2, 0)),
          Shadow(color: accent, blurRadius: 12),
        ];
      case BookCoverTemplate.cyberpunk:
        area = const Rect.fromLTWH(18, 26, 164, 112);
        family = 'BeVietnamPro';
        size = 24;
        upper = true;
        color = const Color(0xFFFCEE0A);
        authorColor = const Color(0xFF00F0FF);
        shadows = const [
          Shadow(color: Color(0xFFFF2BD6), offset: Offset(-2.5, 1)),
          Shadow(color: Color(0xFF00F0FF), offset: Offset(2.5, -1)),
        ];
      case BookCoverTemplate.royalCrest:
        area = const Rect.fromLTWH(30, 112, 140, 118);
      case BookCoverTemplate.imperial:
        area = const Rect.fromLTWH(46, 74, 108, 144);
        plate = const Color(0xF2F6E3B0);
        plateBorder = accent;
        color = const Color(0xFF7A0F0B);
        authorColor = const Color(0xFF7A0F0B);
        shadows = const [];
      case BookCoverTemplate.lotus:
        area = const Rect.fromLTWH(28, 40, 144, 124);
      case BookCoverTemplate.galaxy:
        area = const Rect.fromLTWH(24, 150, 152, 108);
        color = Colors.white;
        shadows = [Shadow(color: accent, blurRadius: 10)];
      case BookCoverTemplate.artNouveau:
        area = const Rect.fromLTWH(40, 78, 120, 130);
        color = const Color(0xFF2F4A34);
        authorColor = const Color(0xFF6B4A2B);
        shadows = const [];
      case BookCoverTemplate.sakura:
        area = const Rect.fromLTWH(30, 128, 140, 120);
        color = const Color(0xFF7A2240);
        authorColor = const Color(0xFF7A2240);
        shadows = const [];
      case BookCoverTemplate.gothic:
        area = const Rect.fromLTWH(40, 92, 120, 140);
      case BookCoverTemplate.steampunk:
        area = const Rect.fromLTWH(34, 96, 132, 104);
        plate = const Color(0xF22A1B10);
        plateBorder = accent;
      case BookCoverTemplate.mandala:
        area = const Rect.fromLTWH(22, 196, 156, 76);
        size = 20;
      default:
        break;
    }
    return Positioned.fromRect(
      rect: area,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Container(
            width: area.width,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: plate == null
                ? null
                : BoxDecoration(
                    color: plate,
                    border: Border.all(color: plateBorder ?? accent, width: 1.6),
                    borderRadius: BorderRadius.circular(6),
                  ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  upper ? title.toUpperCase() : title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: family,
                    fontSize: size,
                    height: 1.18,
                    fontWeight: FontWeight.w800,
                    color: color,
                    shadows: shadows,
                  ),
                ),
                if (author.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: family, fontSize: 11, color: authorColor),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OrnatePainter extends CustomPainter {
  _OrnatePainter(this.t, this.accent);

  final BookCoverTemplate t;
  final Color accent;

  static const _w = 200.0;
  static const _h = 290.0;
  static const _all = Rect.fromLTWH(0, 0, _w, _h);

  /// Nét mạ vàng: chuyển sắc sáng - tối cho giống ép kim.
  Paint _foil(double width, {bool fill = false}) => Paint()
    ..style = fill ? PaintingStyle.fill : PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.lerp(accent, Colors.white, 0.55)!,
        accent,
        Color.lerp(accent, Colors.black, 0.3)!,
        Color.lerp(accent, Colors.white, 0.35)!,
      ],
    ).createShader(_all);

  Paint _line(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..color = color;

  Paint _solid(Color color) => Paint()..color = color;

  void _background(Canvas c, List<Color> colors) => c.drawRect(
        _all,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ).createShader(_all),
      );

  /// Vẽ một hoa văn góc rồi lật sang ba góc còn lại.
  void _corners(Canvas c, void Function() draw) {
    for (final (sx, sy) in const [(1.0, 1.0), (-1.0, 1.0), (1.0, -1.0), (-1.0, -1.0)]) {
      c.save();
      c.translate(sx < 0 ? _w : 0, sy < 0 ? _h : 0);
      c.scale(sx, sy);
      draw();
      c.restore();
    }
  }

  void _frame(Canvas c, double inset, double width, [double radius = 0]) =>
      c.drawRRect(
          RRect.fromRectAndRadius(_all.deflate(inset), Radius.circular(radius)),
          _foil(width));

  /// Đường xoắn ốc nhỏ dần, nền tảng của hoa văn cuộn.
  Path _curl(Offset center, double radius, double start, double turns) {
    final path = Path();
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final k = i / steps;
      final a = start + turns * 2 * math.pi * k;
      final r = radius * (1 - k * 0.82);
      final p = center + Offset(math.cos(a), math.sin(a)) * r;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path;
  }

  void _diamond(Canvas c, Offset o, double r, Paint paint) => c.drawPath(
        Path()
          ..moveTo(o.dx, o.dy - r)
          ..lineTo(o.dx + r, o.dy)
          ..lineTo(o.dx, o.dy + r)
          ..lineTo(o.dx - r, o.dy)
          ..close(),
        paint,
      );

  void _petal(Canvas c, Offset o, double angle, double length, double width, Paint paint) {
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(angle);
    c.drawPath(
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(width, -length * 0.45, 0, -length)
        ..quadraticBezierTo(-width, -length * 0.45, 0, 0),
      paint,
    );
    c.restore();
  }

  /// Đường viền chữ triện (hồi văn) dọc bốn cạnh.
  void _meander(Canvas c, double inset, Paint paint) {
    const s = 10.0;
    void run(Offset from, double angle, double length) {
      c.save();
      c.translate(from.dx, from.dy);
      c.rotate(angle);
      final n = (length / s).floor();
      final pad = (length - n * s) / 2;
      for (var i = 0; i < n; i++) {
        final x = pad + i * s;
        c.drawPath(
          Path()
            ..moveTo(x, 7)
            ..lineTo(x, 0)
            ..lineTo(x + 8, 0)
            ..lineTo(x + 8, 5)
            ..lineTo(x + 3, 5)
            ..lineTo(x + 3, 2.5)
            ..lineTo(x + 5.5, 2.5),
          paint,
        );
      }
      c.restore();
    }

    run(Offset(inset, inset), 0, _w - inset * 2);
    run(Offset(_w - inset, inset), math.pi / 2, _h - inset * 2);
    run(Offset(_w - inset, _h - inset), math.pi, _w - inset * 2);
    run(Offset(inset, _h - inset), -math.pi / 2, _h - inset * 2);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _w, size.height / _h);
    canvas.clipRect(_all);
    switch (t) {
      case BookCoverTemplate.goldFiligree:
        _goldFiligree(canvas);
      case BookCoverTemplate.baroque:
        _baroque(canvas);
      case BookCoverTemplate.decoFrame:
        _deco(canvas);
      case BookCoverTemplate.sealFrame:
        _seal(canvas);
      case BookCoverTemplate.neonFrame:
        _neon(canvas);
      case BookCoverTemplate.cyberpunk:
        _cyberpunk(canvas);
      case BookCoverTemplate.royalCrest:
        _royalCrest(canvas);
      case BookCoverTemplate.imperial:
        _imperial(canvas);
      case BookCoverTemplate.lotus:
        _lotus(canvas);
      case BookCoverTemplate.galaxy:
        _galaxy(canvas);
      case BookCoverTemplate.artNouveau:
        _artNouveau(canvas);
      case BookCoverTemplate.sakura:
        _sakura(canvas);
      case BookCoverTemplate.gothic:
        _gothic(canvas);
      case BookCoverTemplate.steampunk:
        _steampunk(canvas);
      case BookCoverTemplate.mandala:
        _mandala(canvas);
      default:
        break;
    }
    canvas.restore();
  }

  void _goldFiligree(Canvas c) {
    _frame(c, 7, 2.4, 3);
    _frame(c, 12, 0.9, 2);
    _corners(c, () {
      c.drawPath(_curl(const Offset(27, 27), 13, math.pi, 1.6), _foil(1.6));
      c.drawPath(_curl(const Offset(50, 19), 7, math.pi / 2, -1.4), _foil(1.2));
      c.drawPath(_curl(const Offset(19, 50), 7, 0, 1.4), _foil(1.2));
      c.drawPath(
          Path()
            ..moveTo(14, 66)
            ..quadraticBezierTo(16, 16, 66, 14),
          _foil(0.9));
      _diamond(c, const Offset(14, 14), 4, _foil(0, fill: true));
    });
    for (final y in const [12.0, _h - 12]) {
      _diamond(c, Offset(_w / 2, y), 5, _foil(0, fill: true));
      for (final dx in const [-11.0, 11.0]) {
        c.drawCircle(Offset(_w / 2 + dx, y), 1.8, _foil(0, fill: true));
      }
    }
  }

  void _baroque(Canvas c) {
    _frame(c, 5, 4);
    _frame(c, 11, 1);
    _corners(c, () {
      c.drawPath(_curl(const Offset(30, 30), 18, -math.pi / 2, -1.7), _foil(3));
      c.drawPath(_curl(const Offset(60, 20), 9, math.pi, 1.5), _foil(2));
      c.drawPath(_curl(const Offset(20, 60), 9, -math.pi / 2, -1.5), _foil(2));
      for (var i = 0; i < 4; i++) {
        _petal(c, const Offset(12, 12), math.pi * (0.55 + i * 0.13), 24 - i * 2,
            5, _foil(0, fill: true));
      }
    });
    // Huy hiệu quạt đỉnh bìa.
    for (var i = -4; i <= 4; i++) {
      _petal(c, const Offset(_w / 2, 30), i * 0.3, 20 - i.abs() * 1.6, 4,
          _foil(0, fill: true));
    }
    c.drawCircle(const Offset(_w / 2, 32), 5, _foil(0, fill: true));
  }

  void _deco(Canvas c) {
    _frame(c, 7, 2);
    _corners(c, () {
      for (var i = 0; i < 3; i++) {
        final d = 13.0 + i * 5;
        c.drawPath(
          Path()
            ..moveTo(d, 62 - i * 9)
            ..lineTo(d, d)
            ..lineTo(62 - i * 9, d),
          _foil(1.3),
        );
      }
    });
    for (final (y, dir) in const [(13.0, 1.0), (_h - 13, -1.0)]) {
      for (var i = -3; i <= 3; i++) {
        final a = i * 0.36;
        c.drawLine(Offset(_w / 2, y),
            Offset(_w / 2 + math.sin(a) * 30, y + math.cos(a) * 30 * dir), _foil(1.1));
      }
      for (final r in const [12.0, 31.0]) {
        c.drawArc(Rect.fromCircle(center: Offset(_w / 2, y), radius: r),
            dir > 0 ? 0.25 : math.pi + 0.25, math.pi - 0.5, false, _foil(1.3));
      }
    }
  }

  void _seal(Canvas c) {
    c.drawRect(_all.deflate(9), _line(const Color(0xE69E1B16), 16));
    _frame(c, 1.5, 2);
    _meander(c, 5.5, _foil(1.3));
    _frame(c, 18, 1.4);
    // Ấn đỏ góc trên.
    final seal = RRect.fromRectAndRadius(
        const Rect.fromLTWH(148, 28, 26, 34), const Radius.circular(4));
    c.drawRRect(seal, _solid(const Color(0xFFB3201A)));
    final ink = _line(const Color(0xFFF6E7C5), 1.6);
    c.drawRect(const Rect.fromLTWH(152, 32, 18, 26), ink);
    for (final y in const [39.0, 45.0, 51.0]) {
      c.drawLine(Offset(156, y), Offset(166, y), ink);
    }
    c.drawLine(const Offset(161, 35), const Offset(161, 55), ink);
  }

  void _neon(Canvas c) {
    const cyan = Color(0xFF00F0FF);
    const pink = Color(0xFFFF2BD6);
    final scan = _solid(const Color(0x22000000));
    for (var y = 0.0; y < _h; y += 4) {
      c.drawRect(Rect.fromLTWH(0, y, _w, 1.4), scan);
    }
    final border = Path()
      ..moveTo(22, 8)
      ..lineTo(_w - 8, 8)
      ..lineTo(_w - 8, _h - 26)
      ..lineTo(_w - 26, _h - 8)
      ..lineTo(8, _h - 8)
      ..lineTo(8, 22)
      ..close();
    c.drawPath(
        border,
        _line(accent.withValues(alpha: 0.55), 6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    c.drawPath(border, _line(accent, 1.8));
    c.drawLine(const Offset(2, 40), const Offset(2, 130), _line(pink, 3));
    c.drawLine(const Offset(_w - 2, 160), const Offset(_w - 2, 240), _line(cyan, 3));
    for (var i = 0; i < 5; i++) {
      c.drawRect(Rect.fromLTWH(20 + i * 9.0, 16, 6, 3), _solid(i.isEven ? pink : cyan));
    }
    c.drawLine(const Offset(18, 268), const Offset(120, 268), _line(pink, 2));
  }

  void _cyberpunk(Canvas c) {
    const cyan = Color(0xFF00F0FF);
    const pink = Color(0xFFFF2BD6);
    _background(c, const [Color(0xFF0B0221), Color(0xFF240A45), Color(0xFF07010F)]);
    // Mặt trời sọc ngang.
    const sun = Offset(_w / 2, 196);
    c.save();
    c.clipRect(const Rect.fromLTWH(0, 0, _w, 206));
    c.drawCircle(
        sun,
        56,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFCEE0A), pink],
          ).createShader(Rect.fromCircle(center: sun, radius: 56)));
    for (var i = 0; i < 7; i++) {
      c.drawRect(Rect.fromLTWH(0, 170 + i * 8.0, _w, 1.2 + i * 0.55),
          _solid(const Color(0xFF1A0736)));
    }
    c.restore();
    // Dãy nhà và lưới phối cảnh.
    const heights = <double>[30.0, 52, 24, 40, 18, 16, 20, 46, 28, 58, 34];
    for (var i = 0; i < heights.length; i++) {
      final r = Rect.fromLTWH(i * 19.0 - 2, 208 - heights[i], 17, heights[i]);
      c.drawRect(r, _solid(const Color(0xFF0A0118)));
      c.drawLine(r.topLeft, r.topRight, _line(cyan, 1));
      for (var y = r.top + 6; y < r.bottom - 4; y += 8) {
        c.drawRect(Rect.fromLTWH(r.left + 4 + (i % 3) * 3.0, y, 3, 2.5), _solid(pink));
      }
    }
    final grid = _line(cyan.withValues(alpha: 0.7), 0.9);
    c.drawLine(const Offset(0, 208), const Offset(_w, 208), _line(pink, 2));
    for (var i = -6; i <= 6; i++) {
      c.drawLine(Offset(_w / 2 + i * 9.0, 208), Offset(_w / 2 + i * 40.0, _h), grid);
    }
    for (final y in const <double>[216.0, 227, 242, 262, 288]) {
      c.drawLine(Offset(0, y), Offset(_w, y), grid);
    }
    // Vạch mạch điện hai góc.
    final wire = _line(accent, 1.4);
    c.drawPath(Path()..moveTo(0, 20)..lineTo(40, 20)..lineTo(50, 10)..lineTo(120, 10), wire);
    c.drawPath(Path()..moveTo(_w, 148)..lineTo(176, 148)..lineTo(166, 158)..lineTo(150, 158), wire);
    for (final p in const [Offset(120, 10), Offset(150, 158)]) {
      c.drawCircle(p, 2.6, _solid(accent));
    }
  }

  void _royalCrest(Canvas c) {
    _background(c, const [Color(0xFF14264F), Color(0xFF0A1230)]);
    // Hoa văn gấm lặp lại mờ phía sau.
    final damask = _line(accent.withValues(alpha: 0.16), 1);
    for (var row = 0; row < 10; row++) {
      for (var col = 0; col < 7; col++) {
        final o = Offset(col * 34.0 + (row.isOdd ? 17 : 0), row * 32.0);
        _diamond(c, o, 9, damask);
        for (var k = 0; k < 4; k++) {
          _petal(c, o, k * math.pi / 2, 15, 5, damask);
        }
      }
    }
    _frame(c, 8, 2.6);
    _frame(c, 14, 1);
    _corners(c, () {
      c.drawPath(_curl(const Offset(27, 27), 11, math.pi, 1.5), _foil(1.5));
      _diamond(c, const Offset(14, 14), 5, _foil(0, fill: true));
    });
    // Vương miện.
    c.drawPath(
      Path()
        ..moveTo(70, 88)
        ..lineTo(66, 52)
        ..lineTo(84, 68)
        ..lineTo(100, 40)
        ..lineTo(116, 68)
        ..lineTo(134, 52)
        ..lineTo(130, 88)
        ..close(),
      _foil(0, fill: true),
    );
    c.drawRect(const Rect.fromLTWH(70, 92, 60, 7), _foil(0, fill: true));
    for (final p in const [Offset(66, 49), Offset(100, 36), Offset(134, 49)]) {
      c.drawCircle(p, 4, _foil(0, fill: true));
    }
    for (final x in const [85.0, 100.0, 115.0]) {
      c.drawCircle(Offset(x, 80), 3, _solid(const Color(0xFFB3202A)));
    }
    // Nhành nguyệt quế dưới chân.
    for (final side in const [-1.0, 1.0]) {
      for (var i = 0; i < 6; i++) {
        final o = Offset(_w / 2 + side * (8 + i * 9.0), 252 - i * i * 0.7);
        _petal(c, o, side * (0.7 + i * 0.08), 12, 4, _foil(0, fill: true));
        _petal(c, o, side * (2.3 + i * 0.05), 10, 3.5, _foil(0, fill: true));
      }
    }
    _diamond(c, const Offset(_w / 2, 254), 5, _foil(0, fill: true));
  }

  void _cloud(Canvas c, Offset o, double s) {
    final paint = _foil(1.6);
    c.drawPath(_curl(o, 9 * s, math.pi / 2, 1.5), paint);
    c.drawPath(_curl(o + Offset(17 * s, -4 * s), 11 * s, math.pi / 2, -1.5), paint);
    c.drawPath(_curl(o + Offset(33 * s, 1 * s), 7 * s, math.pi / 2, -1.4), paint);
    c.drawPath(
        Path()
          ..moveTo(o.dx - 12 * s, o.dy + 11 * s)
          ..quadraticBezierTo(o.dx + 16 * s, o.dy + 6 * s, o.dx + 46 * s, o.dy + 10 * s),
        paint);
  }

  void _imperial(Canvas c) {
    _background(c, const [Color(0xFFA3150F), Color(0xFF5C0705)]);
    _frame(c, 3, 2.4);
    _meander(c, 8, _foil(1.2));
    _frame(c, 20, 1.2);
    _cloud(c, const Offset(34, 46), 1.1);
    _cloud(c, const Offset(120, 52), 0.85);
    _cloud(c, const Offset(30, 236), 0.85);
    _cloud(c, const Offset(108, 244), 1.15);
    // Sóng nước chân bìa.
    for (var row = 0; row < 2; row++) {
      for (var i = 0; i < 8; i++) {
        final o = Offset(30 + i * 20.0 + row * 10, 262 + row * 6.0);
        for (final r in const [9.0, 5.0]) {
          c.drawArc(Rect.fromCircle(center: o, radius: r), math.pi, math.pi, false,
              _foil(0.9));
        }
      }
    }
  }

  void _lotus(Canvas c) {
    _background(c, const [Color(0xFF06343A), Color(0xFF0B4F4A), Color(0xFF04232A)]);
    _frame(c, 8, 1.8, 14);
    _frame(c, 13, 0.8, 11);
    // Vầng trăng sau hoa.
    c.drawCircle(const Offset(_w / 2, 206), 46, _solid(accent.withValues(alpha: 0.14)));
    c.drawCircle(const Offset(_w / 2, 206), 46, _foil(0.9));
    const base = Offset(_w / 2, 236);
    for (final (angle, length) in const [
      (-1.35, 54.0), (1.35, 54.0), (-0.92, 62.0), (0.92, 62.0),
      (-0.46, 68.0), (0.46, 68.0), (0.0, 74.0),
    ]) {
      _petal(c, base, angle, length, 17, _solid(const Color(0xFF0B4A47)));
      _petal(c, base, angle, length, 17, _foil(1.5));
      _petal(c, base, angle, length * 0.68, 8, _foil(0.7));
    }
    // Lá và gợn nước.
    for (var i = 0; i < 4; i++) {
      final half = 70.0 - i * 15;
      final y = 244 + i * 8.0;
      c.drawPath(
          Path()
            ..moveTo(_w / 2 - half, y)
            ..quadraticBezierTo(_w / 2, y + 7, _w / 2 + half, y),
          _foil(1.1));
    }
    _diamond(c, const Offset(_w / 2, 26), 5, _foil(0, fill: true));
    for (final side in const [-1.0, 1.0]) {
      c.drawLine(Offset(_w / 2 + side * 10, 26), Offset(_w / 2 + side * 52, 26), _foil(0.9));
    }
  }

  void _galaxy(Canvas c) {
    _background(c, const [Color(0xFF05061A), Color(0xFF17114A), Color(0xFF2B0F3F)]);
    for (final (o, r, color) in const [
      (Offset(60, 80), 80.0, Color(0x553B5BFF)),
      (Offset(150, 150), 90.0, Color(0x44C13BFF)),
      (Offset(40, 230), 70.0, Color(0x332AD1C9)),
    ]) {
      c.drawCircle(
          o,
          r,
          Paint()
            ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
                .createShader(Rect.fromCircle(center: o, radius: r)));
    }
    final random = math.Random(7);
    for (var i = 0; i < 120; i++) {
      c.drawCircle(
        Offset(random.nextDouble() * _w, random.nextDouble() * _h),
        random.nextDouble() * 1.1 + 0.2,
        _solid(Colors.white.withValues(alpha: 0.35 + random.nextDouble() * 0.6)),
      );
    }
    // Trăng khuyết.
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: const Offset(100, 78), radius: 34)),
      Path()..addOval(Rect.fromCircle(center: const Offset(116, 68), radius: 31)),
    );
    c.drawPath(moon, _foil(0, fill: true));
    // Quỹ đạo và chòm sao.
    c.drawOval(Rect.fromCircle(center: const Offset(100, 80), radius: 52),
        _foil(0.8));
    const stars = [
      Offset(34, 40), Offset(58, 26), Offset(92, 36), Offset(132, 22),
      Offset(170, 46), Offset(160, 108),
    ];
    for (var i = 1; i < stars.length; i++) {
      c.drawLine(stars[i - 1], stars[i], _line(accent.withValues(alpha: 0.6), 0.7));
    }
    for (final s in stars) {
      _diamond(c, s, 3.6, _foil(0, fill: true));
    }
    _frame(c, 8, 1.1, 6);
  }

  void _artNouveau(Canvas c) {
    _background(c, const [Color(0xFFF5EBD3), Color(0xFFE6D3AE)]);
    _frame(c, 6, 2.4, 4);
    c.drawPath(
      Path()
        ..moveTo(32, 266)
        ..lineTo(32, 100)
        ..arcToPoint(const Offset(168, 100), radius: const Radius.circular(68))
        ..lineTo(168, 266)
        ..close(),
      _foil(2),
    );
    const stem = Color(0xFF4E6B3E);
    for (final side in const [-1.0, 1.0]) {
      c.save();
      c.translate(_w / 2, 0);
      c.scale(side, 1);
      final vine = Path()
        ..moveTo(6, 276)
        ..cubicTo(70, 268, 96, 226, 78, 190)
        ..cubicTo(62, 156, 94, 130, 82, 98)
        ..cubicTo(74, 66, 52, 44, 14, 30);
      c.drawPath(vine, _line(stem, 2.2));
      for (final metric in vine.computeMetrics()) {
        var i = 0;
        for (var d = 16.0; d < metric.length - 10; d += 24, i++) {
          final tangent = metric.getTangentForOffset(d)!;
          final a = math.atan2(tangent.vector.dy, tangent.vector.dx);
          _petal(c, tangent.position, a + (i.isEven ? 0.6 : 2.5), 15, 6, _solid(stem));
        }
      }
      for (final o in const [Offset(80, 188), Offset(20, 30), Offset(56, 262)]) {
        for (var k = 0; k < 6; k++) {
          _petal(c, o, k * math.pi / 3, 12, 6, _solid(const Color(0xFFB5503C)));
        }
        c.drawCircle(o, 3.6, _foil(0, fill: true));
      }
      c.restore();
    }
  }

  void _blossom(Canvas c, Offset o, double r, double turn) {
    for (var k = 0; k < 5; k++) {
      final a = turn + k * 2 * math.pi / 5;
      _petal(c, o, a, r, r * 0.75, _solid(const Color(0xFFF08BAA)));
      _petal(c, o, a, r * 0.55, r * 0.3, _solid(const Color(0xFFFFD3DF)));
    }
    c.drawCircle(o, r * 0.18, _foil(0, fill: true));
  }

  void _sakura(Canvas c) {
    _background(c, const [Color(0xFFFFF1F3), Color(0xFFFFD9E2)]);
    c.drawCircle(const Offset(146, 62), 34, _solid(const Color(0xFFE9546B)));
    final branch = const Color(0xFF4A2A25);
    c.drawPath(
        Path()
          ..moveTo(-4, 30)
          ..cubicTo(50, 44, 66, 92, 132, 96),
        _line(branch, 5));
    c.drawPath(
        Path()
          ..moveTo(46, 52)
          ..quadraticBezierTo(66, 26, 98, 22),
        _line(branch, 2.6));
    c.drawPath(
        Path()
          ..moveTo(70, 76)
          ..quadraticBezierTo(62, 100, 40, 112),
        _line(branch, 2.2));
    for (final (o, r, turn) in const [
      (Offset(22, 38), 13.0, 0.3), (Offset(58, 58), 15.0, 1.1),
      (Offset(98, 22), 12.0, 0.7), (Offset(86, 86), 14.0, 0.1),
      (Offset(132, 96), 13.0, 0.9), (Offset(40, 112), 11.0, 0.5),
      (Offset(70, 28), 9.0, 0.2),
    ]) {
      _blossom(c, o, r, turn);
    }
    for (final (o, a) in const [
      (Offset(168, 140), 0.8), (Offset(24, 176), 2.2), (Offset(178, 232), 4.0),
      (Offset(48, 262), 5.1), (Offset(122, 270), 1.4), (Offset(150, 116), 3.3),
    ]) {
      _petal(c, o, a, 9, 6, _solid(const Color(0xFFF08BAA)));
    }
    _frame(c, 9, 1.4, 4);
    _frame(c, 13, 0.6, 3);
  }

  void _gothic(Canvas c) {
    _background(c, const [Color(0xFF17070B), Color(0xFF3A0A14), Color(0xFF0B0406)]);
    Path arch(double inset) => Path()
      ..moveTo(inset, _h - inset)
      ..lineTo(inset, 112)
      ..quadraticBezierTo(inset + 4, 44, _w / 2, inset)
      ..quadraticBezierTo(_w - inset - 4, 44, _w - inset, 112)
      ..lineTo(_w - inset, _h - inset)
      ..close();
    c.drawPath(arch(12), _foil(3));
    c.drawPath(arch(19), _foil(1));
    // Hoa thị cửa kính màu.
    const rose = Offset(_w / 2, 66);
    c.drawCircle(rose, 23, _solid(const Color(0xFF6E0F1F)));
    c.drawCircle(rose, 23, _foil(1.8));
    for (var k = 0; k < 8; k++) {
      final a = k * math.pi / 4;
      c.drawCircle(rose + Offset(math.cos(a), math.sin(a)) * 13, 7, _foil(0.9));
    }
    c.drawCircle(rose, 6, _foil(0, fill: true));
    // Chóp nhọn chân bìa.
    for (var i = 0; i < 5; i++) {
      final x = 40 + i * 30.0;
      c.drawPath(
          Path()
            ..moveTo(x - 11, 270)
            ..lineTo(x - 11, 254)
            ..quadraticBezierTo(x - 9, 242, x, 236)
            ..quadraticBezierTo(x + 9, 242, x + 11, 254)
            ..lineTo(x + 11, 270),
          _foil(1.2));
      _diamond(c, Offset(x, 252), 3.5, _solid(const Color(0xFFB3202A)));
    }
  }

  void _gear(Canvas c, Offset o, double r, int teeth) {
    final path = Path();
    for (var i = 0; i < teeth * 4; i++) {
      final a = i * 2 * math.pi / (teeth * 4);
      final radius = (i % 4 < 2) ? r : r * 0.83;
      final p = o + Offset(math.cos(a), math.sin(a)) * radius;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path
      ..close()
      ..addOval(Rect.fromCircle(center: o, radius: r * 0.55))
      ..fillType = PathFillType.evenOdd;
    c.drawPath(path, _foil(0, fill: true));
    for (var k = 0; k < 4; k++) {
      final a = k * math.pi / 4;
      final d = Offset(math.cos(a), math.sin(a)) * r * 0.56;
      c.drawLine(o - d, o + d, _foil(r * 0.08));
    }
    c.drawCircle(o, r * 0.17, _foil(0, fill: true));
  }

  void _steampunk(Canvas c) {
    _background(c, const [Color(0xFF4A2E18), Color(0xFF241408)]);
    _gear(c, const Offset(34, 34), 44, 14);
    _gear(c, const Offset(92, 56), 24, 10);
    _gear(c, const Offset(170, 244), 50, 16);
    _gear(c, const Offset(106, 254), 25, 10);
    _gear(c, const Offset(172, 40), 18, 9);
    c.drawPath(
        Path()
          ..moveTo(14, 110)
          ..lineTo(14, 230)
          ..lineTo(56, 272),
        _foil(4));
    _frame(c, 6, 2.2, 8);
    for (final x in const [13.0, _w - 13]) {
      for (var y = 13.0; y < _h; y += 33) {
        c.drawCircle(Offset(x, y), 2.4, _foil(0, fill: true));
      }
    }
  }

  void _mandala(Canvas c) {
    _background(c, const [Color(0xFF1C1145), Color(0xFF0E0926)]);
    const o = Offset(_w / 2, 108);
    void ring(int n, double from, double length, double width, Paint paint) {
      for (var i = 0; i < n; i++) {
        final a = i * 2 * math.pi / n;
        _petal(c, o + Offset(math.sin(a), -math.cos(a)) * from, a, length, width, paint);
      }
    }

    ring(24, 62, 20, 7, _foil(0.9));
    c.drawCircle(o, 62, _foil(1.4));
    ring(16, 36, 25, 11, _foil(1.2));
    for (var i = 0; i < 32; i++) {
      final a = i * math.pi / 16;
      c.drawCircle(o + Offset(math.cos(a), math.sin(a)) * 68, 1.3, _foil(0, fill: true));
    }
    c.drawCircle(o, 36, _foil(1.4));
    ring(12, 14, 21, 7, _foil(0, fill: true));
    c.drawCircle(o, 14, _solid(const Color(0xFF1C1145)));
    c.drawCircle(o, 14, _foil(1.6));
    ring(8, 0, 11, 4, _foil(0, fill: true));
    _frame(c, 7, 1.6);
    _corners(c, () {
      for (final r in const [14.0, 22.0, 30.0]) {
        c.drawArc(Rect.fromCircle(center: const Offset(7, 7), radius: r), 0,
            math.pi / 2, false, _foil(0.9));
      }
    });
  }

  @override
  bool shouldRepaint(_OrnatePainter old) => old.t != t || old.accent != accent;
}
