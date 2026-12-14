part of 'book_library_screen.dart';

class _QuickPillIconBtn extends StatelessWidget {
  const _QuickPillIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.iconColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 30,
          height: 28,
          decoration: active
              ? BoxDecoration(
                  color: BooknewColors.amberGold,
                  borderRadius: BorderRadius.circular(999),
                )
              : null,
          child: Icon(
            icon,
            size: 18,
            color: active
                ? BooknewColors.neoInkLight
                : (iconColor ?? Theme.of(context).colorScheme.onSurface),
          ),
        ),
      ),
    );
  }
}

class _SegmentedFilterCapsule extends StatelessWidget {
  const _SegmentedFilterCapsule({
    required this.modes,
    required this.selected,
    required this.onSelect,
  });

  final List<LibraryFilterMode> modes;
  final LibraryFilterMode selected;
  final ValueChanged<LibraryFilterMode> onSelect;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final selectedIndex = modes.indexOf(selected);

    return Container(
      height: 35,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: neo.paperSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: neo.inkBorder, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: neo.hardShadow,
            offset: const Offset(2, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segWidth = constraints.maxWidth / modes.length;
          return Stack(
            children: [
              if (selectedIndex >= 0)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutBack,
                  left: segWidth * selectedIndex,
                  top: 0,
                  bottom: 0,
                  width: segWidth,
                  child: const NeoLiquidGlassDropletPill(
                    borderWidth: 1.1,
                    shadowOffset: 1.0,
                  ),
                ),
              Row(
                children: modes.map((mode) {
                  final active = mode == selected;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(mode),
                      child: Center(
                        child: Text(
                          mode.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.2,
                            fontWeight: active ? FontWeight.w900 : FontWeight.w600,
                            color: active
                                ? (neo.isDark
                                    ? Colors.white
                                    : BooknewColors.neoInkLight)
                                : Theme.of(context).colorScheme.onSurfaceVariant,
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
    );
  }
}

class _NeoModalBackdrop extends StatelessWidget {
  const _NeoModalBackdrop({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.45),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: neo.paperSurface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: neo.inkBorder, width: 1.8),
                boxShadow: [
                  BoxShadow(
                    color: neo.hardShadow,
                    offset: const Offset(4, 4),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
