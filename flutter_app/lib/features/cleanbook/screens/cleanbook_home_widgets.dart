part of 'cleanbook_home_screen.dart';

class _FeaturePill extends StatelessWidget {
  const _FeaturePill({
    required this.title,
    required this.icon,
    required this.color,
    required this.soft,
    required this.enabled,
    required this.onTap,
    this.note,
  });

  final String title;
  final IconData icon;
  final Color color;
  final Color soft;
  final bool enabled;
  final VoidCallback onTap;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;
    Widget dot(double size, Color fill, Widget? child) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(boxShadow: neoDrop(context),
            color: fill,
            shape: BoxShape.circle,
            border: Border.all(color: neo.inkBorder, width: 1.1),
          ),
          child: child,
        );
    return Opacity(
      opacity: enabled ? 1 : 0.62,
      child: NeoBrutalistPressBox(
        onTap: onTap,
        cornerRadius: 12,
        height: note == null ? 44 : 50,
        width: double.infinity,
        shadowOffset: enabled ? 3 : 2,
        shadowColor:
            enabled && !neo.isDark ? const Color(0xFF0B4F24) : null,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            dot(22, enabled ? soft : cs.surfaceContainerHighest,
                Icon(icon, size: 12, color: color)),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  if (note != null)
                    Text(
                      note!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 10, color: BooknewColors.coralRed),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 5),
            dot(
              18,
              enabled
                  ? BooknewColors.emeraldGreen
                  : cs.surfaceContainerHighest,
              enabled
                  ? const Icon(Icons.check_rounded,
                      size: 11, color: Colors.white)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _BatchAutoCleanOverlay extends StatelessWidget {
  const _BatchAutoCleanOverlay({
    required this.state,
    required this.onCancel,
    required this.onSaveToLibrary,
    required this.onSaveEpubOnly,
    required this.onDismiss,
  });

  final BatchCleanUiState state;
  final VoidCallback onCancel;
  final VoidCallback onSaveToLibrary;
  final VoidCallback onSaveEpubOnly;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: NeoCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      state.phase == BatchCleanPhase.running
                          ? 'Đang quét hàng loạt (${state.currentIndex + 1}/${state.totalCount})'
                          : state.phase == BatchCleanPhase.readyToSave
                              ? 'Hoàn tất quét hàng loạt!'
                              : 'Kết quả quét hàng loạt',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 8),
                    if (state.phase == BatchCleanPhase.running) ...[
                      Text(
                        state.currentBookName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        state.statusDetail,
                        style: TextStyle(
                            fontSize: 11.5, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          minHeight: 8,
                          value: state.currentBookProgress.clamp(0.0, 1.0),
                        ),
                      ),
                      const SizedBox(height: 14),
                      NeoSurfacePillButton(
                        text: 'Dừng quét',
                        onTap: onCancel,
                      ),
                    ] else if (state.phase == BatchCleanPhase.readyToSave) ...[
                      Text(
                        'Đã làm sạch ${state.completedCount}/${state.totalCount} cuốn sách (${state.totalFixes} điểm xử lý).',
                        style: const TextStyle(fontSize: 13),
                      ),
                      if (state.failedFileNames.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Bỏ qua ${state.failedFileNames.length} tệp lỗi: ${state.failedFileNames.join(", ")}',
                          style: const TextStyle(
                              fontSize: 11.5, color: BooknewColors.coralRed),
                        ),
                      ],
                      const SizedBox(height: 14),
                      NeoPrimaryButton(
                        text: 'Lưu & Nhập tất cả vào Thư viện sách',
                        onTap: onSaveToLibrary,
                      ),
                      const SizedBox(height: 8),
                      NeoSurfacePillButton(
                        text: 'Chỉ lưu danh sách file EPUB sạch',
                        onTap: onSaveEpubOnly,
                      ),
                      TextButton(
                        onPressed: onDismiss,
                        child: const Text('Hủy bỏ'),
                      ),
                    ] else ...[
                      Text(
                        state.summaryMessage,
                        style: const TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 14),
                      NeoPrimaryButton(
                        text: 'Hoàn tất',
                        onTap: onDismiss,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
