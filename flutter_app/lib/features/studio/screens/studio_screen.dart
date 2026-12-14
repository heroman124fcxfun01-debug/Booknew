import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../ui/widgets/neo_components.dart';
import '../../../ui/widgets/neo_controls.dart';
import '../../../ui/widgets/neo_droplet_segmented.dart';
import '../../reader/models/reader_models.dart';
import '../models/studio_models.dart';
import '../state/studio_controller.dart';

/// Complete Tab 3: Studio Giọng Đọc & Âm Thanh ported from `StudioScreen.kt`.
class StudioScreen extends StatefulWidget {
  const StudioScreen({
    super.key,
    required this.controller,
  });

  final StudioController controller;

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  bool _systemExpanded = true;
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

        return SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 114),
                children: [
                  // 1. Header
                  Row(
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
                  const SizedBox(height: 12),

                  // 2. Công tắc chọn bộ đọc (một viên thuốc hai nửa)
                  NeoDropletSegmented<bool>(
                    height: 52,
                    values: const [false, true],
                    selected: isVieNeu,
                    labelOf: (v) => v ? 'VieNeu V3 Turbo' : 'TTS hệ thống',
                    onChanged: (v) => c.updateSettings(s.copyWith(
                        ttsEngine: v
                            ? ReaderTtsEngine.vieNeuTurbo
                            : ReaderTtsEngine.systemTts)),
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
          decoration: BoxDecoration(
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
                    maxLines: 1,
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
                      child: NeoDropdown<StudioVoicePreset>(
                        expand: true,
                        title: 'Giọng hệ thống',
                        values: StudioVoicePreset.values,
                        selected: s.narratorPreset,
                        labelOf: (p) => p.displayName,
                        onChanged: (v) => c.updateSettings(s.copyWith(
                          narratorPreset: v,
                          pitch: advanced ? s.pitch : v.defaultPitch,
                          speechRate: advanced ? s.speechRate : v.defaultRate,
                        )),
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
                                (s.speechRate - 0.05).clamp(0.25, 0.95))),
                        () => c.updateSettings(s.copyWith(
                            speechRate:
                                (s.speechRate + 0.05).clamp(0.25, 0.95))),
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
                trailing: NeoCircleIconButton(
                  size: 32,
                  onTap: c.refreshDeviceVoices,
                  child: const Icon(Icons.refresh_rounded, size: 16),
                ),
              ),
              const SizedBox(height: 6),
              _voiceRow(
                title: 'Tự động (Ưu tiên chất lượng cao)',
                subtitle: 'Dùng giọng mặc định của máy',
                selected: s.selectedDeviceVoiceName == null,
                onSelect: () =>
                    c.updateSettings(s.copyWith(clearDeviceVoice: true)),
              ),
              for (var i = 0; i < c.deviceVoices.length; i++) ...[
                const Divider(height: 1),
                _voiceRow(
                  title: 'Giọng #${i + 1}',
                  subtitle: c.deviceVoices[i],
                  selected: s.selectedDeviceVoiceName == c.deviceVoices[i],
                  onSelect: () => c.updateSettings(s.copyWith(
                      selectedDeviceVoiceName: c.deviceVoices[i])),
                  trailing: NeoCircleIconButton(
                    size: 30,
                    onTap: () => c.toggleVoicePreview(
                      tag: 'device_$i',
                      sampleText: _samplePreviewText,
                      deviceVoice: c.deviceVoices[i],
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
                        min: 0.25,
                        max: 0.90,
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

        // 2. VieNeu Voice Library
        NeoCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'THƯ VIỆN GIỌNG VIENEU (${c.allVieNeuVoices.length})',
                style:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              ...c.allVieNeuVoices.map((v) {
                final selected = c.selectedVieNeuVoice == v.id;
                final previewTag = 'vieneu_${v.id}';
                final playing = c.activePreviewTag == previewTag;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => c.updateSettings(
                        s.copyWith(selectedVieNeuVoiceId: v.id)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: selected
                            ? BooknewColors.amberGoldSoft
                            : context.neo.secondaryPaper,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? context.neo.inkBorder
                              : Colors.transparent,
                          width: 1.3,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            size: 18,
                            color: selected
                                ? BooknewColors.neoInkLight
                                : cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${v.name} · ${v.region}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: selected
                                        ? BooknewColors.neoInkLight
                                        : cs.onSurface,
                                  ),
                                ),
                                Text(
                                  v.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: selected
                                        ? BooknewColors.neoInkLight
                                            .withValues(alpha: 0.78)
                                        : cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              playing
                                  ? Icons.stop_circle_rounded
                                  : Icons.play_circle_fill_rounded,
                              color: playing
                                  ? BooknewColors.coralRed
                                  : BooknewColors.cobaltBlue,
                            ),
                            onPressed: () =>
                                c.previewVieNeu(previewTag, voice: v.id),
                          ),
                          if (v.isCustomCloned)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 18),
                              onPressed: () => c.deleteCustomVieNeuVoice(v.id),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Voice Cloning Card (3-8s sample)
        NeoCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'NHÂN BẢN GIỌNG NÓI TỪ MẪU 3–8 GIÂY',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              NeoSurfacePillButton(
                text: draft.sourceAudioName.isEmpty
                    ? '+ Chọn tệp giọng mẫu (.wav)'
                    : 'Mẫu: ${draft.sourceAudioName}',
                height: 40,
                leadingIcon: const Icon(Icons.upload_file_rounded, size: 17),
                onTap: c.pickCloneAudioSample,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _cloneNameCtrl,
                onChanged: (v) =>
                    c.updateCloneDraft(draft.copyWith(voiceName: v)),
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Tên giọng nhân bản',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _cloneDescCtrl,
                onChanged: (v) =>
                    c.updateCloneDraft(draft.copyWith(description: v)),
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Mô tả ngắn (tùy chọn)',
                  border: OutlineInputBorder(),
                ),
              ),
              NeoSwitchRow(
                title: 'Khử nhiễu nền trước khi trích xuất',
                value: draft.denoiseEnabled,
                onChanged: (v) =>
                    c.updateCloneDraft(draft.copyWith(denoiseEnabled: v)),
              ),
              if (draft.readyToSave) ...[
                NeoSurfacePillButton(
                  text: c.activePreviewTag == 'vieneu_draft'
                      ? 'Dừng nghe thử'
                      : 'Nghe thử bản nháp',
                  height: 36,
                  onTap: () => c.previewVieNeu('vieneu_draft', draft: true),
                ),
                const SizedBox(height: 8),
              ],
              if (draft.statusMessage.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    draft.statusMessage,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: cs.primary,
                    ),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: NeoSurfacePillButton(
                      text: draft.isExtracting
                          ? 'Đang trích xuất…'
                          : 'Tạo bản nháp',
                      enabled: !draft.isExtracting,
                      height: 40,
                      onTap: c.createClonedVoiceDraft,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: NeoPrimaryButton(
                      text: 'Lưu giọng mới',
                      enabled: draft.readyToSave,
                      height: 40,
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
          ),
        ),
      ],
    );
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
                          size: 24,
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
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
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
              );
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
  });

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
      format: format ?? (v) => '${(v * 100).round()}%',
      onChanged: onChanged,
    );
  }
}
