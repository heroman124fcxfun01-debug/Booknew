import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../library/models/library_models.dart' hide ReaderTranslationMode;
import '../../studio/services/vieneu_bridge.dart';
import '../../studio/widgets/vieneu_voice_library.dart';
import '../data/reader_cast.dart';
import '../models/reader_models.dart';
import '../state/reader_audio_controller.dart';

/// "Quét giọng nhân vật và giọng nam nữ" như bản cũ.
class ReaderCastSection extends StatelessWidget {
  const ReaderCastSection(
      {super.key, required this.controller, required this.chapters});

  final ReaderAudioController controller;
  final List<LibraryChapterContent> chapters;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final cast = controller.cast;
        final vieneu =
            controller.settings.ttsEngine == ReaderTtsEngine.vieNeuTurbo;
        final muted = Theme.of(context).colorScheme.onSurfaceVariant;

        Widget voice(String current, String none, ValueChanged<String?> set) =>
            GestureDetector(
              onTap: () async {
                if (vieneu) {
                  final name = await showVieNeuVoiceLibrary(context,
                      selected: current);
                  if (name != null) set(name);
                } else {
                  await showNeoMenu(context, [
                    for (final v in const ['Nam 1', 'Nam 2', 'Nữ 1', 'Nữ 2'])
                      NeoMenuItem(
                          v, Icons.record_voice_over_rounded, () => set(v)),
                  ]);
                }
              },
              child: Container(
                constraints: const BoxConstraints(maxWidth: 150),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: neoRaised(context, radius: 99),
                child: Text(current.isEmpty ? none : current,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12)),
              ),
            );

        Widget row(String title, Widget trailing) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: neoRaised(context, radius: 14),
              child: Row(
                children: [
                  Expanded(
                      child: Text(title, style: const TextStyle(fontSize: 12.5))),
                  trailing,
                ],
              ),
            );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Quét giọng nhân vật và giọng nam nữ',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            Text('Phân tích thoại toàn sách & chọn giọng Nam/Nữ, 7 nhân vật chính',
                style: TextStyle(fontSize: 11, color: muted)),
            const SizedBox(height: 8),
            NeoBlockButton(
              onTap: () => controller.scanCast(chapters),
              icon: Icons.radar_rounded,
              text: 'Quét giọng nhân vật và giọng nam nữ',
              fill: BooknewColors.cobaltBlue,
              foreground: Colors.white,
            ),
            const SizedBox(height: 8),
            NeoSwitchRow(
              title: 'Chế độ giọng nhân vật',
              value: cast.enabled,
              onChanged: (v) =>
                  controller.updateCast(cast.copyWith(enabled: v)),
            ),
            if (cast.enabled) ...[
              Text(
                  '• Bật Phần 1: lời nhân vật nam nói giọng nam, nữ nói giọng nữ.\n'
                  '• Tắt Phần 1, bật Phần 2: chỉ nhân vật đã cài giọng mới đổi giọng.'
                  '${vieneu ? '' : '\n• TTS hệ thống phân biệt Nam/Nữ bằng cao độ.'}',
                  style: TextStyle(fontSize: 11, color: muted)),
              NeoSwitchRow(
                title: 'Phần 1 • Giọng Nam và Giọng Nữ mặc định',
                value: cast.genderVoicesOn,
                onChanged: (v) =>
                    controller.updateCast(cast.copyWith(genderVoicesOn: v)),
              ),
              if (cast.genderVoicesOn) ...[
                row(
                    'Giọng Nam',
                    voice(
                        vieneu ? cast.vieneuMale : cast.systemMale,
                        'Chọn',
                        (v) => controller.updateCast(vieneu
                            ? cast.copyWith(vieneuMale: v)
                            : cast.copyWith(systemMale: v)))),
                row(
                    'Giọng Nữ',
                    voice(
                        vieneu ? cast.vieneuFemale : cast.systemFemale,
                        'Chọn',
                        (v) => controller.updateCast(vieneu
                            ? cast.copyWith(vieneuFemale: v)
                            : cast.copyWith(systemFemale: v)))),
              ],
              NeoSwitchRow(
                title: 'Phần 2 • 7 giọng nhân vật xuất hiện nhiều nhất',
                value: cast.characterVoicesOn,
                onChanged: (v) =>
                    controller.updateCast(cast.copyWith(characterVoicesOn: v)),
              ),
              if (cast.characterVoicesOn && cast.characters.isEmpty)
                Text(
                    'Chưa có dữ liệu nhân vật cho sách này. Hãy bấm nút quét phía trên.',
                    style: TextStyle(fontSize: 11.5, color: muted)),
              if (cast.characterVoicesOn)
                for (var i = 0; i < cast.characters.length; i++)
                  row(
                    '${cast.characters[i].name} '
                    '(${_gender(cast.characters[i].gender)}${cast.characters[i].lines} thoại)',
                    voice(cast.characters[i].voice ?? '', 'Theo Nam/Nữ', (v) {
                      final next = [...cast.characters];
                      next[i] = next[i].withVoice(v);
                      controller.updateCast(cast.copyWith(characters: next));
                    }),
                  ),
            ],
          ],
        );
      },
    );
  }

  static String _gender(CastGender g) => switch (g) {
        CastGender.male => 'Nam, ',
        CastGender.female => 'Nữ, ',
        CastGender.unknown => '',
      };
}
