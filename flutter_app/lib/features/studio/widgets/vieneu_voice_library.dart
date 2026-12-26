import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../../core/widgets/neo_liquid_droplet.dart';
import '../kokoro/kokoro.dart';
import '../services/vieneu_bridge.dart';

/// Danh sách giọng Kokoro của một thứ tiếng, cùng kiểu với giọng Việt.
List<VieNeuVoiceInfo> kokoroVoiceInfos(String language) => [
      for (final id in kKokoroVoices[language]!)
        VieNeuVoiceInfo(
          name: id,
          tag: kokoroVoiceIsFemale(id) ? 'Nữ' : 'Nam',
          description:
              language == 'zh' ? 'Tiếng Trung phổ thông' : 'Tiếng Anh (Mỹ)',
          isCustom: false,
        ),
    ];

/// Danh sách giọng của một thứ tiếng, mở từ ô riêng trong Studio.
Future<String?> showKokoroVoiceList(BuildContext context,
        {required String language, required String selected}) =>
    showNeoFloatingDialog<String>(
      context: context,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.6,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            for (final v in kokoroVoiceInfos(language))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GestureDetector(
                  onTap: () => Navigator.pop(ctx, v.name),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: neoRaised(ctx, radius: 16),
                    child: Row(
                      children: [
                        Expanded(child: VieNeuVoiceLabel(voice: v)),
                        if (v.name == selected)
                          const Icon(Icons.check_circle_rounded,
                              color: BooknewColors.cobaltBlue),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

/// Hộp "Thư viện giọng": tìm theo tên, lọc Nam/Nữ, danh sách cuộn trong khung.
/// [bookLanguage] khác null (mở từ trình đọc) thì có nút đổi Việt / Anh / Trung;
/// nút Anh, Trung chỉ chọn được khi sách đúng thứ tiếng đó.
Future<String?> showVieNeuVoiceLibrary(BuildContext context,
    {required String selected,
    String? bookLanguage,
    Future<void> Function(String name)? onDelete}) async {
  var voices = await VieNeuBridge.voices();
  final ready = bookLanguage != null &&
      await VieNeuBridge.kokoroReady(bookLanguage);
  if (!context.mounted) return null;
  var tab = bookLanguage != null && voiceLanguage(selected) == bookLanguage
      ? bookLanguage
      : 'vi';
  var query = '';
  var filter = 'Tất cả';
  return showNeoFloatingDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final q = query.trim().toLowerCase();
      final shown = [
        for (final v in tab == 'vi' ? voices : kokoroVoiceInfos(tab))
          if ((filter == 'Tất cả' || v.tag == filter) &&
              (q.isEmpty || v.label.toLowerCase().contains(q)))
            v,
      ];
      return SizedBox(
        height: math.min(
            MediaQuery.of(ctx).size.height * 0.68,
            math.max(
                260.0,
                MediaQuery.of(ctx).size.height -
                    MediaQuery.of(ctx).viewInsets.bottom -
                    120)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded,
                      size: 20, color: BooknewColors.cobaltBlue),
                  const SizedBox(width: 10),
                  const Expanded(
                      child: Text('Thư viện giọng', style: TextStyle(fontSize: 16))),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: neoRaised(ctx, radius: 99),
                      child: const Icon(Icons.close_rounded, size: 17),
                    ),
                  ),
                ],
              ),
              if (bookLanguage != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final (label, value) in const [
                      ('Tiếng Việt', 'vi'),
                      ('Tiếng Anh', 'en'),
                      ('Tiếng Trung', 'zh'),
                    ])
                      Expanded(
                        child: Opacity(
                          opacity: value == 'vi' || value == bookLanguage
                              ? 1
                              : 0.35,
                          child: GestureDetector(
                            onTap: value == 'vi' || value == bookLanguage
                                ? () => set(() => tab = value)
                                : null,
                            child: Container(
                              height: 34,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              alignment: Alignment.center,
                              decoration: tab == value
                                  ? BoxDecoration(
                                      color: BooknewColors.cobaltBlue,
                                      borderRadius: BorderRadius.circular(99))
                                  : neoRaised(ctx, radius: 99),
                              child: Text(label,
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: tab == value
                                          ? Colors.white
                                          : null)),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => set(() => query = v),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Tìm tên giọng…',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(99)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  NeoDropdown<String>(
                    title: 'Lọc giọng',
                    values: const ['Tất cả', 'Nam', 'Nữ', 'Tự tạo'],
                    selected: filter,
                    labelOf: (v) => v,
                    onChanged: (v) => set(() => filter = v),
                  ),
                ],
              ),
              const Divider(height: 20),
              if (tab != 'vi' && !ready)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                      'Chưa tải gói giọng này. Vào Studio để tải trước.',
                      style: TextStyle(fontSize: 12)),
                ),
              Expanded(
                child: shown.isEmpty
                    ? const Center(child: Text('Không có giọng phù hợp'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(right: 4, bottom: 6),
                        itemCount: shown.length,
                        itemBuilder: (_, i) {
                          final v = shown[i];
                          final on = v.name == selected;
                          final body = Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            child: Row(
                              children: [
                                Expanded(child: VieNeuVoiceLabel(voice: v)),
                                if (v.isCustom && onDelete != null)
                                  GestureDetector(
                                    onTap: () async {
                                      await onDelete(v.name);
                                      final next = await VieNeuBridge.voices();
                                      if (ctx.mounted) set(() => voices = next);
                                    },
                                    child: const Icon(Icons.delete_outline_rounded,
                                        size: 20, color: BooknewColors.coralRed),
                                  ),
                                if (on)
                                  const Icon(Icons.check_circle_rounded,
                                      color: BooknewColors.cobaltBlue),
                              ],
                            ),
                          );
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: GestureDetector(
                              onTap: tab != 'vi' && !ready
                                  ? null
                                  : () => Navigator.pop(ctx, v.name),
                              child: on
                                  ? NeoLiquidGlassDropletPill(radius: 16, child: body)
                                  : Container(
                                      decoration: neoRaised(ctx, radius: 16),
                                      child: body),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      );
    }),
  );
}

class VieNeuVoiceLabel extends StatelessWidget {
  const VieNeuVoiceLabel({super.key, required this.voice});
  final VieNeuVoiceInfo voice;

  @override
  Widget build(BuildContext context) {
    final badge = voice.tag == 'Nữ'
        ? BooknewColors.amberGold
        : BooknewColors.cobaltBlue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(voice.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                  color: badge, borderRadius: BorderRadius.circular(7)),
              child: Text(voice.tag,
                  style: const TextStyle(fontSize: 10, color: Colors.white)),
            ),
          ],
        ),
        Text(voice.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

/// Ô chọn giọng: chạm để mở Thư viện giọng.
class VieNeuVoiceBox extends StatelessWidget {
  const VieNeuVoiceBox({super.key, required this.voice, required this.onTap});
  final VieNeuVoiceInfo? voice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = voice;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: neoRaised(context, radius: 14),
        child: Row(
          children: [
            Expanded(
              child: v == null
                  ? const Text('Chọn giọng', style: TextStyle(fontSize: 13))
                  : VieNeuVoiceLabel(voice: v),
            ),
            const Icon(Icons.keyboard_arrow_down_rounded,
                color: BooknewColors.cobaltBlue),
          ],
        ),
      ),
    );
  }
}
