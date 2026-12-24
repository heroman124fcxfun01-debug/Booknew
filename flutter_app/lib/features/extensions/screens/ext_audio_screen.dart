import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/widgets/lumia_dots.dart';
import '../../../core/widgets/neo_components.dart';
import '../state/ext_audio_player.dart';
import '../state/ext_store.dart';

/// Màn nghe sách nói của Kho mở rộng: bìa, thanh tua, tốc độ, danh sách chương.
class ExtAudioScreen extends StatefulWidget {
  const ExtAudioScreen({
    super.key,
    required this.ext,
    required this.item,
    required this.chapters,
    required this.start,
  });

  final ExtInfo ext;
  final ExtItem item;
  final List<ExtChapter> chapters;
  final int start;

  @override
  State<ExtAudioScreen> createState() => _ExtAudioScreenState();
}

class _ExtAudioScreenState extends State<ExtAudioScreen> {
  final player = ExtAudioPlayer.instance;
  static const _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    player.open(widget.ext, widget.item, widget.chapters, widget.start);
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final store = ExtStore.instance;
    final cover = store.coverFile(widget.item);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
      ),
      body: ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final mine = player.isCurrent(widget.item);
          final idx = mine ? player.index : widget.item.chapterIndex;
          final total = player.duration.inMilliseconds;
          final pos = player.position.inMilliseconds.clamp(0, total > 0 ? total : 1);
          return Column(
            children: [
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 130,
                  height: 186,
                  child: cover != null && cover.isNotEmpty
                      ? Image.file(File(cover),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              ColoredBox(color: cs.surfaceContainerHighest))
                      : ColoredBox(color: cs.surfaceContainerHighest),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  idx < widget.chapters.length ? widget.chapters[idx].title : '',
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
              if (player.error != null && mine)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                  child: Text(player.error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: cs.error)),
                ),
              const SizedBox(height: 6),
              if (mine && player.loading)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Column(children: [
                      const LumiaDots(),
                      if (player.phase.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: _PhaseText(player.phase, player.phaseSince),
                        ),
                    ]))
              else ...[
                Slider(
                  value: mine ? pos.toDouble() : 0,
                  max: (mine && total > 0 ? total : 1).toDouble(),
                  onChanged: mine && total > 0
                      ? (v) => player.seek(Duration(milliseconds: v.toInt()))
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(mine ? player.position : Duration.zero),
                          style: const TextStyle(fontSize: 11)),
                      Text(_fmt(mine ? player.duration : Duration.zero),
                          style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                      onPressed:
                          idx > 0 ? () => player.playChapter(idx - 1) : null,
                      icon: const Icon(Icons.skip_previous_rounded)),
                  IconButton(
                      onPressed: () => player.skip(-10),
                      icon: const Icon(Icons.replay_10_rounded)),
                  NeoCircleIconButton(
                    size: 56,
                    onTap: mine
                        ? player.toggle
                        : () => player.open(widget.ext, widget.item,
                            widget.chapters, widget.start),
                    child: Icon(
                        mine && player.playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 30),
                  ),
                  IconButton(
                      onPressed: () => player.skip(10),
                      icon: const Icon(Icons.forward_10_rounded)),
                  IconButton(
                      onPressed: idx + 1 < widget.chapters.length
                          ? () => player.playChapter(idx + 1)
                          : null,
                      icon: const Icon(Icons.skip_next_rounded)),
                ],
              ),
              TextButton(
                onPressed: () {
                  final i = _speeds.indexOf(player.speed);
                  player.setSpeed(_speeds[(i + 1) % _speeds.length]);
                },
                child: Text('Tốc độ ${player.speed}x'),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  itemCount: widget.chapters.length,
                  itemBuilder: (context, i) => ListTile(
                    dense: true,
                    selected: i == idx,
                    title: Text(widget.chapters[i].title,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () {
                      widget.item.chapterIndex = i;
                      widget.item.audioMs = 0;
                      player.open(widget.ext, widget.item, widget.chapters, i);
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Hiện bước đang chờ và số giây đã chờ.
class _PhaseText extends StatefulWidget {
  const _PhaseText(this.text, this.since);
  final String text;
  final int since;

  @override
  State<_PhaseText> createState() => _PhaseTextState();
}

class _PhaseTextState extends State<_PhaseText> {
  late final Timer _t =
      Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = (DateTime.now().millisecondsSinceEpoch - widget.since) ~/ 1000;
    return Text('${widget.text} ${s}s',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600));
  }
}
