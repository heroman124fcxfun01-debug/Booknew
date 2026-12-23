import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'liquid_glass.dart';

/// Tiêu đề trang dạng bảng hiệu treo: tấm nổi khối ôm sát chữ, cao gấp đôi
/// chữ, hai sợi dây treo lên đinh phía trên, đèn hắt chùm sáng từ trên xuống.
class HangingSign extends StatefulWidget {
  const HangingSign({
    super.key,
    required this.text,
    this.fontSize = 15.5,
    this.letterSpacing = -0.3,
    this.trailing,
  });

  /// Biểu tượng nằm gọn trong tấm bảng, cạnh chữ.
  final Widget? trailing;

  final String text;
  final double fontSize;
  final double letterSpacing;

  @override
  State<HangingSign> createState() => _HangingSignState();
}

class _HangingSignState extends State<HangingSign>
    with SingleTickerProviderStateMixin {
  static const _rope = 18.0;

  // Đèn bật sáng dần một lần lúc trang hiện ra.
  late final AnimationController _light = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..forward();

  @override
  void dispose() {
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final dark = neo.isDark;
    final ink = dark ? Colors.white : const Color(0xFF111118);
    final vPad = widget.fontSize * 0.55;
    final plate = Container(
      margin: const EdgeInsets.only(top: _rope),
      padding: EdgeInsets.fromLTRB(10, vPad + 3, 10, vPad),
      decoration:
          neoBoxDecoration(context, radius: 10, borderWidth: 1.8, shadowOffset: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              widget.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: widget.fontSize,
                fontWeight: FontWeight.w900,
                letterSpacing: widget.letterSpacing,
              ),
            ),
          ),
          if (widget.trailing != null) ...[
            const SizedBox(width: 8),
            widget.trailing!,
          ],
        ],
      ),
    );
    return RepaintBoundary(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Chùm sáng hắt từ trên xuống, nằm sau tấm bảng.
          Positioned.fill(
            child: IgnorePointer(
              child: FadeTransition(
                opacity: _light,
                child: CustomPaint(
                  painter: _LightPainter(
                      lampY: _rope + 6,
                      color: dark
                          ? Colors.white.withValues(alpha: 0.2)
                          : const Color(0xFFFFC94A).withValues(alpha: 0.38)),
                ),
              ),
            ),
          ),
          plate,
          // Đèn thanh nằm ngang trong tấm bảng, ánh sáng hắt xuống.
          Positioned.fill(
            child: IgnorePointer(
              child: FadeTransition(
                opacity: _light,
                child: CustomPaint(
                    painter: _LampPainter(lampY: _rope + 4, dark: dark)),
              ),
            ),
          ),
          // Hai dây treo và hai chiếc đinh.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: _rope + 4,
            child: IgnorePointer(
              child: CustomPaint(painter: _RopePainter(color: ink)),
            ),
          ),
        ],
      ),
    );
  }
}

class _RopePainter extends CustomPainter {
  _RopePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rope = Paint()
      ..color = color.withValues(alpha: 0.8)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final nail = Paint()..color = color;
    const inset = 18.0;
    for (final x in [inset, size.width - inset]) {
      canvas.drawLine(Offset(x, 3), Offset(x, size.height), rope);
      canvas.drawCircle(Offset(x, 3), 2.6, nail);
    }
  }

  @override
  bool shouldRepaint(_RopePainter o) => o.color != color;
}

class _LampPainter extends CustomPainter {
  _LampPainter({required this.lampY, required this.dark});
  final double lampY;
  final bool dark;

  static const _warm = Color(0xFFFFD58A);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width * 0.5;
    final x = (size.width - w) / 2;
    final body = Rect.fromLTWH(x, lampY, w, 5);
    final tube = Rect.fromLTWH(x + 3, lampY + 3, w - 6, 2.4);
    // Quầng sáng quanh ống đèn.
    canvas.drawRRect(
      RRect.fromRectAndRadius(tube.inflate(2.5), const Radius.circular(4)),
      Paint()
        ..color = _warm.withValues(alpha: 0.9)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    // Ánh sáng loang xuống mặt bảng ngay dưới đèn.
    final wash = Rect.fromLTWH(x - 6, lampY + 5, w + 12, 22);
    canvas.drawRect(
      wash,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _warm.withValues(alpha: dark ? 0.32 : 0.45),
            _warm.withValues(alpha: 0),
          ],
        ).createShader(wash),
    );
    final housing = RRect.fromRectAndRadius(body, const Radius.circular(2.5));
    canvas.drawRRect(housing, Paint()..color = const Color(0xFF4A3B2E));
    canvas.drawRRect(
      housing,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = const Color(0xFFB99A6B),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(tube, const Radius.circular(1.2)),
      Paint()..color = const Color(0xFFFFF6DC),
    );
  }

  @override
  bool shouldRepaint(_LampPainter o) => o.lampY != lampY || o.dark != dark;
}

class _LightPainter extends CustomPainter {
  _LightPainter({required this.color, required this.lampY});
  final Color color;
  final double lampY;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final lampW = size.width * 0.5;
    final spread = 22.0;
    final path = Path()
      ..moveTo((size.width - lampW) / 2, lampY + 4)
      ..lineTo((size.width + lampW) / 2, lampY + 4)
      ..lineTo(size.width + spread, size.height + 12)
      ..lineTo(-spread, size.height + 12)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(Rect.fromLTWH(0, lampY, size.width, size.height + 12))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  @override
  bool shouldRepaint(_LightPainter o) => o.color != color || o.lampY != lampY;
}

/// Dấu chấm than nhỏ bo tròn (không nổi khối) nằm trong bảng hiệu.
class SignInfoButton extends StatelessWidget {
  const SignInfoButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = context.neo.isDark ? Colors.white : const Color(0xFF111118);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: ink, width: 1.6),
        ),
        child: Icon(Icons.priority_high_rounded, size: 13, color: ink),
      ),
    );
  }
}
