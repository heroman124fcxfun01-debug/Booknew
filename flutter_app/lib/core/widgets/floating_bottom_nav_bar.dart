import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import '../theme/neo_style.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'liquid_glass.dart';
import 'neo_liquid_droplet.dart';

enum AppMainTab {
  community('Cộng đồng và Cleanbook'),
  bookLibrary('Thư viện'),
  studio('Studio'),
  settings('Cài đặt');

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
    final glass = glassStyleOf(neo);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 330),
            child: Padding(
              padding: const EdgeInsets.only(right: 3.5, bottom: 3.5),
              child: _DockShell(
                glass: glass,
                child: Container(
                height: 50,
                padding: const EdgeInsets.all(3.5),
                // Container chỉ được cắt (clip) khi có decoration; ở kiểu kính
                // decoration để trống nên phải tắt clip, nếu không dock báo lỗi
                // và hiện khối xám phủ trang.
                clipBehavior: glass ? Clip.none : Clip.antiAlias,
                decoration: glass
                    ? null
                    : BoxDecoration(
                        color: neo.paperSurface,
                        borderRadius: BorderRadius.circular(neo.r(999)),
                        border: neo.borderW <= 0
                            ? null
                            : Border.all(
                                color: neo.inkBorder,
                                width: neo.borderW + 1),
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
                child: _MaybeBlur(
                  on: false,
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
                            child: glass
                                ? Transform(
                                    alignment: Alignment.center,
                                    transform: Matrix4.diagonal3Values(
                                        isPressed ? 1.08 : 1.0,
                                        isPressed ? 0.92 : 1.0,
                                        1.0),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            (neo.isDark
                                                    ? Colors.white
                                                    : Colors.black)
                                                .withValues(alpha: 0.2),
                                            (neo.isDark
                                                    ? Colors.white
                                                    : Colors.black)
                                                .withValues(alpha: 0.1),
                                          ],
                                        ),
                                        // Nổi khối: viền đậm và bóng cứng dưới đáy.
                                        border: Border.all(
                                            color: neo.isDark
                                                ? Colors.white
                                                    .withValues(alpha: 0.7)
                                                : const Color(0xFF111118),
                                            width: 1.6),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                                alpha: neo.isDark ? 0.6 : 0.4),
                                            offset: const Offset(0, 2.2),
                                            blurRadius: 0,
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                : NeoLiquidGlassDropletPill(
                                    borderWidth: 2,
                                    shadowOffset: 2.2,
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
                                : (glass
                                    ? const Color(0xFF1D4ED8)
                                    : BooknewColors.neoInkLight);
                            final inactiveTint = neo.isDark
                                ? const Color(0xFFC4C4CC)
                                : const Color(0xFF27272A);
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
        ),
      ),
    );
  }

  Widget _buildIcon(AppMainTab tab, Color tint, bool selected) {
    // Icon đầy khi đang chọn, icon viền khi chưa chọn, to hơn một chút.
    switch (tab) {
      case AppMainTab.bookLibrary:
        return Icon(
            selected ? Icons.auto_stories_rounded : Icons.auto_stories_outlined,
            size: 26,
            color: tint);
      case AppMainTab.community:
        return Icon(
            selected ? Icons.explore_rounded : Icons.explore_outlined,
            size: 26,
            color: tint);
      case AppMainTab.studio:
        return Icon(
            selected ? Icons.mic_rounded : Icons.mic_none_rounded,
            size: 26,
            color: tint);
      case AppMainTab.settings:
        return Icon(
            selected ? Icons.settings_rounded : Icons.settings_outlined,
            size: 26,
            color: tint);
    }
  }
}

/// Làm mờ phần phía sau (kính) khi bật.
class _MaybeBlur extends StatelessWidget {
  const _MaybeBlur({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) => on
      ? BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22), child: child)
      : child;
}


class _DockShell extends StatelessWidget {
  const _DockShell({required this.glass, required this.child});
  final bool glass;
  final Widget child;

  @override
  Widget build(BuildContext context) => glass
      ? Container(
          // Viền đen dày thêm một lớp ôm sát mép kính.
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
                color: (context.neo.isDark ? Colors.black : const Color(0xFF111118))
                    .withValues(alpha: 0.85),
                width: 1.2),
          ),
          child: GlassSurface(radius: 999, clear: true, child: child),
        )
      : child;
}
