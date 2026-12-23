import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/fast_scrollbar.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../reader/models/reader_models.dart';
import '../state/ext_store.dart';
import 'ext_widgets.dart';

/// Tùy chọn đọc truyện chữ online, lưu chung trong Tủ truyện.
class ExtReaderSettings {
  ExtReaderSettings.fromMap(Map<String, dynamic> m)
      : horizontal = m['horizontal'] == true,
        justify = m['justify'] != false,
        font = ReaderFontOption.values.asNameMap()[m['font']] ??
            ReaderFontOption.bookSerif,
        paper = AdvancedReaderTheme.values.asNameMap()[m['paper']] ??
            AdvancedReaderTheme.classicSepia,
        effect = ReaderPageEffect.values.asNameMap()[m['effect']] ??
            ReaderPageEffect.slide;

  bool horizontal;
  bool justify;
  ReaderFontOption font;
  AdvancedReaderTheme paper;
  ReaderPageEffect effect;

  Map<String, dynamic> toMap() => {
        'horizontal': horizontal,
        'justify': justify,
        'font': font.name,
        'paper': paper.name,
        'effect': effect.name,
      };

  BoxDecoration get decoration {
    final texture = paper.textureAsset;
    return BoxDecoration(
      color: paper.background,
      image: texture == null
          ? null
          : DecorationImage(
              image: AssetImage(texture), fit: BoxFit.cover, opacity: 0.6),
    );
  }
}

/// Bảng tùy chọn mở bằng nút "+"; cao tối đa nửa màn hình để còn xem thử.
Future<void> showExtReaderOptions(
    BuildContext context, ExtReaderSettings s, VoidCallback onChanged) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    barrierColor: Colors.black26,
    builder: (ctx) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.5),
      child: StatefulBuilder(
        builder: (ctx, setSheet) {
          void apply(VoidCallback change) {
            setSheet(change);
            onChanged();
          }

          Widget label(String text) => Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 8),
                child: Text(text,
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800)),
              );

          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
              children: [
                label('Kiểu lướt'),
                Wrap(
                  spacing: 8,
                  children: [
                    ExtPill(
                        label: 'Cuộn dọc',
                        selected: !s.horizontal,
                        onTap: () => apply(() => s.horizontal = false)),
                    ExtPill(
                        label: 'Lướt ngang',
                        selected: s.horizontal,
                        onTap: () => apply(() => s.horizontal = true)),
                  ],
                ),
                if (s.horizontal) ...[
                  label('Hiệu ứng lật trang'),
                  NeoDropdown<ReaderPageEffect>(
                    values: ReaderPageEffect.values,
                    selected: s.effect,
                    labelOf: (e) => e.label,
                    onChanged: (v) => apply(() => s.effect = v),
                    title: 'Hiệu ứng lật trang',
                    expand: true,
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Căn đều hai bên',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w800)),
                  value: s.justify,
                  onChanged: (v) => apply(() => s.justify = v),
                ),
                label('Phông chữ'),
                NeoDropdown<ReaderFontOption>(
                  values: ReaderFontOption.values,
                  selected: s.font,
                  labelOf: (e) => e.label,
                  styleOf: (e) =>
                      TextStyle(fontSize: 14, fontFamily: e.fontFamily),
                  onChanged: (v) => apply(() => s.font = v),
                  title: 'Phông chữ',
                  expand: true,
                ),
                label('Nền giấy: ${s.paper.label}'),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final t in AdvancedReaderTheme.values)
                      if (t != AdvancedReaderTheme.customImage)
                        GestureDetector(
                          onTap: () => apply(() => s.paper = t),
                          child: Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: t.background,
                              shape: BoxShape.circle,
                              image: t.textureAsset == null
                                  ? null
                                  : DecorationImage(
                                      image: AssetImage(t.textureAsset!),
                                      fit: BoxFit.cover),
                              border: Border.all(
                                color: s.paper == t
                                    ? const Color(0xFFD32F2F)
                                    : ctx.neo.inkBorder,
                                width: s.paper == t ? 3 : 1.2,
                              ),
                            ),
                            child: Text('A',
                                style: TextStyle(
                                    color: t.textColor,
                                    fontWeight: FontWeight.w900)),
                          ),
                        ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// Mục lục có thanh kéo nhanh, mở sẵn ở chương đang đọc.
Future<int?> showExtToc(
    BuildContext context, List<ExtChapter> chapters, int current) {
  const extent = 52.0;
  final controller =
      ScrollController(initialScrollOffset: math.max(0, current - 3) * extent);
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.of(ctx).size.height * 0.7,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text('Mục lục · ${chapters.length} chương',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          ),
          Expanded(
            child: FastScrollbar(
              controller: controller,
              child: ListView.builder(
                controller: controller,
                itemExtent: extent,
                itemCount: chapters.length,
                itemBuilder: (_, i) => ListTile(
                  dense: true,
                  selected: i == current,
                  title: Text(chapters[i].title,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: i == current
                      ? const Icon(Icons.play_arrow_rounded, size: 18)
                      : null,
                  onTap: () => Navigator.of(ctx).pop(i),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
