part of 'reader_overlays.dart';

/// Complete Audio, TTS, Character Voice Casting & Pronunciation Dictionary Sheet.
Future<void> showReaderAudioSettingsSheet({
  required BuildContext context,
  required AdvancedReaderSettings settings,
  required ReaderAudioController audioController,
  required List<LibraryChapterContent> chapters,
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
    builder: (ctx) => readerAudioBody(ctx,
        settings: settings,
        audioController: audioController,
        chapters: chapters,
        onChanged: onChanged),
  );
}

/// Nội dung cài đặt nghe sách (dùng riêng hoặc trong bảng cài đặt gộp).
Widget readerAudioBody(
  BuildContext ctx, {
  required AdvancedReaderSettings settings,
  required ReaderAudioController audioController,
  required List<LibraryChapterContent> chapters,
  required ValueChanged<AdvancedReaderSettings> onChanged,
  double fraction = 0.5,
}) {
  final context = ctx;
  final wordCtrl = TextEditingController();
  final spokenCtrl = TextEditingController();
  bool isGlobalRule = true;
  bool showAdvanced = false;


      var local = settings;
      return StatefulBuilder(
        builder: (ctx, setS) {
          void emit(AdvancedReaderSettings next) {
            setS(() => local = next);
            onChanged(next);
          }

          const basePitch = 1.0;
          final advanced = local.ttsSpeechRate != 0.5 ||
              (local.ttsPitch - basePitch).abs() > 0.001 ||
              showAdvanced;
          final vieNeu = local.ttsEngine == ReaderTtsEngine.vieNeuTurbo;

          return AnimatedBuilder(
            animation: audioController,
            builder: (_, __) => Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: DraggableScrollableSheet(
              initialChildSize: fraction,
              minChildSize: fraction * 0.6,
              maxChildSize: fraction,
              expand: false,
              builder: (_, scrollCtrl) => Column(
                children: [
                  const NeoSheetHeader(
                    title: 'Cài đặt nghe sách',
                    subtitle: 'Giọng dẫn truyện, tinh chỉnh TTS & âm thanh nền',
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(18, 14, 20, 24),
                      children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 270),
                      child: NeoDropletSegmented<ReaderTtsEngine>(
                    height: 36,
                    values: ReaderTtsEngine.values,
                    selected: local.ttsEngine,
                    labelOf: (e) => e == ReaderTtsEngine.vieNeuTurbo
                        ? 'VieNeu V3 Turbo'
                        : 'TTS hệ thống',
                    onChanged: (e) => emit(local.copyWith(ttsEngine: e)),
                  ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (vieNeu)
                    _VieNeuVoicePicker(
                        controller: audioController,
                        onPicked: (name) async {
                          if (!isKokoroVoice(name)) {
                            await StudioController.current
                                ?.adoptVieNeuVoice(name);
                          }
                          await audioController.pickVoice(name);
                        })
                  else
                    _SystemVoicePicker(
                      controller: audioController,
                      selected: local.ttsVoiceProfile,
                      onChanged: (key) => emit(withSystemVoice(local, key)),
                    ),
                  const SizedBox(height: 14),
                  if (!vieNeu) Container(
                    padding: const EdgeInsets.all(12),
                    decoration: neoRaised(context),
                    child: Column(
                      children: [
                        NeoSwitchRow(
                          icon: Icons.tune_rounded,
                          title: 'Tùy chỉnh nâng cao',
                          value: advanced,
                          onChanged: (v) {
                            showAdvanced = v;
                            emit(v
                                ? local.copyWith()
                                : local.copyWith(
                                    ttsSpeechRate: 0.5, ttsPitch: basePitch));
                          },
                        ),
                        NeoStepper(
                          enabled: advanced,
                          label: 'Độ cao',
                          value: local.ttsPitch,
                          min: 0.7,
                          max: 1.45,
                          step: 0.05,
                          format: (v) => '${v.toStringAsFixed(2)}x',
                          onChanged: (v) => emit(local.copyWith(ttsPitch: v)),
                        ),
                        NeoStepper(
                          enabled: advanced,
                          label: 'Tốc độ',
                          value: local.ttsSpeechRate,
                          min: 0.25,
                          max: 1.0,
                          step: 0.05,
                          values: voiceRates(),
                          format: (v) => '${(v * 2).toStringAsFixed(2)}x',
                          onChanged: (v) =>
                              emit(local.copyWith(ttsSpeechRate: v)),
                        ),
                        NeoStepper(
                          enabled: advanced,
                          label: 'Ngắt câu',
                          value: local.ttsParagraphPauseMs.toDouble(),
                          min: 0,
                          max: 1200,
                          step: 50,
                          format: (v) => '${v.round()}ms',
                          onChanged: (v) => emit(local.copyWith(
                              ttsParagraphPauseMs: v.round())),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  NeoSwitchRow(
                    title: 'Tô sáng từng từ khi đang đọc',
                    value: local.ttsHighlightWord,
                    onChanged: (v) => emit(local.copyWith(ttsHighlightWord: v)),
                  ),
                  const Text('Hẹn giờ tắt', style: TextStyle(fontSize: 13.5)),
                  const SizedBox(height: 8),
                  NeoDropletSegmented<int>(
                    values: const [0, 15, 30, 45, 60],
                    selected: local.sleepTimerMinutes,
                    labelOf: (m) => m == 0 ? 'Tắt' : "$m'",
                    onChanged: (m) =>
                        emit(local.copyWith(sleepTimerMinutes: m)),
                  ),
                  const SizedBox(height: 12),
                  NeoSwitchRow(
                    icon: Icons.music_note_rounded,
                    title: 'Âm thanh nền',
                    value: local.ambientSound != ReaderAmbientSound.none,
                    onChanged: (v) => emit(local.copyWith(
                        ambientSound: v
                            ? ReaderAmbientSound.eveningPiano
                            : ReaderAmbientSound.none)),
                  ),
                  _AmbientPicker(
                    settings: local,
                    onChanged: emit,
                  ),
                  if (local.ambientSound != ReaderAmbientSound.none)
                    NeoStepper(
                      label: 'Âm lượng nền',
                      value: local.ambientVolume,
                      min: 0.05,
                      max: 0.9,
                      step: 0.05,
                      format: (v) => '${(v * 100).round()}%',
                      onChanged: (v) => emit(local.copyWith(ambientVolume: v)),
                    ),
                  const SizedBox(height: 10),
                  _JinglePicker(
                    title: 'Nhạc mở đầu chương',
                    selected: local.chapterIntro,
                    onChanged: (v) => emit(local.copyWith(chapterIntro: v)),
                    onPreview: () => audioController.previewJingle('intro'),
                  ),
                  const SizedBox(height: 8),
                  _JinglePicker(
                    title: 'Nhạc kết chương',
                    selected: local.chapterOutro,
                    onChanged: (v) => emit(local.copyWith(chapterOutro: v)),
                    onPreview: () => audioController.previewJingle('outro'),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Nhạc: Kevin MacLeod (incompetech.com), CC BY 4.0, '
                      'đã cắt ngắn và chỉnh âm lượng.',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                  const Divider(height: 26),
                  // 4. Chế độ giọng nhân vật
                  ReaderCastSection(
                      controller: audioController, chapters: chapters),

                  const Divider(height: 20),
                  // 5. Pronunciation Dictionary
                  const Text('TỪ ĐIỂN PHÁT ÂM RIÊNG',
                      style:
                          TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: wordCtrl,
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: 'Từ gốc (vd: Harry)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: spokenCtrl,
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: 'Đọc là (vd: Ha-ri)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      NeoDropletSwitch(
                        value: isGlobalRule,
                        onChanged: (v) => setS(() => isGlobalRule = v),
                      ),
                      const SizedBox(width: 8),
                      Text(isGlobalRule ? 'Toàn ứng dụng' : 'Chỉ sách này',
                          style: const TextStyle(fontSize: 12)),
                      const Spacer(),
                      SizedBox(
                        width: 148,
                        child: NeoPrimaryButton(
                          text: '+ Thêm phát âm',
                          height: 36,
                          onTap: () async {
                            await audioController.addPronunciationRule(
                              sourceWord: wordCtrl.text,
                              spokenAs: spokenCtrl.text,
                              isGlobal: isGlobalRule,
                            );
                            wordCtrl.clear();
                            spokenCtrl.clear();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...audioController.pronunciationRules.map((r) => NeoTile(child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.symmetric(horizontal: 12),
                        title: Text(
                          '${r.sourceWord}  →  ${r.spokenAs}',
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          r.isGlobal ? 'Áp dụng mọi sách' : 'Chỉ sách hiện tại',
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 18),
                          onPressed: () =>
                              audioController.deletePronunciationRule(r.id),
                        ),
                      ))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            ),
          );
        },
      );
    }

/// Một danh sách duy nhất: nhạc nền có sẵn rồi tới nhạc tự nhập.
class _AmbientPicker extends StatelessWidget {
  const _AmbientPicker({required this.settings, required this.onChanged});

  final AdvancedReaderSettings settings;
  final ValueChanged<AdvancedReaderSettings> onChanged;

  static const _file = 'file:';

  @override
  Widget build(BuildContext context) {
    final studio = StudioController.current;
    if (studio == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: studio,
      builder: (context, _) {
        final tracks = {
          for (final t in studio.customAmbientTracks)
            '$_file${t.filePath}': t.title,
        };
        final builtin = {
          for (final v in ReaderAmbientSound.values)
            if (v != ReaderAmbientSound.custom) v.name: v,
        };
        var selected = settings.ambientSound.name;
        if (settings.ambientSound == ReaderAmbientSound.custom) {
          final key = '$_file${settings.ambientCustomPath}';
          selected = tracks.containsKey(key) ? key : ReaderAmbientSound.none.name;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NeoDropdown<String>(
              expand: true,
              title: 'Âm thanh nền',
              values: [...builtin.keys, ...tracks.keys],
              selected: selected,
              labelOf: (k) => tracks[k] ?? builtin[k]?.label ?? '',
              onChanged: (k) => onChanged(k.startsWith(_file)
                  ? settings.copyWith(
                      ambientSound: ReaderAmbientSound.custom,
                      ambientCustomPath: k.substring(_file.length),
                    )
                  : settings.copyWith(ambientSound: builtin[k])),
            ),
            const SizedBox(height: 10),
            NeoBlockButton(
              text: 'Nhập nhạc nền từ máy',
              icon: Icons.upload_file_rounded,
              height: 40,
              enabled: !studio.isImportingAmbient,
              onTap: () async {
                final before = studio.customAmbientTracks.length;
                await studio.importCustomAmbientTrack();
                if (studio.customAmbientTracks.length == before) return;
                onChanged(settings.copyWith(
                  ambientSound: ReaderAmbientSound.custom,
                  ambientCustomPath: studio.customAmbientTracks.first.filePath,
                ));
              },
            ),
          ],
        );
      },
    );
  }
}

/// Chọn nhạc đầu/cuối chương: có sẵn hoặc bài đã nhập từ máy.
class _JinglePicker extends StatelessWidget {
  const _JinglePicker({
    required this.title,
    required this.selected,
    required this.onChanged,
    required this.onPreview,
  });

  final String title;
  final String selected;
  final ValueChanged<String> onChanged;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final studio = StudioController.current;
    Widget picker() {
      final labels = <String, String>{
        kJingleOff: 'Theo nhạc nền',
        ...kJingleStyles,
        for (final t in studio?.customAmbientTracks ?? const [])
          '$kJingleFile${t.filePath}': t.title,
      };
      return Row(
        children: [
          Expanded(
            child: NeoDropdown<String>(
              expand: true,
              title: title,
              values: [...labels.keys],
              selected: labels.containsKey(selected) ? selected : kJingleOff,
              labelOf: (k) => '$title: ${labels[k] ?? ''}',
              onChanged: onChanged,
            ),
          ),
          IconButton(
            tooltip: 'Nghe thử',
            icon: const Icon(Icons.play_circle_outline_rounded),
            onPressed: onPreview,
          ),
        ],
      );
    }

    if (studio == null) return picker();
    return AnimatedBuilder(animation: studio, builder: (_, __) => picker());
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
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
        const SizedBox(height: 6),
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

/// Đổi giọng máy thì trả cao độ về gốc của giọng đó.
AdvancedReaderSettings withSystemVoice(
        AdvancedReaderSettings settings, String key) =>
    settings.copyWith(ttsVoiceProfile: key, ttsPitch: 1.0);

/// Toàn bộ giọng TTS của máy, đúng tên máy báo.
class _SystemVoicePicker extends StatefulWidget {
  const _SystemVoicePicker({
    required this.controller,
    required this.selected,
    required this.onChanged,
  });

  final ReaderAudioController controller;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  State<_SystemVoicePicker> createState() => _SystemVoicePickerState();
}

class _SystemVoicePickerState extends State<_SystemVoicePicker> {
  late final Future<List<SystemVoice>> _voices =
      widget.controller.systemVoices();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<SystemVoice>>(
      future: _voices,
      builder: (context, snapshot) {
        final labels = {
          '': SystemVoices.automatic,
          for (final v in snapshot.data ?? const <SystemVoice>[])
            v.key: v.label,
        };
        return NeoDropdown<String>(
          expand: true,
          title: 'Giọng hệ thống (${labels.length - 1})',
          values: labels.keys.toList(),
          selected: widget.selected,
          labelOf: (key) => labels[key] ?? SystemVoices.shortName(key),
          onChanged: widget.onChanged,
        );
      },
    );
  }
}

/// Chọn giọng VieNeu ngay trong trình đọc (đổi là đọc bằng giọng mới ngay).
class _VieNeuVoicePicker extends StatefulWidget {
  const _VieNeuVoicePicker(
      {required this.controller, required this.onPicked});

  final ReaderAudioController controller;

  final Future<void> Function(String name) onPicked;

  @override
  State<_VieNeuVoicePicker> createState() => _VieNeuVoicePickerState();
}

class _VieNeuVoicePickerState extends State<_VieNeuVoicePicker> {
  List<VieNeuVoiceInfo> _voices = const [];
  String _selected = VieNeuBridge.defaultVoice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final voices = await VieNeuBridge.voices();
      final selected = await widget.controller.currentVoice();
      if (!mounted) return;
      setState(() {
        _voices = voices;
        _selected = selected;
      });
    } catch (_) {}
  }

  Future<void> _select(String name) async {
    setState(() => _selected = name);
    await widget.onPicked(name);
  }

  @override
  Widget build(BuildContext context) {
    if (_voices.isEmpty) {
      return const Text('Chưa có danh sách giọng (tải gói VieNeu trong Studio)',
          style: TextStyle(fontSize: 12));
    }
    VieNeuVoiceInfo? current;
    for (final v in [
      ..._voices,
      ...kokoroVoiceInfos('en'),
      ...kokoroVoiceInfos('zh'),
    ]) {
      if (v.name == _selected) current = v;
    }
    return VieNeuVoiceBox(
      voice: current ?? _voices.first,
      onTap: () async {
        final name = await showVieNeuVoiceLibrary(context,
            selected: _selected,
            bookLanguage: widget.controller.bookLanguage);
        if (name != null) await _select(name);
      },
    );
  }
}
