import '../../../core/widgets/neo_controls.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../models/library_models.dart';
import '../state/library_controller.dart';
import 'library_book_cover.dart';
import 'library_dialogs.dart';

enum _AudiobookSubTab { all, collections }

/// Complete External Audiobooks ("Sách nói") tab inside Book Library.
/// Ported from `LibraryAudiobooksSection.kt`:
/// - "+ Thêm sách nói" amber 3D pill
/// - 2 sub-tabs: "Tất cả" & "Bộ sưu tập"
/// - Independent Audiobook Collections CRUD
/// - Audiobook cards with styled covers, progress, 3-dot overflow menu
/// - Inline floating Mini Audio Player with Play/Pause, ±10s seek, Speed cycle, Stop
class LibraryAudiobooksSection extends StatefulWidget {
  const LibraryAudiobooksSection({
    super.key,
    required this.controller,
    required this.searchQuery,
  });

  final LibraryController controller;
  final String searchQuery;

  @override
  State<LibraryAudiobooksSection> createState() =>
      _LibraryAudiobooksSectionState();
}

class _LibraryAudiobooksSectionState extends State<LibraryAudiobooksSection> {
  _AudiobookSubTab _subTab = _AudiobookSubTab.all;
  String? _openedCollectionId;

  static const _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;
    final q = normalizeVietnameseQuery(widget.searchQuery);

    final colMatches =
        c.audiobookCollections.where((col) => col.id == _openedCollectionId);
    final activeCol = colMatches.isEmpty ? null : colMatches.first;

    final baseItems = (_subTab == _AudiobookSubTab.collections && activeCol != null)
        ? c.audiobooks.where((a) => activeCol.audiobookIds.contains(a.id)).toList()
        : c.audiobooks;

    final filteredItems = q.isEmpty
        ? baseItems
        : baseItems
            .where((a) =>
                normalizeVietnameseQuery(a.title).contains(q) ||
                normalizeVietnameseQuery(a.author).contains(q) ||
                normalizeVietnameseQuery(a.genre).contains(q))
            .toList();

    final filteredCols = q.isEmpty
        ? c.audiobookCollections
        : c.audiobookCollections
            .where((col) => normalizeVietnameseQuery(col.name).contains(q))
            .toList();

    final playback = c.audiobookPlayback;

    return Column(
      children: [
        // Top action row: "+ Thêm sách nói" + counter
        Row(
          children: [
            Expanded(
              child: NeoBrutalistPressBox(
              onTap: c.isImportingAudiobook ? null : c.pickAndImportAudiobooks,
              isPill: true,
              height: 34,
              shadowOffset: 2.5,
              pressDepth: 1.8,
              containerColor: BooknewColors.amberGold,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (c.isImportingAudiobook)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: BooknewColors.neoInkLight,
                      ),
                    )
                  else
                    const Icon(Icons.add_rounded,
                        size: 15, color: BooknewColors.neoInkLight),
                  const SizedBox(width: 5),
                  Text(
                    c.isImportingAudiobook ? 'Đang thêm...' : 'Thêm sách nói',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: BooknewColors.neoInkLight,
                    ),
                  ),
                ],
              ),
            ),
            ),
            const SizedBox(width: 10),
            Text(
              _subTab == _AudiobookSubTab.collections && activeCol == null
                  ? '${c.audiobookCollections.length} bộ sưu tập'
                  : '${filteredItems.length} sách nói',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // 2 raised 3D sub-tab buttons: "Tất cả" & "Bộ sưu tập"
        Row(
          children: [
            Expanded(
              child: NeoBrutalistPressBox(
                onTap: () => setState(() {
                  _subTab = _AudiobookSubTab.all;
                  _openedCollectionId = null;
                }),
                isPill: true,
                height: 34,
                shadowOffset: 2,
                containerColor: _subTab == _AudiobookSubTab.all
                    ? BooknewColors.amberGold
                    : neo.paperSurface,
                child: Text(
                  'Tất cả',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: _subTab == _AudiobookSubTab.all
                        ? BooknewColors.neoInkLight
                        : cs.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: NeoBrutalistPressBox(
                onTap: () => setState(() => _subTab = _AudiobookSubTab.collections),
                isPill: true,
                height: 34,
                shadowOffset: 2,
                containerColor: _subTab == _AudiobookSubTab.collections
                    ? BooknewColors.amberGold
                    : neo.paperSurface,
                child: Text(
                  'Bộ sưu tập',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: _subTab == _AudiobookSubTab.collections
                        ? BooknewColors.neoInkLight
                        : cs.onSurface,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Active Mini Audio Player bar
        if (playback.activeItem != null) ...[
          _AudiobookMiniPlayerCard(
            playback: playback,
            onPlayPause: () => c.playOrToggleAudiobook(playback.activeItem!),
            onBack10: () => c.seekAudiobookBy(-10000),
            onForward10: () => c.seekAudiobookBy(10000),
            onCycleSpeed: () {
              final curIdx = _speeds.indexOf(playback.speed);
              final next = _speeds[(curIdx + 1) % _speeds.length];
              c.setAudiobookSpeed(next);
            },
            onStop: c.stopAudiobook,
          ),
          const SizedBox(height: 8),
        ],

        // Sub-view content
        Expanded(
          child: _subTab == _AudiobookSubTab.collections && activeCol == null
              ? _buildCollectionsList(context, filteredCols)
              : Column(
                  children: [
                    if (activeCol != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            InkWell(
                              onTap: () => setState(() => _openedCollectionId = null),
                              borderRadius: BorderRadius.circular(999),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                child: Row(
                                  children: [
                                    Icon(Icons.arrow_back_ios_new_rounded,
                                        size: 14, color: neo.accentBlue),
                                    const SizedBox(width: 4),
                                    Text(
                                      activeCol.name,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (activeCol != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: NeoSurfacePillButton(
                          text: 'Thêm sách nói vào bộ sưu tập',
                          height: 38,
                          leadingIcon: const Icon(Icons.playlist_add_rounded,
                              size: 17, color: BooknewColors.cobaltBlue),
                          onTap: () => _pickForCollection(context, activeCol),
                        ),
                      ),
                    Expanded(
                      child: filteredItems.isEmpty
                          ? NeoPaperStackContainer(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.headphones_rounded,
                                      size: 22, color: cs.onSurfaceVariant),
                                  const SizedBox(height: 8),
                                  Text(
                                    activeCol == null
                                        ? 'Chưa có sách nói nào'
                                        : 'Bộ sưu tập chưa có sách nói',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    activeCol == null
                                        ? 'Bấm "+ Thêm sách nói" để nhập tệp MP3, M4A, M4B, WAV, OGG từ bộ nhớ máy.'
                                        : 'Bấm "Thêm sách nói vào bộ sưu tập" để chọn.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.only(bottom: 104),
                              itemCount: filteredItems.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (context, idx) =>
                                  _buildAudiobookCard(context, filteredItems[idx]),
                            ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildCollectionsList(
    BuildContext context,
    List<AudiobookCollection> cols,
  ) {
    final c = widget.controller;
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        NeoSurfacePillButton(
          text: 'Tạo bộ sưu tập sách nói mới',
          height: 38,
          leadingIcon: const Icon(Icons.create_new_folder_rounded,
              size: 16, color: BooknewColors.cobaltBlue),
          onTap: () => showCreateCollectionDialog(
            context: context,
            title: 'Tạo bộ sưu tập sách nói',
            onConfirm: (name) => c.createAudiobookCollection(name),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: cols.isEmpty
              ? NeoPaperStackContainer(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.collections_bookmark_rounded,
                          size: 22, color: cs.onSurfaceVariant),
                      const SizedBox(height: 8),
                      const Text(
                        'Chưa có bộ sưu tập sách nói',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 104),
                  itemCount: cols.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final col = cols[i];
                    return NeoBrutalistPressBox(
                      onTap: () => setState(() => _openedCollectionId = col.id),
                      cornerRadius: 14,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          const Icon(Icons.folder_rounded,
                              size: 19, color: BooknewColors.cloudAccent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  col.name,
                                  style: const TextStyle(
                                      fontSize: 13.5, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  '${col.audiobookIds.length} sách nói',
                                  style: TextStyle(
                                      fontSize: 11, color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_rounded, size: 18),
                            onPressed: () => showRenameCollectionDialog(
                              context: context,
                              currentName: col.name,
                              onConfirm: (name) =>
                                  c.renameAudiobookCollection(col.id, name),
                            ),
                          ),
                          TwoTapDeletePillButton(
                            label: 'Xóa',
                            onConfirmedDelete: () =>
                                c.deleteAudiobookCollection(col.id),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAudiobookCard(BuildContext context, ExternalAudiobookItem item) {
    final c = widget.controller;
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;
    final isCurrent = c.audiobookPlayback.activeItem?.id == item.id;
    final isPlaying = isCurrent && c.audiobookPlayback.isPlaying;
    final posMs = isCurrent ? c.audiobookPlayback.positionMs : item.positionMs;
    final durMs = isCurrent && c.audiobookPlayback.durationMs > 0
        ? c.audiobookPlayback.durationMs
        : item.durationMs;
    final frac = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;

    return NeoBrutalistPressBox(
      onTap: () => c.playOrToggleAudiobook(item),
      cornerRadius: 14,
      containerColor:
          isCurrent ? BooknewColors.amberGoldSoft : neo.paperSurface,
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          LibraryBookCoverThumbnail(
            title: item.title,
            author: item.author,
            coverPath: item.coverPath,
            coverTemplateKey: item.coverTemplateKey,
            coverAccentArgb: item.coverAccentArgb,
            width: 46,
            height: 64,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
                Text(
                  '${item.author} • ${formatDurationMs(posMs)} / ${formatDurationMs(durMs)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: frac,
                    minHeight: 4,
                    backgroundColor: neo.secondaryPaper,
                    valueColor: AlwaysStoppedAnimation<Color>(neo.accentBlue),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          NeoCircleIconButton(
            onTap: () => c.playOrToggleAudiobook(item),
            size: 34,
            highlighted: isPlaying,
            highlightBg: BooknewColors.cobaltBlue,
            child: Icon(
              isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 18,
              color: isPlaying ? Colors.white : cs.onSurface,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.more_vert_rounded, size: 19),
            onPressed: () => _showAudiobookActions(context, item),
          ),
        ],
      ),
    );
  }

  /// Hộp tích chọn dùng cho cả hai chiều thêm sách nói ↔ bộ sưu tập.
  void _showChecklist({
    required BuildContext context,
    required String title,
    required String emptyText,
    required List<(String, String)> options,
    required Set<String> initial,
    required ValueChanged<Set<String>> onSave,
    VoidCallback? onCreate,
  }) {
    final selected = {...initial};
    showNeoFloatingDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialog) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              if (options.isEmpty) Text(emptyText),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final (id, name) in options)
                      CheckboxListTile(
                        dense: true,
                        value: selected.contains(id),
                        title: Text(name,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                        onChanged: (v) => setStateDialog(() =>
                            v == true ? selected.add(id) : selected.remove(id)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (onCreate != null) ...[
                NeoSurfacePillButton(
                  text: 'Tạo bộ sưu tập mới',
                  height: 36,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    onCreate();
                  },
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: NeoSurfacePillButton(
                      text: 'Hủy',
                      height: 40,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: NeoPrimaryButton(
                      text: 'Lưu',
                      height: 40,
                      onTap: () {
                        onSave(selected);
                        Navigator.of(ctx).pop();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickForCollection(BuildContext context, AudiobookCollection col) {
    final c = widget.controller;
    _showChecklist(
      context: context,
      title: 'Chọn sách nói cho "${col.name}"',
      emptyText: 'Chưa có sách nói nào. Hãy bấm "Thêm sách nói" trước.',
      options: [for (final a in c.audiobooks) (a.id, a.title)],
      initial: col.audiobookIds.toSet(),
      onSave: (ids) => c.setAudiobooksOfCollection(col.id, ids),
    );
  }

  void _pickCollectionsFor(BuildContext context, ExternalAudiobookItem item) {
    final c = widget.controller;
    _showChecklist(
      context: context,
      title: 'Thêm vào bộ sưu tập',
      emptyText: 'Chưa có bộ sưu tập nào.',
      options: [for (final col in c.audiobookCollections) (col.id, col.name)],
      initial: {
        for (final col in c.audiobookCollections)
          if (col.audiobookIds.contains(item.id)) col.id,
      },
      onSave: (ids) => c.setCollectionsForAudiobook(item.id, ids),
      onCreate: () => showCreateCollectionDialog(
        context: context,
        title: 'Tạo bộ sưu tập sách nói',
        onConfirm: (name) =>
            c.createAudiobookCollection(name, initialIds: [item.id]),
      ),
    );
  }

  void _showAudiobookActions(BuildContext context, ExternalAudiobookItem item) {
    final c = widget.controller;
    showNeoFloatingDialog(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            NeoTile(child: ListTile(
              dense: true,
              leading: const Icon(Icons.edit_rounded),
              title: const Text('Sửa thông tin & bìa sách nói'),
              onTap: () {
                Navigator.of(ctx).pop();
                showEditLibraryBookDialog(
                  context: context,
                  initialTitle: item.title,
                  initialAuthor: item.author,
                  initialGenre: item.genre,
                  initialStatus: item.readingStatus,
                  initialCoverPath: item.coverPath,
                  initialTemplateKey: item.coverTemplateKey,
                  initialAccentArgb: item.coverAccentArgb,
                  dialogTitle: 'Sửa thông tin sách nói',
                  onSave: ({
                    required title,
                    required author,
                    required genre,
                    required status,
                    template,
                    customCoverPath,
                    accentArgb,
                  }) {
                    c.updateAudiobookMetadata(
                      id: item.id,
                      title: title,
                      author: author,
                      genre: genre,
                      readingStatus: status,
                      template: template,
                      customCoverPath: customCoverPath,
                      coverAccentArgb: accentArgb,
                    );
                  },
                );
              },
            )),
            NeoTile(child: ListTile(
              dense: true,
              leading: const Icon(Icons.create_new_folder_rounded),
              title: const Text('Thêm vào bộ sưu tập'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickCollectionsFor(context, item);
              },
            )),
            NeoTile(child: ListTile(
              dense: true,
              leading: const Icon(Icons.replay_rounded),
              title: const Text('Đặt lại tiến độ nghe từ đầu'),
              onTap: () {
                Navigator.of(ctx).pop();
                c.resetAudiobookProgress(item.id);
              },
            )),
            NeoTile(child: ListTile(
              dense: true,
              leading: const Icon(Icons.file_upload_rounded),
              title: const Text('Xuất / Chia sẻ tệp âm thanh'),
              onTap: () {
                Navigator.of(ctx).pop();
                c.exportAudiobook(item);
              },
            )),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: NeoSurfacePillButton(
                    text: 'Đóng',
                    height: 36,
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: TwoTapDeletePillButton(
                      label: 'Xóa sách nói',
                      onConfirmedDelete: () {
                        Navigator.of(ctx).pop();
                        c.deleteAudiobook(item.id);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AudiobookMiniPlayerCard extends StatelessWidget {
  const _AudiobookMiniPlayerCard({
    required this.playback,
    required this.onPlayPause,
    required this.onBack10,
    required this.onForward10,
    required this.onCycleSpeed,
    required this.onStop,
  });

  final AudiobookPlaybackState playback;
  final VoidCallback onPlayPause;
  final VoidCallback onBack10;
  final VoidCallback onForward10;
  final VoidCallback onCycleSpeed;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final item = playback.activeItem!;
    return NeoCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      backgroundColor: BooknewColors.amberGoldSoft,
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.replay_10_rounded, size: 20),
            onPressed: onBack10,
          ),
          NeoCircleIconButton(
            onTap: onPlayPause,
            size: 34,
            highlighted: true,
            highlightBg: BooknewColors.cobaltBlue,
            child: Icon(
              playback.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 18,
              color: Colors.white,
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.forward_10_rounded, size: 20),
            onPressed: onForward10,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: BooknewColors.neoInkLight,
                  ),
                ),
                Text(
                  '${formatDurationMs(playback.positionMs)} / ${formatDurationMs(playback.durationMs)}',
                  style: const TextStyle(fontSize: 10.5, color: Color(0xFF52525B)),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onCycleSpeed,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(38, 30),
            ),
            child: Text(
              '${playback.speed}x',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: BooknewColors.neoInkLight,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: onStop,
          ),
        ],
      ),
    );
  }
}
