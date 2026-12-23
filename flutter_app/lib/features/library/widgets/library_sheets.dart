part of 'library_dialogs.dart';

/// 2. Sort, Read Status Filter & 5-Mode View Selector Bottom Sheet.
void showLibrarySortFilterSheet({
  required BuildContext context,
  required LibraryReadStatusFilter statusFilter,
  required LibrarySortOption sortOption,
  required LibraryViewMode viewMode,
  required ValueChanged<LibraryReadStatusFilter> onStatusChanged,
  required ValueChanged<LibrarySortOption> onSortChanged,
  required ValueChanged<LibraryViewMode> onViewModeChanged,
  Set<String> selectedTags = const {},
  ValueChanged<Set<String>>? onTagsChanged,
  List<Widget> extraRows = const [],
  int gridColumns = 3,
  ValueChanged<int>? onGridColumnsChanged,
}) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor:
        AppAppearance.instance.baseColor(Theme.of(context).brightness),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      var localStatus = statusFilter;
      var localSort = sortOption;
      var localView = viewMode;
      var localColumns = gridColumns;
      final localTags = <String>{...selectedTags};

      return StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: ctx.neo.inkBorder.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Sắp xếp & Bộ lọc',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                _DropdownRow<LibraryReadStatusFilter>(
                  label: 'Trạng thái đọc',
                  value: localStatus,
                  items: LibraryReadStatusFilter.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) {
                    setModalState(() => localStatus = v);
                    onStatusChanged(v);
                  },
                ),
                for (final w in extraRows) ...[
                  const SizedBox(height: 10),
                  w,
                ],
                const SizedBox(height: 10),
                _DropdownRow<LibrarySortOption>(
                  label: 'Sắp xếp',
                  value: localSort,
                  items: LibrarySortOption.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) {
                    setModalState(() => localSort = v);
                    onSortChanged(v);
                  },
                ),
                const SizedBox(height: 10),
                _DropdownRow<LibraryViewMode>(
                  label: 'Chế độ xem',
                  value: localView,
                  items: LibraryViewMode.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) {
                    setModalState(() => localView = v);
                    onViewModeChanged(v);
                  },
                ),
                if (localView == LibraryViewMode.grid3Col &&
                    onGridColumnsChanged != null)
                  Row(
                    children: [
                      Text('Số cột: $localColumns',
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700)),
                      Expanded(
                        child: Slider(
                          value: localColumns.toDouble(),
                          min: 2,
                          max: 5,
                          divisions: 3,
                          label: '$localColumns cột',
                          onChanged: (v) {
                            setModalState(() => localColumns = v.round());
                            onGridColumnsChanged(v.round());
                          },
                        ),
                      ),
                    ],
                  ),
                if (onTagsChanged != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    localTags.isEmpty
                        ? 'Tìm theo tag'
                        : 'Tìm theo tag · ${localTags.length} tag',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 7,
                    children: [
                      for (final t in kBookTagChoices)
                        GestureDetector(
                          onTap: () {
                            setModalState(() {
                              if (!localTags.remove(t)) localTags.add(t);
                            });
                            onTagsChanged(Set<String>.of(localTags));
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: neoRaised(
                              ctx,
                              radius: 99,
                              color: localTags.contains(t)
                                  ? BooknewColors.amberGold
                                  : null,
                            ),
                            child: Text(t, style: const TextStyle(fontSize: 12)),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _DropdownRow<T> extends StatelessWidget {
  const _DropdownRow({
    required this.label,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 4,
          child: Text(label,
              style: const TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w700)),
        ),
        Expanded(
          flex: 6,
          child: NeoDropdown<T>(
            values: items,
            selected: value,
            labelOf: labelOf,
            onChanged: onChanged,
            title: label,
            expand: true,
          ),
        ),
      ],
    );
  }
}

/// 3. Reader General Settings Sheet (Paper Theme, Typography, Margins, Scroll/Flip, TTS Engine).
void showReaderGeneralSettingsSheet({
  required BuildContext context,
  required LibraryController controller,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor:
        AppAppearance.instance.baseColor(Theme.of(context).brightness),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => AnimatedBuilder(
      animation: controller,
      builder: (ctx, _) {
        final rp = controller.readerPrefs;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Cài đặt đọc sách chung',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                const Text('Màu giấy đọc sách',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ReaderPaperTheme.values.map((theme) {
                    final active = rp.paperTheme == theme;
                    return GestureDetector(
                      onTap: () => controller
                          .updateReaderPreferences(rp.copyWith(paperTheme: theme)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(boxShadow: neoDrop(ctx),
                          color: theme.backgroundColor,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: active
                                ? BooknewColors.cobaltBlue
                                : ctx.neo.inkBorder,
                            width: active ? 2.2 : 1.2,
                          ),
                        ),
                        child: Text(
                          theme.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: theme.textColor,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text('Cỡ chữ: ${rp.fontSize.round()} pt',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                Slider(
                  value: rp.fontSize,
                  min: 13,
                  max: 48,
                  divisions: 35,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(fontSize: v)),
                ),
                Text('Giãn dòng: ${rp.lineHeight.toStringAsFixed(2)}x',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                Slider(
                  value: rp.lineHeight,
                  min: 1.2,
                  max: 2.2,
                  divisions: 10,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(lineHeight: v)),
                ),
                NeoTile(child: SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.symmetric(horizontal: 12),
                  title: const Text('Căn đều hai lề (Justify)',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  value: rp.justifyText,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(justifyText: v)),
                )),
                _DropdownRow<ReaderScrollDirection>(
                  label: 'Kiểu đọc trang',
                  value: rp.scrollDirection,
                  items: ReaderScrollDirection.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(scrollDirection: v)),
                ),
                const SizedBox(height: 8),
                _DropdownRow<HorizontalPageEffect>(
                  label: 'Hiệu ứng lật trang',
                  value: rp.pageEffect,
                  items: HorizontalPageEffect.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(pageEffect: v)),
                ),
                const SizedBox(height: 8),
                _DropdownRow<TtsEngineType>(
                  label: 'Bộ máy giọng đọc',
                  value: rp.ttsEngine,
                  items: TtsEngineType.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(ttsEngine: v)),
                ),
                const SizedBox(height: 14),
                NeoPrimaryButton(
                  text: 'Hoàn tất',
                  onTap: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
