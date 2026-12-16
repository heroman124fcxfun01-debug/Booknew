import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../../core/widgets/neo_droplet_segmented.dart';
import '../../../core/widgets/neo_liquid_droplet.dart';
import '../../library/models/library_models.dart';
import '../../library/widgets/library_book_cover.dart';
import '../../reader/models/reader_models.dart';
import '../data/wde_web_reading.dart';
import '../state/wde_ocr_session.dart';

/// Nút home ảo: kéo đi đâu cũng được, hút vào mép, để yên vài giây thì mờ đi
/// và nép nửa nút ra ngoài mép màn hình.
class WdeFloatingHome extends StatefulWidget {
  const WdeFloatingHome({
    super.key,
    required this.open,
    required this.busy,
    required this.onTap,
    required this.actions,
    this.groupKey = 'wde',
    this.initialY = 0.12,
    this.label,
  });

  final bool open;
  final bool busy;
  final VoidCallback onTap;
  final List<WdeMenuEntry> actions;
  /// Mỗi nhóm nhớ vị trí riêng (trình duyệt WDE và Thư viện mở rộng không dính nhau).
  final String groupKey;
  /// Vị trí dọc ban đầu, 0 = sát trên, 1 = sát dưới.
  final double initialY;
  /// Chữ nhỏ cạnh nút (mờ cùng nút khi để yên).
  final String? label;

  @override
  State<WdeFloatingHome> createState() => _WdeFloatingHomeState();
}

class WdeMenuEntry {
  const WdeMenuEntry(this.label, this.icon, this.color, this.onTap);

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

class _WdeFloatingHomeState extends State<WdeFloatingHome> {
  static const _size = 42.0;

  // Vị trí giữ lại giữa các lần mở trình duyệt.
  static final Map<String, bool> _leftBy = {};
  static final Map<String, double> _yBy = {};
  static const _labelW = 40.0;

  bool get _onLeft => _leftBy[widget.groupKey] ?? false;
  double get _yFraction => _yBy[widget.groupKey] ?? widget.initialY;

  Offset? _drag;
  bool _idle = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _wake();
  }

  @override
  void didUpdateWidget(covariant WdeFloatingHome old) {
    super.didUpdateWidget(old);
    if (old.open != widget.open || old.busy != widget.busy) _wake();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _wake() {
    _timer?.cancel();
    _idle = false;
    _timer = Timer(const Duration(seconds: 3), () {
      if (mounted && !widget.open) setState(() => _idle = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final maxY = math.max(0.0, box.maxHeight - _size - 8);
      final idle = _idle && !widget.open && _drag == null;
      final edge = idle ? -_size / 2 : 8.0;
      final labelW = widget.label == null ? 0.0 : _labelW;
      final btnLeft =
          _drag?.dx ?? (_onLeft ? edge : box.maxWidth - _size - edge);
      // Chữ nằm phía trong màn hình, cạnh nút.
      final labelOnLeft = _drag != null
          ? btnLeft + _size / 2 >= box.maxWidth / 2
          : !_onLeft;
      final left = btnLeft - (labelOnLeft ? labelW : 0);
      final top = _drag?.dy ?? (_yFraction * maxY).clamp(0.0, maxY);
      final menuHeight = widget.actions.length * 50.0;
      final below = top + _size + 8 + menuHeight <= box.maxHeight;
      return Stack(
        children: [
          AnimatedPositioned(
            duration: Duration(milliseconds: _drag == null ? 220 : 0),
            left: left,
            top: top,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: idle ? 0.35 : 1,
              child: GestureDetector(
                onTap: () {
                  setState(_wake);
                  widget.onTap();
                },
                onPanStart: (_) => setState(() {
                  _wake();
                  _drag = Offset(btnLeft, top);
                }),
                onPanUpdate: (d) => setState(() {
                  final p = (_drag ?? Offset(btnLeft, top)) + d.delta;
                  _drag = Offset(p.dx.clamp(0.0, box.maxWidth - _size),
                      p.dy.clamp(0.0, maxY));
                }),
                onPanEnd: (_) => setState(() {
                  final p = _drag;
                  if (p != null) {
                    _leftBy[widget.groupKey] =
                        p.dx + _size / 2 < box.maxWidth / 2;
                    _yBy[widget.groupKey] = maxY == 0 ? 0 : p.dy / maxY;
                  }
                  _drag = null;
                  _wake();
                }),
                child: widget.label == null
                    ? _button()
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (labelOnLeft) _labelPill(),
                          _button(),
                          if (!labelOnLeft) _labelPill(),
                        ],
                      ),
              ),
            ),
          ),
          if (widget.open && _drag == null)
            Positioned(
              left: _onLeft ? 8 : null,
              right: _onLeft ? null : 8,
              top: below ? top + _size + 8 : null,
              bottom: below ? null : box.maxHeight - top + 8,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: math.max(120.0,
                        below ? box.maxHeight - top - _size - 8 : top - 8)),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: _onLeft
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < widget.actions.length; i++)
                        _pop(i, below, _action(context, widget.actions[i]))
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _labelPill() => SizedBox(
        width: _labelW,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xB32B3040),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(widget.label!,
                maxLines: 1,
                style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.white)),
          ),
        ),
      );

  Widget _button() {
    Widget ring(double size, Color color, {Widget? child, Color? border}) =>
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: border ?? Colors.white38, width: 1.2),
          ),
          child: child,
        );
    return ring(
      _size,
      const Color(0xB32B3040),
      border: Colors.black54,
      child: ring(
        31,
        const Color(0x55FFFFFF),
        child: widget.busy
            ? const Icon(Icons.pause_rounded, color: Colors.white, size: 19)
            : ring(15, widget.open ? const Color(0xFF3B82F6) : Colors.white70),
      ),
    );
  }

  /// Các nút hiện lần lượt, trượt nhẹ ra từ nút home và mờ dần vào.
  Widget _pop(int i, bool below, Widget child) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 180 + 55 * i),
        curve: Curves.easeOutCubic,
        builder: (_, t, c) => Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (below ? -1 : 1) * (1 - t) * 16),
            child: c,
          ),
        ),
        child: child,
      );

  Widget _action(BuildContext context, WdeMenuEntry a) {
    final label = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
      decoration: neoRaised(context, radius: 99, enabled: false),
      child: Text(a.label, style: const TextStyle(fontSize: 12)),
    );
    final circle = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        shape: BoxShape.circle,
        border: Border.all(color: a.color, width: 1.8),
        boxShadow: [
          BoxShadow(color: context.neo.hardShadow, offset: const Offset(2, 3)),
        ],
      ),
      child: Icon(a.icon, color: a.color, size: 19),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onTap: a.onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: _onLeft
              ? [circle, const SizedBox(width: 8), label]
              : [label, const SizedBox(width: 8), circle],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text,
      {required this.onTap, this.fill, this.icon, this.height = 40});

  final String text;
  final VoidCallback onTap;
  final Color? fill;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final fg = fill == null
        ? Theme.of(context).colorScheme.onSurface
        : (fill == BooknewColors.amberGold ? Colors.black87 : Colors.white);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: neoRaised(context, radius: 99, color: fill),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: fg)),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _dialogHeader(
        BuildContext context, IconData icon, String title, String subtitle) =>
    Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: neoRaised(context, radius: 99, enabled: false),
          child: Icon(icon, color: BooknewColors.cobaltBlue),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 17)),
              Text(subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
        GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(
            width: 36,
            height: 36,
            decoration: neoRaised(context, radius: 99, enabled: false),
            child: const Icon(Icons.close_rounded, size: 19),
          ),
        ),
      ],
    );

/// Kết quả của bảng "Cấu hình quét truyện".
class WdeScanRequest {
  const WdeScanRequest(this.options,
      {required this.hidden, this.pickButton = false});

  final WdeScanOptions options;
  final bool hidden;
  final bool pickButton;
}

Future<WdeScanRequest?> showWdeScanConfig(
  BuildContext context, {
  required String pageTitle,
  required WdeScanOptions last,
}) {
  var mode = last.mode;
  var byPages = last.byPages;
  final count = TextEditingController(text: '${last.chapters}');
  final minutes = TextEditingController(text: '${last.maxMinutes}');
  return showNeoFloatingDialog<WdeScanRequest>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final pages = byPages && mode != WdeTurnMode.html;
        WdeScanOptions options() => WdeScanOptions(
              mode: mode,
              byPages: pages,
              chapters: int.tryParse(count.text.trim()) ?? 50,
              maxMinutes: int.tryParse(minutes.text.trim()) ?? 0,
            );
        Widget card(WdeTurnMode m, IconData icon, String title, String sub) {
          final on = mode == m;
          final body = Padding(
            padding: const EdgeInsets.all(9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(on ? Icons.check_circle_rounded : icon,
                    size: 22, color: on ? BooknewColors.cobaltBlue : null),
                const SizedBox(height: 8),
                Text(title, style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 4),
                Text(sub, style: const TextStyle(fontSize: 10.5)),
              ],
            ),
          );
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => set(() => mode = m),
              child: SizedBox(
                height: 132,
                child: on
                    ? NeoLiquidGlassDropletPill(radius: 16, child: body)
                    : DecoratedBox(decoration: neoRaised(ctx), child: body),
              ),
            ),
          );
        }

        Widget field(TextEditingController c, IconData icon, String suffix) =>
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: neoRaised(ctx, enabled: false),
              child: TextField(
                controller: c,
                keyboardType: TextInputType.number,
                onChanged: (_) => set(() {}),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                decoration: InputDecoration(
                  border: InputBorder.none,
enabledBorder: InputBorder.none,
focusedBorder: InputBorder.none,
filled: false,
                  icon: Icon(icon, color: BooknewColors.cobaltBlue),
                  suffixText: suffix,
                ),
              ),
            );

        Widget chips(TextEditingController c, List<(String, String)> values) =>
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, value) in values)
                  _Pill(label,
                      height: 36,
                      fill: c.text == value ? BooknewColors.amberGold : null,
                      onTap: () => set(() => c.text = value)),
              ],
            );

        return ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _dialogHeader(ctx, Icons.auto_awesome_rounded,
                    'Cấu hình quét truyện', pageTitle),
                const Divider(height: 24),
                const Text('3 chế độ quét tạo tệp EPUB'),
                const SizedBox(height: 10),
                Row(
                  children: [
                    card(WdeTurnMode.swipe, Icons.swipe_rounded, 'Vuốt ngang',
                        'Vuốt sang trang & OCR'),
                    const SizedBox(width: 8),
                    card(WdeTurnMode.vertical, Icons.download_rounded,
                        'Nút chương', 'Cuộn đáy & bấm chuyển'),
                    const SizedBox(width: 8),
                    card(WdeTurnMode.html, Icons.code_rounded, 'Quét HTML',
                        'Tải thẳng, không WebView'),
                  ],
                ),
                if (mode == WdeTurnMode.vertical)
                  TextButton.icon(
                    onPressed: () => Navigator.pop(
                        ctx,
                        WdeScanRequest(options(),
                            hidden: false, pickButton: true)),
                    icon: const Icon(Icons.ads_click_rounded, size: 17),
                    label: const Text('Chỉ nút "chương sau" trên trang',
                        style: TextStyle(fontSize: 12)),
                  ),
                const Divider(height: 24),
                Row(
                  children: [
                    const Expanded(child: Text('Giới hạn quét')),
                    _Pill('Chương',
                        height: 36,
                        fill: pages ? null : BooknewColors.amberGold,
                        onTap: () => set(() => byPages = false)),
                    if (mode != WdeTurnMode.html) ...[
                      const SizedBox(width: 8),
                      _Pill('Trang',
                          height: 36,
                          fill: pages ? BooknewColors.amberGold : null,
                          onTap: () => set(() => byPages = true)),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                field(count, Icons.menu_book_rounded,
                    pages ? 'trang muốn quét' : 'chương muốn quét'),
                const SizedBox(height: 10),
                chips(count, const [
                  ('10', '10'),
                  ('30', '30'),
                  ('50', '50'),
                  ('100', '100'),
                  ('Hết', '0'),
                ]),
                const Divider(height: 24),
                const Text('Thời gian chạy tối đa (phút)'),
                const SizedBox(height: 10),
                field(minutes, Icons.timer_rounded, 'phút'),
                const SizedBox(height: 10),
                chips(minutes, const [
                  ('15 phút', '15'),
                  ('30 phút', '30'),
                  ('60 phút', '60'),
                  ('120 phút', '120'),
                  ('Không giới hạn', '0'),
                ]),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _Pill('Quét tại chỗ',
                          height: 48,
                          icon: Icons.play_arrow_rounded,
                          fill: BooknewColors.emeraldGreen,
                          onTap: () => Navigator.pop(
                              ctx, WdeScanRequest(options(), hidden: false))),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _Pill('Chạy ẩn',
                          height: 48,
                          icon: Icons.visibility_off_rounded,
                          fill: BooknewColors.cobaltBlue,
                          onTap: () => Navigator.pop(
                              ctx, WdeScanRequest(options(), hidden: true))),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// "Quét tiếp sách gần đây": chọn sách EPUB để nối chương.
Future<LibraryBook?> showWdeAppendPicker(
    BuildContext context, List<LibraryBook> all) {
  final books = [
    for (final b in all)
      if (b.sourceType.toUpperCase() == 'EPUB') b,
  ]..sort((a, b) => b.addedAtMillis.compareTo(a.addedAtMillis));
  return showNeoFloatingDialog<LibraryBook>(
    context: context,
    builder: (ctx) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _dialogHeader(
                ctx,
                Icons.library_add_rounded,
                'Quét tiếp sách gần đây',
                'Chọn truyện để nối thêm chương mới vào cuối tệp EPUB'),
            const Divider(height: 24),
            Text('Sách EPUB trong Thư viện (${books.length})'),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(right: 3),
                children: [
                  for (final b in books)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: GestureDetector(
                        onTap: () => Navigator.pop(ctx, b),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: neoRaised(ctx),
                          child: Row(
                            children: [
                              LibraryBookCoverThumbnail(
                                title: b.title,
                                author: b.author,
                                coverPath: b.coverPath,
                                coverTemplateKey: b.coverTemplateKey,
                                coverAccentArgb: b.coverAccentArgb,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(b.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis),
                                    const SizedBox(height: 6),
                                    Text(
                                        'Hiện có ${b.chapterCount} chương · ${b.author}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5)),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _Pill('Đóng', height: 46, onTap: () => Navigator.pop(ctx)),
          ],
        ),
      ),
    ),
  );
}

/// Bảng "Cài đặt đọc web".
Future<void> showWdeReadingSheet(
  BuildContext context,
  WdeWebReading r,
  VoidCallback onChanged,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        void emit(VoidCallback change) {
          set(change);
          onChanged();
        }

        Widget step(String label, double value, double min, double max,
                double by, String Function(double) format,
                ValueChanged<double> apply) =>
            NeoStepper(
              label: label,
              value: value,
              min: min,
              max: max,
              step: by,
              format: format,
              onChanged: (v) => emit(() => apply(v)),
            );
        String dp(double v) => '${v.round()} dp';

        return SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.72,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Cài đặt đọc web',
                              style: TextStyle(fontSize: 18)),
                          Text('Riêng cho WDE • Đang bật',
                              style: TextStyle(fontSize: 11.5)),
                        ],
                      ),
                    ),
                    _Pill('Tắt', fill: BooknewColors.coralRed, onTap: () {
                      r.enabled = false;
                      onChanged();
                      Navigator.pop(ctx);
                    }),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 20, 28),
                  children: [
                    Row(
                      children: [
                        const Expanded(child: Text('Font chữ')),
                        NeoDropdown<ReaderFontOption>(
                          title: 'Font chữ',
                          values: ReaderFontOption.values,
                          selected: r.font,
                          labelOf: (f) => f.label,
                          styleOf: (f) =>
                              TextStyle(fontFamily: f.fontFamily, fontSize: 14),
                          onChanged: (f) => emit(() => r.font = f),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text('Độ đậm chữ'),
                    const SizedBox(height: 8),
                    NeoDropletSegmented<ReaderFontWeightOption>(
                      height: 56,
                      values: const [
                        ReaderFontWeightOption.light,
                        ReaderFontWeightOption.regular,
                        ReaderFontWeightOption.semiBold,
                      ],
                      selected: r.weight,
                      labelOf: (w) => switch (w) {
                        ReaderFontWeightOption.light => 'Mảnh\n300',
                        ReaderFontWeightOption.regular => 'Đậm vừa\n400',
                        _ => 'Đậm\n600',
                      },
                      onChanged: (w) => emit(() => r.weight = w),
                    ),
                    const Divider(height: 24),
                    step('Cỡ chữ', r.size, 13, 48, 1, (v) => '${v.round()} sp',
                        (v) => r.size = v),
                    const Divider(height: 24),
                    const Text('Căn lề văn bản'),
                    const SizedBox(height: 8),
                    NeoDropletSegmented<bool>(
                      values: const [true, false],
                      selected: r.justify,
                      labelOf: (v) => v ? 'Căn đều 2 bên' : 'Căn trái',
                      onChanged: (v) => emit(() => r.justify = v),
                    ),
                    const Divider(height: 24),
                    step('Lề trái / phải', r.side, 0, 48, 2, dp,
                        (v) => r.side = v),
                    step('Lề trên', r.top, 0, 60, 2, dp, (v) => r.top = v),
                    step('Lề dưới', r.bottom, 0, 60, 2, dp,
                        (v) => r.bottom = v),
                    const Divider(height: 24),
                    step('Giãn dòng', r.lineHeight, 1.2, 2.2, 0.1,
                        (v) => '${v.toStringAsFixed(1)}x',
                        (v) => r.lineHeight = v),
                    step('Khoảng cách đoạn', r.paragraph, 0, 30, 2, dp,
                        (v) => r.paragraph = v),
                    step('Giãn chữ', r.letter, 0, 0.1, 0.01,
                        (v) => v.toStringAsFixed(2), (v) => r.letter = v),
                    const Divider(height: 24),
                    const Text('Màu nền đọc'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final t in AdvancedReaderTheme.values)
                          if (t != AdvancedReaderTheme.customImage)
                            GestureDetector(
                              onTap: () => emit(() => r.theme = t),
                              child: Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(boxShadow: neoDrop(ctx),
                                  color: t.background,
                                  shape: BoxShape.circle,
                                  image: t.textureAsset == null
                                      ? null
                                      : DecorationImage(
                                          image: AssetImage(t.textureAsset!),
                                          fit: BoxFit.cover),
                                  border: Border.all(
                                    color: r.theme == t
                                        ? BooknewColors.cobaltBlue
                                        : ctx.neo.inkBorder,
                                    width: r.theme == t ? 3 : 1.3,
                                  ),
                                ),
                                child: Center(
                                  child: Text('Aa',
                                      style: TextStyle(
                                          color: t.textColor, fontSize: 13)),
                                ),
                              ),
                            ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Từ tab thứ 6 trở đi thì nhắc người dùng.
const int kWdeTabWarnAt = 5;

class WdeTabWarning extends StatelessWidget {
  const WdeTabWarning({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= kWdeTabWarnAt) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        'Cảnh báo: đang mở quá nhiều tab ($count), hãy đóng bớt',
        style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: BooknewColors.coralRed),
      ),
    );
  }
}

/// Dấu x đóng tab: chạm lần đầu hiện "Xóa?", chạm lần nữa mới xóa.
class WdeTabCloseButton extends StatefulWidget {
  const WdeTabCloseButton({super.key, required this.onConfirm});

  final VoidCallback onConfirm;

  @override
  State<WdeTabCloseButton> createState() => _WdeTabCloseButtonState();
}

class _WdeTabCloseButtonState extends State<WdeTabCloseButton> {
  bool _armed = false;
  Timer? _timer;

  void _tap() {
    _timer?.cancel();
    if (_armed) {
      setState(() => _armed = false);
      widget.onConfirm();
      return;
    }
    setState(() => _armed = true);
    _timer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _armed = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: _armed
            ? Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: BooknewColors.coralRed,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Text('Xóa?',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
              )
            : const Icon(Icons.close_rounded, size: 16),
      ),
    );
  }
}
