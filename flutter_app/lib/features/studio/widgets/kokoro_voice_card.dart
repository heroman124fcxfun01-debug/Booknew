import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/neo_components.dart';
import '../kokoro/kokoro.dart';
import '../services/vieneu_bridge.dart';
import '../state/studio_controller.dart';
import 'vieneu_voice_library.dart';

/// Ô riêng trong Studio cho giọng tiếng Anh hoặc tiếng Trung: tải gói, chọn
/// giọng, nghe thử.
class KokoroVoiceCard extends StatefulWidget {
  const KokoroVoiceCard(
      {super.key, required this.controller, required this.language});
  final StudioController controller;

  /// 'en' hoặc 'zh'.
  final String language;

  @override
  State<KokoroVoiceCard> createState() => _KokoroVoiceCardState();
}

class _KokoroVoiceCardState extends State<KokoroVoiceCard> {
  late String _voice = defaultKokoroVoice(widget.language);
  String _phase = '';
  String _text = '';
  double _progress = 0;
  StreamSubscription<Map<Object?, Object?>>? _sub;

  Map<String, Object> get _args => {'lang': widget.language};

  @override
  void initState() {
    super.initState();
    _sub = VieNeuBridge.events.listen((e) {
      if (e['type'] == 'kokoro' && e['lang'] == widget.language) {
        _apply(e['model'] as Map<Object?, Object?>);
      }
    });
    _load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final status = await VieNeuBridge.call<Map<Object?, Object?>>(
          'kokoroStatus', _args);
      if (!mounted) return;
      _voice = prefs.getString(kokoroVoiceKey(widget.language)) ?? _voice;
      if (status != null) _apply(status);
    } catch (_) {}
  }

  void _apply(Map<Object?, Object?> m) {
    if (!mounted) return;
    setState(() {
      _phase = m['phase'] as String? ?? '';
      _text = m['text'] as String? ?? '';
      _progress = ((m['progress'] as num?) ?? 0).toDouble();
    });
  }

  Future<void> _pick() async {
    final name = await showKokoroVoiceList(context,
        language: widget.language, selected: _voice);
    if (name == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kokoroVoiceKey(widget.language), name);
    if (mounted) setState(() => _voice = name);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final chinese = widget.language == 'zh';
    final title = chinese ? 'tiếng Trung' : 'tiếng Anh';
    final voices = kokoroVoiceInfos(widget.language);
    final voice = voices.firstWhere((v) => v.name == _voice,
        orElse: () => voices.first);
    final tag = 'kokoro_${widget.language}';
    return NeoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Giọng $title', style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 4),
          Text(
              'Đọc sách $title bằng giọng bản xứ, không cần mạng sau khi tải. '
              'Gói khoảng 105 MB; đã có gói tiếng kia thì chỉ tải thêm vài MB.',
              style: const TextStyle(fontSize: 11)),
          const SizedBox(height: 10),
          if (_phase == 'ready') ...[
            Row(
              children: [
                Expanded(child: VieNeuVoiceBox(voice: voice, onTap: _pick)),
                const SizedBox(width: 8),
                SizedBox(
                  width: 78,
                  child: NeoSurfacePillButton(
                    text: c.activePreviewTag == tag ? 'Dừng' : 'Thử',
                    height: 44,
                    onTap: () => c.previewVieNeu(tag, voice: _voice),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            NeoSurfacePillButton(
              text: 'Gỡ gói $title',
              height: 34,
              onTap: () => VieNeuBridge.call<void>('kokoroDelete', _args),
            ),
          ] else if (_phase == 'downloading') ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                  minHeight: 8, value: _progress.clamp(0.0, 1.0)),
            ),
            const SizedBox(height: 6),
            Text(_text, style: const TextStyle(fontSize: 11)),
            const SizedBox(height: 6),
            NeoSurfacePillButton(
              text: 'Hủy tải',
              height: 36,
              onTap: () => VieNeuBridge.call<void>('kokoroCancel', _args),
            ),
          ] else ...[
            if (_phase == 'error')
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(_text,
                    style: const TextStyle(
                        fontSize: 11, color: BooknewColors.coralRed)),
              ),
            NeoPrimaryButton(
              text: 'Tải giọng $title',
              height: 42,
              leadingIcon: const Icon(Icons.download_rounded, size: 18),
              onTap: () => VieNeuBridge.call<void>('kokoroDownload', _args),
            ),
          ],
        ],
      ),
    );
  }
}
