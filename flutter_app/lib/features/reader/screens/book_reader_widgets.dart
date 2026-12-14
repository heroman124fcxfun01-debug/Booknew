part of 'book_reader_screen.dart';

class _RoundHudButton extends StatelessWidget {
  const _RoundHudButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.ink,
    required this.surface,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color ink;
  final Color surface;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: NeoDropletButton(
          icon: icon, onTap: onTap, size: 46, iconColor: ink),
    );
  }
}

/// Thanh tua trang giọt nước. Phải nhấn giữ rồi mới kéo được để khỏi chạm nhầm.
class _PageScrubber extends StatefulWidget {
  const _PageScrubber({
    required this.value,
    required this.max,
    required this.total,
    required this.ink,
    required this.onDrag,
    required this.onRelease,
  });

  final int value;
  final int max;
  final int total;
  final Color ink;
  final ValueChanged<int>? onDrag;
  final ValueChanged<int> onRelease;

  @override
  State<_PageScrubber> createState() => _PageScrubberState();
}

class _PageScrubberState extends State<_PageScrubber> {
  static const double _thumb = 20;

  /// Giá trị đang kéo; null khi không giữ.
  int? _drag;
  int _start = 0;

  void _end() {
    final v = _drag;
    if (v == null) return;
    setState(() => _drag = null);
    widget.onRelease(v);
  }

  @override
  Widget build(BuildContext context) {
    final held = _drag != null;
    final shown = (_drag ?? widget.value).clamp(0, widget.max).toInt();
    final frac = widget.max <= 0 ? 0.0 : shown / widget.max;

    return SizedBox(
      height: 36,
      child: Center(
        child: SizedBox(
          height: 27,
          child: NeoLiquidGlassDropletPill(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final span = math.max(1.0, box.maxWidth - _thumb);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          // Chạm hay vuốt nhanh không làm gì cả.
                          onTap: () {},
                          onHorizontalDragStart: (_) {},
                          onLongPressStart: (_) {
                            HapticFeedback.mediumImpact();
                            _start = widget.value;
                            setState(() => _drag = _start);
                          },
                          onLongPressMoveUpdate: (d) {
                            final next = (_start +
                                    d.offsetFromOrigin.dx / span * widget.max)
                                .round()
                                .clamp(0, widget.max)
                                .toInt();
                            if (next == _drag) return;
                            setState(() => _drag = next);
                            widget.onDrag?.call(next);
                          },
                          onLongPressEnd: (_) => _end(),
                          onLongPressCancel: _end,
                          child: Stack(
                            alignment: Alignment.centerLeft,
                            children: [
                              const SizedBox.expand(),
                              Container(
                                height: 4,
                                decoration: BoxDecoration(
                                  color: widget.ink.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                              Container(
                                height: 4,
                                width: _thumb / 2 + span * frac,
                                decoration: BoxDecoration(
                                  color: BooknewColors.cobaltBlue
                                      .withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                              Positioned(
                                left: span * frac,
                                child: AnimatedScale(
                                  scale: held ? 1.3 : 1,
                                  duration: const Duration(milliseconds: 160),
                                  curve: Curves.easeOutBack,
                                  child: const SizedBox(
                                    width: _thumb,
                                    height: _thumb,
                                    child: NeoLiquidGlassDropletPill(
                                        child: SizedBox.expand()),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${shown + 1}/${widget.total}',
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: widget.ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Subtle procedural paper fiber texture painter for authentic book surface feel.
class _PaperGrainPainter extends CustomPainter {
  const _PaperGrainPainter({required this.isDark});
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(42);
    final paint = Paint()
      ..color = (isDark ? Colors.white : const Color(0xFF5A4632))
          .withValues(alpha: isDark ? 0.025 : 0.032)
      ..strokeWidth = 1.0;
    const count = 260;
    for (var i = 0; i < count; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      final len = 2.0 + rng.nextDouble() * 5.0;
      canvas.drawLine(Offset(x, y), Offset(x + len, y + 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PaperGrainPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
