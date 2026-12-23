part of 'reader_overlays.dart';

/// Complete Appearance (`Aa`) Sheet: 11 Paper Themes + Custom Photo Background,
/// Font/Weight, Typography/Margins, Vertical vs Paginated + 6 Page Turn Effects.
Future<void> showReaderAppearanceSheet({
  required BuildContext context,
  required AdvancedReaderSettings settings,
  required ValueChanged<AdvancedReaderSettings> onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    // Hơi trong suốt, chỉ lấy một chút màu nền phía sau.
    backgroundColor: context.neo.solidPaper.withValues(alpha: 0.92),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => readerAppearanceBody(ctx,
        settings: settings, onChanged: onChanged),
  );
}

/// Nội dung cài đặt hiển thị (dùng riêng hoặc trong bảng cài đặt gộp).
Widget readerAppearanceBody(
  BuildContext ctx, {
  required AdvancedReaderSettings settings,
  required ValueChanged<AdvancedReaderSettings> onChanged,
  double fraction = 0.5,
}) {
  final context = ctx;
      var local = settings;
      return StatefulBuilder(
        builder: (ctx, setS) {
          void emit(AdvancedReaderSettings next) {
            setS(() => local = next);
            onChanged(next);
          }

          Widget line(String label, Widget control) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Expanded(
                        child: Text(label,
                            style: const TextStyle(fontSize: 13.5))),
                    control,
                  ],
                ),
              );

          return DraggableScrollableSheet(
            initialChildSize: fraction,
            minChildSize: fraction * 0.6,
            maxChildSize: fraction,
            expand: false,
            builder: (_, scrollCtrl) => Column(
              children: [
                const NeoSheetHeader(title: 'Cài đặt hiển thị'),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(18, 8, 20, 28),
                    children: [
                      line(
                        'Font chữ',
                        NeoDropdown<ReaderFontOption>(
                          title: 'Font chữ',
                          values: ReaderFontOption.values,
                          selected: local.font,
                          labelOf: (f) => f.label,
                          styleOf: (f) =>
                              TextStyle(fontFamily: f.fontFamily, fontSize: 14),
                          onChanged: (f) => emit(local.copyWith(font: f)),
                        ),
                      ),
                      const Text('Độ đậm chữ', style: TextStyle(fontSize: 13.5)),
                      const SizedBox(height: 8),
                      NeoDropletSegmented<ReaderFontWeightOption>(
                        values: const [
                          ReaderFontWeightOption.light,
                          ReaderFontWeightOption.regular,
                          ReaderFontWeightOption.semiBold,
                        ],
                        selected: local.fontWeight,
                        labelOf: (w) => switch (w) {
                          ReaderFontWeightOption.light => 'Mảnh',
                          ReaderFontWeightOption.regular => 'Đậm vừa',
                          _ => 'Đậm',
                        },
                        onChanged: (w) => emit(local.copyWith(fontWeight: w)),
                      ),
                      const Divider(height: 22),
                      line(
                        'Dịch',
                        NeoDropdown<ReaderTranslationMode>(
                          title: 'Dịch',
                          values: ReaderTranslationMode.values,
                          selected: local.translationMode,
                          labelOf: (m) => m.label,
                          onChanged: (m) =>
                              emit(local.copyWith(translationMode: m)),
                        ),
                      ),
                      NeoStepper(
                        label: 'Cỡ chữ',
                        value: local.fontSize,
                        min: 13,
                        max: 48,
                        step: 1,
                        format: (v) => '${v.round()} sp',
                        onChanged: (v) => emit(local.copyWith(fontSize: v)),
                      ),
                      const SizedBox(height: 6),
                      const Text('Kiểu lật trang',
                          style: TextStyle(fontSize: 13.5)),
                      const SizedBox(height: 8),
                      NeoDropletSegmented<bool>(
                        values: const [false, true],
                        selected: local.isPaginatedMode,
                        labelOf: (v) => v ? 'Chạm lật trang' : 'Cuộn dọc',
                        onChanged: (v) =>
                            emit(local.copyWith(isPaginatedMode: v)),
                      ),
                      if (local.isPaginatedMode) ...[
                        line(
                          'Hiệu ứng lật',
                          NeoDropdown<ReaderPageEffect>(
                            title: 'Hiệu ứng lật',
                            values: ReaderPageEffect.values,
                            selected: local.pageEffect,
                            labelOf: (e) => e.label,
                            onChanged: (e) =>
                                emit(local.copyWith(pageEffect: e)),
                          ),
                        ),
                        NeoStepper(
                          label: 'Tốc độ lật',
                          value: local.pageTurnSpeedMs.toDouble(),
                          min: 150,
                          max: 650,
                          step: 50,
                          format: (v) => '${v.round()} ms',
                          onChanged: (v) => emit(
                              local.copyWith(pageTurnSpeedMs: v.round())),
                        ),
                      ],
                      const Divider(height: 22),
                      NeoStepper(
                        label: 'Lề trái / phải',
                        value: local.horizontalMargin,
                        min: 10,
                        max: 44,
                        step: 2,
                        format: (v) => '${v.round()} dp',
                        onChanged: (v) =>
                            emit(local.copyWith(horizontalMargin: v)),
                      ),
                      NeoStepper(
                        label: 'Giãn dòng',
                        value: local.lineHeight,
                        min: 1.2,
                        max: 2.25,
                        step: 0.1,
                        format: (v) => '${v.toStringAsFixed(2)}x',
                        onChanged: (v) => emit(local.copyWith(lineHeight: v)),
                      ),
                      NeoStepper(
                        label: 'Cách đoạn',
                        value: local.paragraphSpacing,
                        min: 4,
                        max: 48,
                        step: 2,
                        format: (v) => '${v.round()} dp',
                        onChanged: (v) =>
                            emit(local.copyWith(paragraphSpacing: v)),
                      ),
                      NeoSwitchRow(
                        title: 'Căn đều hai bên',
                        value: local.justifyText,
                        onChanged: (v) =>
                            emit(local.copyWith(justifyText: v)),
                      ),
                      NeoSwitchRow(
                        title: 'Thụt đầu dòng',
                        value: local.firstLineIndent,
                        onChanged: (v) =>
                            emit(local.copyWith(firstLineIndent: v)),
                      ),
                      NeoSwitchRow(
                        title: 'Vân giấy thật',
                        value: local.paperGrainEnabled,
                        onChanged: (v) =>
                            emit(local.copyWith(paperGrainEnabled: v)),
                      ),
                      const Divider(height: 22),
                      const Text('Màu giấy', style: TextStyle(fontSize: 13.5)),
                      const SizedBox(height: 8),
                SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: AdvancedReaderTheme.values.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final t = AdvancedReaderTheme.values[i];
                      final selected = local.theme == t;
                      return GestureDetector(
                        onTap: () async {
                          if (t == AdvancedReaderTheme.customImage &&
                              local.customBgImagePath.isEmpty) {
                            final picked = await FilePicker.platform.pickFiles(
                              type: FileType.image,
                            );
                            if (picked != null &&
                                picked.files.single.path != null) {
                              emit(local.copyWith(
                                theme: t,
                                customBgImagePath: picked.files.single.path!,
                              ));
                              return;
                            }
                          }
                          emit(local.copyWith(theme: t));
                        },
                        child: Container(
                          width: 72,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(boxShadow: neoDrop(context),
                            color: t.background,
                            image: t.textureAsset == null
                                ? null
                                : DecorationImage(
                                    image: AssetImage(t.textureAsset!),
                                    fit: BoxFit.cover),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? BooknewColors.coralRed
                                  : Colors.grey.withValues(alpha: 0.4),
                              width: selected ? 2.4 : 1.2,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (t == AdvancedReaderTheme.customImage)
                                Icon(Icons.image_rounded,
                                    size: 20, color: t.textColor)
                              else
                                Text(
                                  'Aa',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: t.textColor,
                                  ),
                                ),
                              const SizedBox(height: 4),
                              Text(
                                t.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: t.textColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                if (local.theme == AdvancedReaderTheme.customImage) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: NeoSurfacePillButton(
                          text: 'Chọn ảnh nền khác',
                          height: 36,
                          onTap: () async {
                            final picked = await FilePicker.platform
                                .pickFiles(type: FileType.image);
                            if (picked != null &&
                                picked.files.single.path != null) {
                              emit(local.copyWith(
                                  customBgImagePath: picked.files.single.path!));
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(
                            local.customBgDarkText ? 'Chữ tối' : 'Chữ sáng'),
                        selected: local.customBgDarkText,
                        onSelected: (v) =>
                            emit(local.copyWith(customBgDarkText: v)),
                      ),
                    ],
                  ),
                  _LabeledSlider(
                    label:
                        'Độ phủ mờ ảnh nền (${(local.customBgOverlayAlpha * 100).round()}%)',
                    value: local.customBgOverlayAlpha,
                    min: 0.1,
                    max: 0.9,
                    onChanged: (v) =>
                        emit(local.copyWith(customBgOverlayAlpha: v)),
                  ),
                ],

                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    }
