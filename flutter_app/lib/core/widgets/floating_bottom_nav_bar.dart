import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'neo_liquid_droplet.dart';

enum AppMainTab {
  cleanbook('Cleanbook'),
  studio('Studio'),
  bookLibrary('Library'),
  macro('Macro'),
  wde('WDE');

  const AppMainTab(this.label);
  final String label;
}

/// Swiss Neo-Brutalist 3D Paper & Bookbinder Floating Pill Dock.
/// Features a full capsule dock, `1.5px` ink border, `3.5px` solid hard shadow,
/// and a gliding 3D sculpted liquid-glass droplet behind the selected tab.
class FloatingBottomNavBar extends StatefulWidget {
  const FloatingBottomNavBar({
    super.key,
    required this.selectedTab,
    required this.onSelectTab,
  });

  final AppMainTab selectedTab;
  final ValueChanged<AppMainTab> onSelectTab;

  @override
  State<FloatingBottomNavBar> createState() => _FloatingBottomNavBarState();
}

class _FloatingBottomNavBarState extends State<FloatingBottomNavBar> {
  AppMainTab? _pressedTab;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final tabs = AppMainTab.values;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 330),
            child: Padding(
              padding: const EdgeInsets.only(right: 3.5, bottom: 3.5),
              child: Container(
                height: 50,
                padding: const EdgeInsets.all(3.5),
                decoration: BoxDecoration(
                  color: neo.paperSurface,
                  borderRadius: BorderRadius.circular(neo.r(999)),
                  border: neo.borderW <= 0
                      ? null
                      : Border.all(color: neo.inkBorder, width: neo.borderW),
                  boxShadow: neo.isGoc
                      ? [
                          BoxShadow(
                            color: neo.hardShadow,
                            offset: const Offset(3.5, 3.5),
                            blurRadius: 0,
                          ),
                        ]
                      : neo.blockShadow,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final segmentWidth = constraints.maxWidth / tabs.length;
                    final isPressed = _pressedTab != null;

                    return Stack(
                      children: [
                        // Gliding 3D Liquid-Glass Droplet Indicator
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(
                              end: widget.selectedTab.index.toDouble()),
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutBack,
                          builder: (context, position, child) => Positioned(
                            left: segmentWidth * position,
                            top: 0,
                            bottom: 0,
                            width: segmentWidth,
                            child: child!,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1),
                            child: NeoLiquidGlassDropletPill(
                              borderWidth: 1.2,
                              shadowOffset: 1.2,
                              stretchX: isPressed ? 1.08 : 1.0,
                              squishY: isPressed ? 0.92 : 1.0,
                            ),
                          ),
                        ),
                        // Tab buttons
                        Row(
                          children: tabs.map((tab) {
                            final selected = tab == widget.selectedTab;
                            final activeTint = neo.isDark
                                ? Colors.white
                                : BooknewColors.neoInkLight;
                            final inactiveTint = neo.isDark
                                ? const Color(0xFFA1A1AA)
                                : const Color(0xFF52525B);
                            final tint = selected ? activeTint : inactiveTint;

                            return Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapDown: (_) => setState(() => _pressedTab = tab),
                                onTapUp: (_) {
                                  setState(() => _pressedTab = null);
                                  widget.onSelectTab(tab);
                                },
                                onTapCancel: () => setState(() => _pressedTab = null),
                                child: AnimatedScale(
                                  scale: _pressedTab == tab ? 0.94 : 1.0,
                                  duration: const Duration(milliseconds: 90),
                                  // Chỉ hiện icon, không chữ (đọc màn hình vẫn nghe tên tab).
                                  child: Semantics(
                                    label: tab.label,
                                    button: true,
                                    selected: selected,
                                    child: Center(
                                      child: _buildIcon(tab, tint, selected),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIcon(AppMainTab tab, Color tint, bool selected) {
    switch (tab) {
      case AppMainTab.cleanbook:
        return Icon(Icons.auto_awesome_rounded, size: 22, color: tint);
      case AppMainTab.bookLibrary:
        return SizedBox(
          width: 22,
          height: 22,
          child: CustomPaint(
            painter: _StandingThreeBooksPainter(tint: tint, filled: selected),
          ),
        );
      case AppMainTab.studio:
        return Icon(Icons.headphones_rounded, size: 22, color: tint);
      case AppMainTab.macro:
        return Icon(Icons.menu_book_rounded, size: 22, color: tint);
      case AppMainTab.wde:
        return Icon(Icons.shopping_basket_rounded, size: 22, color: tint);
    }
  }
}

/// Custom icon matching Booknew's `StandingThreeBooksIcon` on the Library tab.
class _StandingThreeBooksPainter extends CustomPainter {
  _StandingThreeBooksPainter({required this.tint, required this.filled});

  final Color tint;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strokeW = filled ? w * 0.09 : w * 0.08;
    final corner = Radius.circular(w * 0.07);
    final paint = Paint()
      ..color = tint
      ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = strokeW;

    // Hai quyển đứng, quyển thứ ba nghiêng dựa vào quyển giữa.
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.08, h * 0.20, w * 0.20, h * 0.66), corner),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.34, h * 0.10, w * 0.20, h * 0.76), corner),
      paint,
    );
    canvas.save();
    canvas.translate(w * 0.72, h * 0.86);
    canvas.rotate(-0.28);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, -h * 0.66, w * 0.20, h * 0.66), corner),
      paint,
    );
    canvas.restore();

    canvas.drawLine(
      Offset(w * 0.08, h * 0.91),
      Offset(w * 0.92, h * 0.91),
      Paint()
        ..color = tint.withValues(alpha: filled ? 0.75 : 0.50)
        ..strokeWidth = strokeW * 0.85
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _StandingThreeBooksPainter old) =>
      old.tint != tint || old.filled != filled;
}
