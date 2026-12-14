import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../data/app_appearance.dart';

/// Bảng "Nền giao diện". Chỉ cao nửa màn để còn thấy app đổi ở phía trên.
void showAppearanceSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    barrierColor: Colors.black12,
    builder: (ctx) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.55),
      child: const _AppearancePanel(),
    ),
  );
}

class _AppearancePanel extends StatelessWidget {
  const _AppearancePanel();

  Future<void> _import(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final picked = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = picked?.files.single.path;
    if (path == null) return;
    final ok = await AppAppearance.instance.importImage(path);
    if (!ok) {
      messenger?.showSnackBar(
          const SnackBar(content: Text('Không đọc được ảnh này.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppAppearance.instance,
      builder: (context, _) {
        final appearance = AppAppearance.instance;
        final brightness = Theme.of(context).brightness;
        final colors = brightness == Brightness.dark
            ? AppAppearance.darkColors
            : AppAppearance.lightColors;
        final current = appearance.baseColor(brightness);
        final imported = appearance.importedPath;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const NeoSheetHeader(title: 'Nền giao diện'),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(18, 4, 20, 20),
                  children: [
                    _Label(brightness == Brightness.dark
                        ? 'Màu nền (chế độ Tối)'
                        : 'Màu nền (chế độ Sáng)'),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final color in colors)
                          _Swatch(
                            color: color,
                            selected: color == current,
                            onTap: () =>
                                appearance.setColor(brightness, color),
                          ),
                      ],
                    ),
                    const _Label('Ảnh nền'),
                    SizedBox(
                      height: 104,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _Thumb(
                            label: 'Không',
                            selected: !appearance.hasImage,
                            onTap: () => appearance.setBackground(''),
                            child: const Icon(Icons.block_rounded, size: 22),
                          ),
                          for (final preset in AppAppearance.presets)
                            _Thumb(
                              label: preset.label,
                              selected: appearance.background == preset.value,
                              onTap: () =>
                                  appearance.setBackground(preset.value),
                              // Giải mã nhỏ để danh sách ảnh không tốn RAM.
                              child: Image.asset(preset.asset,
                                  fit: BoxFit.cover, cacheWidth: 160),
                            ),
                          if (imported != null)
                            _Thumb(
                              label: 'Ảnh của bạn',
                              selected: true,
                              onTap: () {},
                              child: Image.file(File(imported),
                                  fit: BoxFit.cover, cacheWidth: 160),
                            ),
                          _Thumb(
                            label: 'Nhập ảnh',
                            selected: false,
                            onTap: () => _import(context),
                            child: const Icon(
                                Icons.add_photo_alternate_rounded,
                                size: 24),
                          ),
                        ],
                      ),
                    ),
                    if (appearance.hasImage) ...[
                      _SliderRow(
                        label: 'Độ đậm ảnh nền',
                        value: appearance.imageOpacity,
                        min: 0.1,
                        max: 1,
                        onChanged: appearance.previewImageOpacity,
                        onChangeEnd: appearance.setImageOpacity,
                      ),
                      _SliderRow(
                        label: 'Độ nhòe ảnh nền',
                        value: appearance.imageBlur,
                        min: 0,
                        max: 1,
                        onChangeEnd: appearance.setImageBlur,
                      ),
                    ],
                    _SliderRow(
                      label: 'Độ trong suốt của bảng mục',
                      value: 1 - appearance.panelOpacity,
                      min: 0,
                      max: 1 - AppAppearance.minPanelOpacity,
                      onChangeEnd: (v) => appearance.setPanelOpacity(1 - v),
                    ),
                    const _Label('Phông chữ toàn app'),
                    NeoDropdown<String>(
                      values: [
                        for (final f in AppAppearance.fonts) f.family
                      ],
                      selected: appearance.fontFamily,
                      labelOf: (family) => AppAppearance.fonts
                          .firstWhere((f) => f.family == family)
                          .label,
                      onChanged: appearance.setFont,
                      title: 'Phông chữ',
                      expand: true,
                    ),
                    const SizedBox(height: 14),
                    _Stepper(
                      label: 'Thu phóng toàn app',
                      value: appearance.uiScale,
                      min: AppAppearance.minUiScale,
                      max: AppAppearance.maxUiScale,
                      onChanged: appearance.setUiScale,
                    ),
                    const SizedBox(height: 10),
                    _Stepper(
                      label: 'Cỡ chữ ứng dụng',
                      value: appearance.textScale,
                      min: AppAppearance.minTextScale,
                      max: AppAppearance.maxTextScale,
                      onChanged: appearance.setTextScale,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Chữ trong sách chỉnh riêng ở cài đặt đọc.',
                      style: TextStyle(fontSize: 11),
                    ),
                    const SizedBox(height: 14),
                    NeoPrimaryButton(
                      text: 'Trở về mặc định',
                      height: 40,
                      onTap: appearance.reset,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Text(text,
            style:
                const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
      );
}

class _Swatch extends StatelessWidget {
  const _Swatch(
      {required this.color, required this.selected, required this.onTap});

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: neoDrop(context),
            border: Border.all(
              color: selected
                  ? BooknewColors.cobaltBlue
                  : context.neo.inkBorder,
              width: selected ? 3 : 1.4,
            ),
          ),
        ),
      );
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 10),
        child: GestureDetector(
          onTap: onTap,
          child: SizedBox(
            width: 62,
            child: Column(
              children: [
                Container(
                  width: 62,
                  height: 78,
                  clipBehavior: Clip.antiAlias,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: context.neo.secondaryPaper,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected
                          ? BooknewColors.cobaltBlue
                          : context.neo.inkBorder,
                      width: selected ? 3 : 1.3,
                    ),
                  ),
                  child: SizedBox.expand(child: child),
                ),
                const SizedBox(height: 4),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 9.5)),
              ],
            ),
          ),
        ),
      );
}

/// Thanh trượt giữ giá trị đang kéo; việc nặng (dựng theme, làm mờ) chỉ chạy
/// khi thả tay.
class _SliderRow extends StatefulWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChangeEnd,
    this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  State<_SliderRow> createState() => _SliderRowState();
}

class _SliderRowState extends State<_SliderRow> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final value = (_drag ?? widget.value).clamp(widget.min, widget.max);
    // Phần trăm theo chính đại lượng (độ trong suốt tối đa là 60%).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Label('${widget.label}: ${(value * 100).round()}%'),
        Slider(
          value: value,
          min: widget.min,
          max: widget.max,
          onChanged: (v) {
            setState(() => _drag = v);
            widget.onChanged?.call(v);
          },
          onChangeEnd: (v) {
            widget.onChangeEnd(v);
            setState(() => _drag = null);
          },
        ),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  static const _step = 0.05;

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  void _move(int direction) {
    final next = ((value / _step).round() + direction) * _step;
    onChanged(next.clamp(min, max));
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label,
              style: const TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w800)),
        ),
        IconButton(
          onPressed: value <= min + 0.001 ? null : () => _move(-1),
          icon: const Icon(Icons.remove_rounded),
        ),
        SizedBox(
          width: 52,
          child: Text('${(value * 100).round()}%',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
        IconButton(
          onPressed: value >= max - 0.001 ? null : () => _move(1),
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }
}
