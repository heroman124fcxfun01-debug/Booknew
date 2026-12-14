import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../ui/widgets/neo_components.dart';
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
      'BookTiflo xin chào! Ánh trăng dịu nhẹ phủ xuống khu vườn yên tĩnh, sẵn sàng cùng bạn lắng nghe những trang sách hay.';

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
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: isVieNeu
                              ? BookTifloColors.amberGoldSoft
                              : BookTifloColors.cobaltBlueSoft,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: neo.inkBorder, width: 1.2),
                        ),
                        child: Text(
                          isVieNeu ? 'VieNeu V3 Turbo' : 'TTS Hệ thống',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: BookTifloColors.neoInkLight,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // 2. Engine Mode Selector
                  NeoCard(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        Expanded(
                          child: _EnginePillChoice(
                            title: 'TTS Hệ thống',
                            subtitle: 'Nhẹ · Offline 100%',
                            selected: !isVieNeu,
                            onTap: () => c.updateSettings(
                              s.copyWith(ttsEngine: ReaderTtsEngine.systemTts),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _EnginePillChoice(
                            title: 'VieNeu V3 Turbo',
                            subtitle: 'AI 48 kHz · Nhân bản',
                            selected: isVieNeu,
                            onTap: () => c.updateSettings(
                              s.copyWith(
                                  ttsEngine: ReaderTtsEngine.vieNeuTurbo),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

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

  Widget _buildSystemTtsSection(
    BuildContext context,
    StudioController c,
    StudioSettings s,
  ) {
    final cs = Theme.of(context).colorScheme;
    final isPreviewing = c.activePreviewTag == 'studio_system_narrator';

    return NeoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _systemExpanded = !_systemExpanded),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: BookTifloColors.cobaltBlue,
                    shape: BoxShape.circle,
                    border:
                        Border.all(color: context.neo.inkBorder, width: 1.4),
                  ),
                  child: const Icon(Icons.record_voice_over_rounded,
                      size: 16, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Cài đặt Giọng Hệ thống',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w900),
                      ),
                      Text(
                        'Chọn giọng dẫn truyện, tinh chỉnh & giọng gốc offline',
                        style: TextStyle(
                            fontSize: 11, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Icon(
                  _systemExpanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                ),
              ],
            ),
          ),
          if (_systemExpanded) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<StudioVoicePreset>(
                    value: s.narratorPreset,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: 'Giọng dẫn truyện mặc định',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: StudioVoicePreset.values
                        .map((p) => DropdownMenuItem(
                              value: p,
                              child: Text(
                                p.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      c.updateSettings(s.copyWith(
                        narratorPreset: v,
                        pitch: s.advancedCustomEnabled
                            ? s.pitch
                            : v.defaultPitch,
                        speechRate: s.advancedCustomEnabled
                            ? s.speechRate
                            : v.defaultRate,
                      ));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 96,
                  child: NeoPrimaryButton(
                    text: isPreviewing ? 'Dừng' : 'Nghe thử',
                    height: 44,
                    color: isPreviewing
                        ? BookTifloColors.coralRed
                        : BookTifloColors.cobaltBlue,
                    onTap: () => c.toggleVoicePreview(
                      tag: 'studio_system_narrator',
                      sampleText: _samplePreviewText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('Tùy chỉnh nâng cao (Tốc độ / Cao độ / Nghỉ câu)',
                  style:
                      TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
              value: s.advancedCustomEnabled,
              onChanged: (v) =>
                  c.updateSettings(s.copyWith(advancedCustomEnabled: v)),
            ),
            if (s.advancedCustomEnabled) ...[
              _StudioSlider(
                label: 'Tốc độ đọc (${(s.speechRate * 2).toStringAsFixed(2)}×)',
                value: s.speechRate,
                min: 0.25,
                max: 0.95,
                onChanged: (v) => c.updateSettings(s.copyWith(speechRate: v)),
              ),
              _StudioSlider(
                label: 'Cao độ giọng (${s.pitch.toStringAsFixed(2)})',
                value: s.pitch,
                min: 0.70,
                max: 1.45,
                onChanged: (v) => c.updateSettings(s.copyWith(pitch: v)),
              ),
              _StudioSlider(
                label: 'Nghỉ giữa câu (${s.sentencePauseMs} ms)',
                value: s.sentencePauseMs.toDouble(),
                min: 0,
                max: 1200,
                onChanged: (v) =>
                    c.updateSettings(s.copyWith(sentencePauseMs: v.round())),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: c.resetAdvancedDefaults,
                  icon: const Icon(Icons.restart_alt_rounded, size: 16),
                  label: const Text('Đặt lại mặc định',
                      style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
            const Divider(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'GIỌNG GỐC OFFLINE TRÊN MÁY (${c.deviceVoices.length})',
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w900),
                  ),
                ),
                TextButton(
                  onPressed: c.refreshDeviceVoices,
                  child: const Text('Quét lại', style: TextStyle(fontSize: 11.5)),
                ),
              ],
            ),
            if (c.deviceVoices.isEmpty)
              Text(
                'Sử dụng giọng Tiếng Việt mặc định của bộ máy TTS Android/iOS.',
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Mặc định hệ thống',
                        style: TextStyle(fontSize: 11)),
                    selected: s.selectedDeviceVoiceName == null,
                    onSelected: (_) =>
                        c.updateSettings(s.copyWith(clearDeviceVoice: true)),
                  ),
                  ...c.deviceVoices.take(8).map((v) => ChoiceChip(
                        label: Text(v, style: const TextStyle(fontSize: 10.5)),
                        selected: s.selectedDeviceVoiceName == v,
                        onSelected: (_) => c.updateSettings(
                            s.copyWith(selectedDeviceVoiceName: v)),
                      )),
                ],
              ),
          ],
        ],
      ),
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
                      size: 20, color: BookTifloColors.cobaltBlue),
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
                        size: 18, color: BookTifloColors.emeraldGreen),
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
                        label: 'Tốc độ AI (${(s.speechRate * 2).toStringAsFixed(2)}×)',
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
                Row(
                  children: [
                    const Text('Bước suy luận (Steps): ',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    ...const [4, 8, 16].map((st) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text('$st'),
                            selected: s.vieNeuSteps == st,
                            onSelected: (_) =>
                                c.updateSettings(s.copyWith(vieNeuSteps: st)),
                          ),
                        )),
                  ],
                ),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Lọc khử rè & làm rõ âm gió (Anti-Lisp)',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700)),
                  value: s.vieNeuClarityBoost,
                  onChanged: (v) =>
                      c.updateSettings(s.copyWith(vieNeuClarityBoost: v)),
                ),
              ] else
                NeoPrimaryButton(
                  text: 'Tải & Kích hoạt gói VieNeu V3 Turbo (${m.sizeMb} MB)',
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
                final selected = s.selectedVieNeuVoiceId == v.id;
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
                            ? BookTifloColors.amberGoldSoft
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
                                ? BookTifloColors.neoInkLight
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
                                        ? BookTifloColors.neoInkLight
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
                                        ? BookTifloColors.neoInkLight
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
                                  ? BookTifloColors.coralRed
                                  : BookTifloColors.cobaltBlue,
                            ),
                            onPressed: () => c.toggleVoicePreview(
                              tag: previewTag,
                              sampleText: _samplePreviewText,
                              overridePitch: v.pitchHint,
                            ),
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
                    ? '+ Chọn tệp giọng mẫu (.wav / .mp3 / .m4a)'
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
              SwitchListTile.adaptive(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Khử nhiễu nền trước khi trích xuất',
                    style:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                value: draft.denoiseEnabled,
                onChanged: (v) =>
                    c.updateCloneDraft(draft.copyWith(denoiseEnabled: v)),
              ),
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
    return NeoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.headphones_rounded,
                  size: 19, color: BookTifloColors.emeraldGreen),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Âm thanh nền đọc sách',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                ),
              ),
              TextButton.icon(
                onPressed:
                    c.isImportingAmbient ? null : c.importCustomAmbientTrack,
                icon: const Icon(Icons.audio_file_rounded, size: 16),
                label: Text(
                  c.isImportingAmbient ? 'Đang nhập…' : '+ Nhập MP3',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: ReaderAmbientSound.values.map((track) {
              return ChoiceChip(
                label: Text(track.label, style: const TextStyle(fontSize: 11.5)),
                selected: s.ambientSound == track &&
                    s.selectedCustomAmbientId == null,
                onSelected: (_) => c.updateSettings(
                  s.copyWith(ambientSound: track, clearCustomAmbient: true),
                ),
              );
            }).toList(),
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
                        ? BookTifloColors.coralRed
                        : BookTifloColors.emeraldGreen,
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
                  s.copyWith(selectedCustomAmbientId: t.id),
                ),
              );
            }),
          ],
          const SizedBox(height: 6),
          _StudioSlider(
            label: 'Âm lượng nền (${(s.ambientVolume * 100).round()}%)',
            value: s.ambientVolume,
            min: 0.05,
            max: 1.0,
            onChanged: (v) => c.updateSettings(s.copyWith(ambientVolume: v)),
          ),
          SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Tự động phát âm nền khi bật nghe đọc sách',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            value: s.autoPlayAmbient,
            onChanged: (v) =>
                c.updateSettings(s.copyWith(autoPlayAmbient: v)),
          ),
        ],
      ),
    );
  }
}

class _EnginePillChoice extends StatelessWidget {
  const _EnginePillChoice({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;
    return NeoBrutalistPressBox(
      onTap: onTap,
      cornerRadius: 12,
      shadowOffset: selected ? 2.5 : 1.5,
      containerColor:
          selected ? BookTifloColors.amberGold : neo.secondaryPaper,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Column(
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              color: selected ? BookTifloColors.neoInkLight : cs.onSurface,
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: selected
                  ? BookTifloColors.neoInkLight.withValues(alpha: 0.78)
                  : cs.onSurfaceVariant,
            ),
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
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
