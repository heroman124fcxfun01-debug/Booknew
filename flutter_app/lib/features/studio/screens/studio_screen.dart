import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../../core/widgets/neo_droplet_segmented.dart';
import '../../reader/models/reader_models.dart';
import '../models/studio_models.dart';
import '../services/vieneu_bridge.dart';
import '../state/studio_controller.dart';
import '../widgets/vieneu_voice_library.dart';
import '../data/system_voices.dart';

/// Complete Tab 3: Studio Giọng Đọc & Âm Thanh ported from `StudioScreen.kt`.
class StudioScreen extends StatefulWidget {
  const StudioScreen({
    super.key,
    required this.controller,
    this.embedded = false,
  });

  final StudioController controller;

  /// Nằm trong trang Cài đặt: không tự cuộn, không có tiêu đề riêng.
  final bool embedded;

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  bool _systemExpanded = true;
  bool _cloneOpen = false;
  String? _warmed;
  bool _deviceVoicesOpen = false;
  final TextEditingController _cloneNameCtrl = TextEditingController();
  final TextEditingController _cloneDescCtrl = TextEditingController();

  static const _samplePreviewText =
      'Booknew xin chào! Ánh trăng dịu nhẹ phủ xuống khu vườn yên tĩnh, sẵn sàng cùng bạn lắng nghe những trang sách hay.';

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerEvent);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerEvent);
    widget.controller.stopPreview();
    widget.controller.stopAmbientPreview();
    _cloneNameCtrl.dispose();
    _cloneDescCtrl.dispose();
    super.dispose();
  }

  void _onControllerEvent() {
    if (!mounted) return;
    final msg = widget.controller.statusMessage;
    if (msg != null) {
      widget.controller.clearStatusMessage();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(msg),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }

  void _showStudioInfoDialog() {
    showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Studio Âm thanh',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            const Text(
              'Cài đặt giọng đọc AI VieNeu V3 Turbo (MOSS Codec 48 kHz, nhân bản giọng 3–8 giây), TTS Hệ thống offline và âm thanh nền đọc sách. Mọi thiết lập tự động đồng bộ vào Trình đọc sách.',
              style: TextStyle(fontSize: 12.5, height: 1.45),
            ),
            const SizedBox(height: 14),
            NeoPrimaryButton(
              text: 'Đã hiểu',
              onTap: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final s = c.settings;
        final neo = context.neo;
        final cs = Theme.of(context).colorScheme;
        final isVieNeu = s.ttsEngine == ReaderTtsEngine.vieNeuTurbo;

        final emb = widget.embedded;
        return SafeArea(
          top: !emb,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                shrinkWrap: emb,
                physics: emb ? const NeverScrollableScrollPhysics() : null,
                padding: emb
                    ? const EdgeInsets.fromLTRB(16, 4, 16, 0)
                    : const EdgeInsets.fromLTRB(16, 12, 16, 114),
                children: [
                  // 1. Header
                  if (!emb) Row(
                    children: [
                      const Text(
                        'Studio',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(width: 8),
                      NeoCircleIconButton(
                        size: 28,
                        onTap: _showStudioInfoDialog,
                        child: const Icon(Icons.priority_high_rounded, size: 15),
                      ),
                    ],
                  ),
                  if (!emb) const SizedBox(height: 12),

                  // 2. Công tắc chọn bộ đọc (một viên thuốc hai nửa)
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 270),
                      child: NeoDropletSegmented<bool>(
                    height: 36,
                    values: const [false, true],
                    selected: isVieNeu,
                    labelOf: (v) => v ? 'VieNeu V3 Turbo' : 'TTS hệ thống',
                    onChanged: (v) => c.updateSettings(s.copyWith(
                        ttsEngine: v
                            ? ReaderTtsEngine.vieNeuTurbo
                            : ReaderTtsEngine.systemTts)),
                  ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 3. Engine-Specific Configuration
                  if (isVieNeu)
                    _buildVieNeuSection(context, c, s)
                  else
                    _buildSystemTtsSection(context, c, s),

                  const SizedBox(height: 14),

                  // 4. Ambient Sound Section
                  _buildAmbientSection(context, c, s, neo, cs),
                ],
              ),
            ),
          ),
        );
      },
    );
  }


  Widget _cardHeader(IconData icon, String title, String? subtitle,
      {Widget? trailing}) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(boxShadow: neoDrop(context),
            color: BooknewColors.cobaltBlueSoft,
            shape: BoxShape.circle,
            border: Border.all(color: context.neo.inkBorder, width: 1.4),
          ),
          child: Icon(icon, size: 15, color: BooknewColors.cobaltBlue),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _stepper(
    String label,
    String value,
    VoidCallback onMinus,
    VoidCallback onPlus,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700))),
          NeoCircleIconButton(
              size: 28,
              onTap: onMinus,
              child: const Icon(Icons.remove_rounded, size: 15)),
          SizedBox(
            width: 66,
            child: Text(value,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700)),
          ),
          NeoCircleIconButton(
              size: 28,
              onTap: onPlus,
              child: const Icon(Icons.add_rounded, size: 15)),
        ],
      ),
    );
  }

  String _voiceLabel(StudioController c, String key) {
    if (key.isEmpty) return SystemVoices.automatic;
    for (final v in c.deviceVoices) {
      if (v.key == key) return v.label;
    }
    return SystemVoices.shortName(key);
  }

  Widget _voiceRow({
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onSelect,
    Widget? trailing,
  }) {
    return InkWell(
      onTap: onSelect,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected ? BooknewColors.cobaltBlue : null,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check_rounded,
                  size: 18, color: BooknewColors.cobaltBlue),
            if (trailing != null) ...[const SizedBox(width: 8), trailing],
          ],
        ),
      ),
    );
  }

  Widget _buildSystemTtsSection(
    BuildContext context,
    StudioController c,
    StudioSettings s,
  ) {
    final isPreviewing = c.activePreviewTag == 'studio_system_narrator';
    final advanced = s.advancedCustomEnabled;
    void preview() => c.toggleVoicePreview(
          tag: 'studio_system_narrator',
          sampleText: _samplePreviewText,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Cài đặt Giọng Hệ thống
        NeoCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () =>
                    setState(() => _systemExpanded = !_systemExpanded),
                child: _cardHeader(
                  Icons.record_voice_over_rounded,
                  'Cài đặt Giọng Hệ thống',
                  'Chọn giọng dẫn truyện, tinh chỉnh & giọng gốc offline',
                  trailing: Icon(
                    _systemExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                  ),
                ),
              ),
              if (_systemExpanded) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: NeoDropdown<String>(
                        expand: true,
                        title: 'Giọng hệ thống (${c.deviceVoices.length})',
                        values: [
                          '',
                          for (final v in c.deviceVoices) v.key,
                        ],
                        selected: s.selectedDeviceVoiceName ?? '',
                        labelOf: (key) => _voiceLabel(c, key),
                        onChanged: (key) =>
                            c.selectDeviceVoice(key.isEmpty ? null : key),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 100,
                      child: NeoSurfacePillButton(
                        text: isPreviewing ? 'Dừng' : 'Nghe thử',
                        height: 40,
                        leadingIcon: Icon(
                            isPreviewing
                                ? Icons.stop_rounded
                                : Icons.play_arrow_rounded,
                            size: 15),
                        onTap: preview,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Tùy chỉnh nâng cao
        NeoCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cardHeader(
                Icons.tune_rounded,
                'Tùy chỉnh nâng cao',
                null,
                trailing: NeoDropletSwitch(
                  value: advanced,
                  onChanged: (v) => c.updateSettings(
                      s.copyWith(advancedCustomEnabled: v)),
                ),
              ),
              IgnorePointer(
                ignoring: !advanced,
                child: Opacity(
                  opacity: advanced ? 1 : 0.4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _stepper(
                        'Độ cao',
                        '${s.pitch.toStringAsFixed(2)}x',
                        () => c.updateSettings(s.copyWith(
                            pitch: (s.pitch - 0.05).clamp(0.70, 1.45))),
                        () => c.updateSettings(s.copyWith(
                            pitch: (s.pitch + 0.05).clamp(0.70, 1.45))),
                      ),
                      _stepper(
                        'Tốc độ',
                        '${(s.speechRate * 2).toStringAsFixed(2)}x',
                        () => c.updateSettings(s.copyWith(
                            speechRate:
                                stepVoiceRate(s.speechRate, up: false))),
                        () => c.updateSettings(s.copyWith(
                            speechRate:
                                stepVoiceRate(s.speechRate, up: true))),
                      ),
                      _stepper(
                        'Ngắt câu',
                        '${s.sentencePauseMs}ms',
                        () => c.updateSettings(s.copyWith(
                            sentencePauseMs: (s.sentencePauseMs - 50)
                                .clamp(0, 1200)
                                .toInt())),
                        () => c.updateSettings(s.copyWith(
                            sentencePauseMs: (s.sentencePauseMs + 50)
                                .clamp(0, 1200)
                                .toInt())),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: NeoSurfacePillButton(
                                text: 'Nghe thử', height: 34, onTap: preview),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: NeoSurfacePillButton(
                              text: 'Mặc định',
                              height: 34,
                              onTap: c.resetAdvancedDefaults,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: NeoPrimaryButton(
                              text: 'OK',
                              height: 34,
                              onTap: () => ScaffoldMessenger.of(context)
                                  .showSnackBar(const SnackBar(
                                      content: Text('Đã lưu tùy chỉnh'))),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Giọng gốc trên thiết bị
        NeoCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cardHeader(
                Icons.smartphone_rounded,
                'Giọng gốc trên thiết bị (Offline)',
                'Tìm thấy ${c.deviceVoices.length} giọng offline',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    NeoCircleIconButton(
                      size: 32,
                      onTap: c.refreshDeviceVoices,
                      child: const Icon(Icons.refresh_rounded, size: 16),
                    ),
                    const SizedBox(width: 6),
                    NeoCircleIconButton(
                      size: 32,
                      onTap: () => setState(
                          () => _deviceVoicesOpen = !_deviceVoicesOpen),
                      child: AnimatedRotation(
                        turns: _deviceVoicesOpen ? 0.5 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: const Icon(Icons.keyboard_arrow_down_rounded,
                            size: 20),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              // Thu gọn: chỉ hiện giọng đang chọn; xổ ra mới thấy cả danh sách.
              if (!_deviceVoicesOpen)
                _voiceRow(
                  title: s.selectedDeviceVoiceName == null
                      ? 'Tự động (Ưu tiên chất lượng cao)'
                      : c.deviceVoices
                          .where((v) => v.key == s.selectedDeviceVoiceName)
                          .map((v) => v.name)
                          .firstWhere((_) => true,
                              orElse: () => s.selectedDeviceVoiceName!),
                  subtitle: 'Đang chọn · bấm mũi tên để xem các giọng khác',
                  selected: true,
                  onSelect: () =>
                      setState(() => _deviceVoicesOpen = true),
                ),
              if (_deviceVoicesOpen)
              _voiceRow(
                title: 'Tự động (Ưu tiên chất lượng cao)',
                subtitle: 'Dùng giọng mặc định của máy',
                selected: s.selectedDeviceVoiceName == null,
                onSelect: () => c.selectDeviceVoice(null),
              ),
              if (_deviceVoicesOpen)
              for (var i = 0; i < c.deviceVoices.length; i++) ...[
                const Divider(height: 1),
                _voiceRow(
                  title: c.deviceVoices[i].name,
                  subtitle: c.deviceVoices[i].description,
                  selected:
                      s.selectedDeviceVoiceName == c.deviceVoices[i].key,
                  onSelect: () =>
                      c.selectDeviceVoice(c.deviceVoices[i].key),
                  trailing: NeoCircleIconButton(
                    size: 30,
                    onTap: () => c.toggleVoicePreview(
                      tag: 'device_$i',
                      sampleText: _samplePreviewText,
                      deviceVoice: c.deviceVoices[i].key,
                    ),
                    child: Icon(
                        c.activePreviewTag == 'device_$i'
                            ? Icons.stop_rounded
                            : Icons.play_arrow_rounded,
                        size: 16),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVieNeuSection(
    BuildContext context,
    StudioController c,
    StudioSettings s,
  ) {
    final cs = Theme.of(context).colorScheme;
    final m = c.modelState;
    final draft = c.cloneDraft;
    // Nạp mô hình và tạo sẵn câu nghe thử của giọng đang chọn.
    if (m.phase == VieNeuModelPhase.ready && _warmed != c.selectedVieNeuVoice) {
      _warmed = c.selectedVieNeuVoice;
      VieNeuBridge.call<void>('warmup', {'voice': _warmed});
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Model Pack Status Card
        NeoCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.memory_rounded,
                      size: 20, color: BooknewColors.cobaltBlue),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Gói mô hình VieNeu V3 Turbo (48 kHz)',
                      style:
                          TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                    ),
                  ),
                  if (m.phase == VieNeuModelPhase.ready)
                    const Icon(Icons.check_circle_rounded,
                        size: 18, color: BooknewColors.emeraldGreen),
                ],
              ),
              const SizedBox(height: 6),
              Text(m.statusText,
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
              if (m.phase != VieNeuModelPhase.downloading) ...[
                const SizedBox(height: 8),
                _VariantTile(
                  selected: c.vieNeuInt8,
                  title: 'Bản 8-bit (khuyên dùng)',
                  note: 'Mát máy, chạy nhẹ nhàng, nghe nền ổn định. Dung lượng '
                      'khoảng 165 MB.',
                  badge: 'Khuyên dùng',
                  badgeColor: BooknewColors.emeraldGreen,
                  onTap: () => c.setVieNeuInt8(true),
                ),
                const SizedBox(height: 8),
                _VariantTile(
                  selected: !c.vieNeuInt8,
                  title: 'Bản gốc',
                  note: 'Chất lượng giọng đầy đủ nhất, nhưng nặng máy và dễ '
                      'nóng máy khi nghe lâu. Dung lượng khoảng 475 MB.',
                  badge: 'Nặng máy',
                  badgeColor: BooknewColors.coralRed,
                  onTap: () => c.setVieNeuInt8(false),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Chỉ tải một trong hai. Đổi lựa chọn thì bấm tải '
                      'bản tương ứng.',
                      style: TextStyle(
                          fontSize: 11, color: cs.onSurfaceVariant)),
                ),
              ],
              if (m.phase != VieNeuModelPhase.downloading &&
                  c.vieNeuInt8 &&
                  c.vieNeuFullOnDisk)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Gỡ bản đầy đủ?',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w900)),
                          content: const Text(
                              'Xóa bản VieNeu đầy đủ (~475 MB) khỏi máy. Bản '
                              'int8 đang dùng không bị ảnh hưởng. Muốn dùng '
                              'lại bản đầy đủ thì phải tải lại.',
                              style: TextStyle(fontSize: 13)),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Hủy')),
                            FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Gỡ')),
                          ],
                        ),
                      );
                      if (ok == true) await c.deleteVieNeuFullModel();
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: const Text('Gỡ bản đầy đủ (~475 MB) cho nhẹ máy',
                        style: TextStyle(fontSize: 12.5)),
                  ),
                ),
              const SizedBox(height: 10),
              if (m.phase == VieNeuModelPhase.downloading) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: m.progress.clamp(0.0, 1.0),
                  ),
                ),
                const SizedBox(height: 8),
                NeoSurfacePillButton(
                  text: 'Hủy tải',
                  height: 36,
                  onTap: c.cancelVieNeuDownload,
                ),
              ] else if (m.phase == VieNeuModelPhase.ready) ...[
                Row(
                  children: [
                    Expanded(
                      child: _StudioSlider(
                        label: 'Tốc độ AI',
                        format: (v) => '${(v * 2).toStringAsFixed(2)}x',
                        value: s.speechRate,
                        min: 0.3,
                        max: 0.8,
                        values: voiceRates(vieNeu: true),
                        onChanged: (v) =>
                            c.updateSettings(s.copyWith(speechRate: v)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TwoTapDeletePillButton(
                      label: 'Gỡ gói',
                      armedLabel: 'Xác nhận gỡ',
                      onConfirmedDelete: c.deleteVieNeuModels,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.vieNeuThreads == 3
                            ? 'CPU 3 luồng (nhanh hơn, nóng máy) · đang bật'
                            : 'CPU 3 luồng (nhanh hơn, nóng máy)',
                        style: TextStyle(
                            fontSize: 11.5, color: cs.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _ThreeThreadsToggle(
                      on: s.vieNeuThreads == 3,
                      onChanged: (v) => c.updateSettings(
                          s.copyWith(vieNeuThreads: v ? 3 : 2)),
                    ),
                  ],
                ),
              ] else
                NeoPrimaryButton(
                  text: 'Tải mô hình VieNeu V3 Turbo',
                  height: 42,
                  leadingIcon: const Icon(Icons.download_rounded,
                      size: 17, color: Colors.white),
                  onTap: c.downloadVieNeuModels,
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Thư viện giọng + nhân bản
        NeoCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Thư viện giọng', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: VieNeuVoiceBox(
                      voice: _voiceInfo(c, c.selectedVieNeuVoice),
                      onTap: () async {
                        final name = await showVieNeuVoiceLibrary(context,
                            selected: c.selectedVieNeuVoice,
                            onDelete: c.deleteCustomVieNeuVoice);
                        if (name != null) {
                          c.updateSettings(c.settings
                              .copyWith(selectedVieNeuVoiceId: name));
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 78,
                    child: NeoSurfacePillButton(
                      text: c.activePreviewTag == 'vieneu_selected'
                          ? 'Dừng'
                          : 'Thử',
                      height: 44,
                      onTap: () => c.previewVieNeu('vieneu_selected',
                          voice: c.selectedVieNeuVoice),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: neoRaised(context, radius: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _cloneOpen = !_cloneOpen),
                      child: Row(
                        children: [
                          const Text('Nhân bản giọng',
                              style: TextStyle(fontSize: 13)),
                          const SizedBox(width: 6),
                          Icon(
                              _cloneOpen
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 20,
                              color: BooknewColors.cobaltBlue),
                        ],
                      ),
                    ),
                    if (_cloneOpen) ...[
                      const SizedBox(height: 10),
                      NeoSurfacePillButton(
                        text: draft.sourceAudioName.isEmpty
                            ? 'Import âm thanh giọng mẫu'
                            : 'Mẫu: ${draft.sourceAudioName}',
                        height: 42,
                        leadingIcon:
                            const Icon(Icons.upload_file_rounded, size: 17),
                        onTap: c.pickCloneAudioSample,
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _cloneNameCtrl,
                        onChanged: (v) =>
                            c.updateCloneDraft(draft.copyWith(voiceName: v)),
                        decoration: const InputDecoration(
                            isDense: true, labelText: 'Tên giọng đọc mới'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _cloneDescCtrl,
                        onChanged: (v) =>
                            c.updateCloneDraft(draft.copyWith(description: v)),
                        decoration: const InputDecoration(
                            isDense: true, labelText: 'Mô tả'),
                      ),
                      NeoSwitchRow(
                        title: 'Lọc tạp âm & khử ồn giọng mẫu',
                        value: draft.denoiseEnabled,
                        onChanged: (v) => c.updateCloneDraft(
                            draft.copyWith(denoiseEnabled: v)),
                      ),
                      if (draft.statusMessage.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(draft.statusMessage,
                              style: TextStyle(fontSize: 11.5, color: cs.primary)),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: NeoSurfacePillButton(
                              text: draft.isExtracting ? 'Đang tạo…' : 'Tạo',
                              enabled: !draft.isExtracting,
                              height: 38,
                              onTap: c.createClonedVoiceDraft,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: NeoSurfacePillButton(
                              text: c.activePreviewTag == 'vieneu_draft'
                                  ? 'Dừng'
                                  : 'Nghe thử',
                              enabled: draft.readyToSave,
                              height: 38,
                              onTap: () => c.previewVieNeu('vieneu_draft',
                                  draft: true),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: NeoPrimaryButton(
                              text: 'Lưu',
                              enabled: draft.readyToSave,
                              height: 38,
                              onTap: () async {
                                await c.saveClonedVoice();
                                _cloneNameCtrl.clear();
                                _cloneDescCtrl.clear();
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  VieNeuVoiceInfo? _voiceInfo(StudioController c, String id) {
    for (final v in c.allVieNeuVoices) {
      if (v.id == id) {
        return VieNeuVoiceInfo(
            name: v.name,
            tag: v.region,
            description: v.description,
            isCustom: v.isCustomCloned);
      }
    }
    return null;
  }

  Widget _buildAmbientSection(
    BuildContext context,
    StudioController c,
    StudioSettings s,
    NeoBrutalistTokens neo,
    ColorScheme cs,
  ) {
    const info = {
      ReaderAmbientSound.eveningPiano: (
        Icons.music_note_rounded,
        'Piano chậm rãi, ấm áp dễ nghe sách'
      ),
      ReaderAmbientSound.softPiano: (
        Icons.favorite_rounded,
        'Giai điệu piano nhẹ nhàng, lắng đọng'
      ),
      ReaderAmbientSound.sereneMelody: (
        Icons.headphones_rounded,
        'Hòa âm êm dịu, thư thái tập trung'
      ),
      ReaderAmbientSound.warmDream: (
        Icons.graphic_eq_rounded,
        'Âm hưởng mềm mại, bay bổng nhẹ nhàng'
      ),
    };
    Widget round(IconData icon) => Container(
          width: 38,
          height: 38,
          decoration: neoRaised(context, radius: 99),
          child: Icon(icon, size: 20),
        );
    return NeoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NeoSwitchRow(
            icon: Icons.music_note_rounded,
            title: 'Âm thanh nền khi nghe sách',
            value: s.autoPlayAmbient,
            onChanged: (v) =>
                c.updateSettings(s.copyWith(autoPlayAmbient: v)),
          ),
          const SizedBox(height: 8),
          for (final entry in info.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GestureDetector(
                onTap: () => c.updateSettings(s.copyWith(
                    ambientSound: entry.key, clearCustomAmbient: true)),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: neoRaised(
                    context,
                    color: cs.surfaceContainerHighest,
                  ),
                  child: Row(
                    children: [
                      Icon(entry.value.$1,
                          size: 20,
                          color: s.ambientSound == entry.key &&
                                  s.selectedCustomAmbientId == null
                              ? BooknewColors.cobaltBlue
                              : null),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(entry.key.label,
                                style: const TextStyle(fontSize: 13.5)),
                            Text(entry.value.$2,
                                style: const TextStyle(fontSize: 11)),
                          ],
                        ),
                      ),
                      if (s.ambientSound == entry.key &&
                          s.selectedCustomAmbientId == null)
                        const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: Icon(Icons.check_circle_rounded,
                              color: BooknewColors.cobaltBlue, size: 20),
                        ),
                      GestureDetector(
                        onTap: () => c.togglePreviewBuiltinAmbient(entry.key),
                        child: round(
                            c.previewingAmbientKey == entry.key.assetKey
                                ? Icons.stop_rounded
                                : Icons.play_arrow_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          NeoSurfacePillButton(
            text: c.isImportingAmbient
                ? 'Đang nhập…'
                : '+ Nhập nhạc nền (.mp3 / .m4a / .wav)',
            height: 46,
            enabled: !c.isImportingAmbient,
            leadingIcon: const Icon(Icons.upload_file_rounded,
                size: 18, color: BooknewColors.cobaltBlue),
            onTap: c.importCustomAmbientTrack,
          ),
          if (c.customAmbientTracks.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('ÂM THANH NỀN ĐÃ NHẬP',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            ...c.customAmbientTracks.map((t) {
              final selected = s.selectedCustomAmbientId == t.id;
              final playing = c.previewingAmbientKey == t.id;
              return NeoTile(child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12),
                leading: IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    playing
                        ? Icons.stop_circle_rounded
                        : Icons.play_circle_fill_rounded,
                    color: playing
                        ? BooknewColors.coralRed
                        : BooknewColors.emeraldGreen,
                  ),
                  onPressed: () => c.togglePreviewCustomAmbient(t),
                ),
                title: Text(
                  t.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                  ),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  onPressed: () => c.deleteCustomAmbientTrack(t.id),
                ),
                onTap: () => c.updateSettings(
                  s.copyWith(
                      selectedCustomAmbientId: t.id,
                      ambientSound: ReaderAmbientSound.custom),
                ),
              ));
            }),
          ],
          const SizedBox(height: 6),
          _StudioSlider(
            label: 'Âm lượng nền',
            value: s.ambientVolume,
            min: 0.05,
            max: 1.0,
            onChanged: (v) => c.updateSettings(s.copyWith(ambientVolume: v)),
          ),
          
        ],
      ),
    );
  }
}

class _StudioSlider extends StatelessWidget {
  const _StudioSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.format,
    this.values,
  });

  final List<double>? values;
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String Function(double value)? format;

  @override
  Widget build(BuildContext context) {
    // Nhãn gọi đã kèm giá trị, ô giữa hiện phần trăm trong khoảng
    return NeoStepper(
      label: label,
      value: value.clamp(min, max).toDouble(),
      min: min,
      max: max,
      step: 0.05,
      values: values,
      format: format ?? (v) => '${(v * 100).round()}%',
      onChanged: onChanged,
    );
  }
}


/// Nút bật/tắt 3 luồng CPU: bật phải bấm lần 2 xác nhận, tắt thì bấm một lần.
class _ThreeThreadsToggle extends StatefulWidget {
  const _ThreeThreadsToggle({required this.on, required this.onChanged});

  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  State<_ThreeThreadsToggle> createState() => _ThreeThreadsToggleState();
}

class _ThreeThreadsToggleState extends State<_ThreeThreadsToggle> {
  bool _armed = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tap() {
    if (widget.on) {
      widget.onChanged(false);
      return;
    }
    if (_armed) {
      _timer?.cancel();
      setState(() => _armed = false);
      widget.onChanged(true);
    } else {
      setState(() => _armed = true);
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _armed = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.on;
    return NeoBrutalistPressBox(
      onTap: _tap,
      isPill: true,
      shadowOffset: 2,
      pressDepth: 1.5,
      containerColor: on
          ? BooknewColors.emeraldGreen
          : _armed
              ? BooknewColors.coralRed
              : Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        on ? 'Đang bật' : (_armed ? 'Bấm lại để bật' : 'Bật'),
        maxLines: 1,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: on || _armed
              ? Colors.white
              : Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }
}


/// Ô chọn bản mô hình VieNeu (bản gốc hoặc 8-bit).
class _VariantTile extends StatelessWidget {
  const _VariantTile({
    required this.selected,
    required this.title,
    required this.note,
    required this.badge,
    required this.badgeColor,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String note;
  final String badge;
  final Color badgeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: neoRaised(context, radius: 16).copyWith(
          border: Border.all(
            color: selected ? BooknewColors.cobaltBlue : cs.outlineVariant,
            width: selected ? 2.2 : 1.2,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 20,
              color: selected ? BooknewColors.cobaltBlue : cs.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(title,
                            style: const TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: badgeColor,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(badge,
                            style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Colors.white)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(note,
                      style: TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: cs.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
