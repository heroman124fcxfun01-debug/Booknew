import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../ui/widgets/neo_components.dart';
import '../../../ui/widgets/neo_controls.dart';
import '../models/library_models.dart';
import '../state/library_controller.dart';
import 'library_book_cover.dart';

/// 1. Library Info & Stats Dialog (books/collections count, Dark mode toggle, offline legal cards).
void showLibraryInfoStatsDialog({
  required BuildContext context,
  required LibraryController controller,
  required VoidCallback onOpenReaderSettings,
}) {
  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => AnimatedBuilder(
      animation: controller,
      builder: (ctx, _) {
        final totalChapters =
            controller.books.fold<int>(0, (sum, b) => sum + b.chapterCount);
        final completed = controller.books
            .where((b) => b.readingStatus == BookReadingStatus.completed || b.progressPercent >= 100)
            .length;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: BooknewColors.amberGold,
                      shape: BoxShape.circle,
                      border: Border.all(color: ctx.neo.inkBorder, width: 1.5),
                    ),
                    child: const Icon(Icons.auto_stories_rounded,
                        size: 16, color: BooknewColors.neoInkLight),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Booknew · Thư viện sách',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                        Text('Phiên bản 2.0 · Ngoại tuyến 100%',
                            style: TextStyle(fontSize: 11, color: Color(0xFF71717A))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _StatChip(label: 'Sách', value: '${controller.books.length}'),
                  const SizedBox(width: 8),
                  _StatChip(label: 'Bộ sưu tập', value: '${controller.collections.length}'),
                  const SizedBox(width: 8),
                  _StatChip(label: 'Hoàn thành', value: '$completed'),
                  const SizedBox(width: 8),
                  _StatChip(label: 'Chương', value: '$totalChapters'),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Giao diện tối (Dark Mode)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                value: controller.isDarkMode,
                onChanged: controller.setDarkMode,
              ),
              const ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Chính sách quyền riêng tư (Offline 100%)',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                children: [
                  Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Booknew vận hành hoàn toàn ngoại tuyến ngay trên thiết bị. Toàn bộ sách, tiến độ đọc, bộ sưu tập và sách nói chỉ lưu cục bộ trong bộ nhớ máy.',
                      style: TextStyle(fontSize: 11.5, height: 1.4),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              NeoSurfacePillButton(
                text: 'Cài đặt đọc sách chung',
                leadingIcon: const Icon(Icons.settings_rounded, size: 16),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onOpenReaderSettings();
                },
              ),
              const SizedBox(height: 8),
              NeoPrimaryButton(
                text: 'Đóng',
                onTap: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: neo.secondaryPaper,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: neo.inkBorder, width: 1.2),
        ),
        child: Column(
          children: [
            Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
            Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/// 2. Sort, Read Status Filter & 5-Mode View Selector Bottom Sheet.
void showLibrarySortFilterSheet({
  required BuildContext context,
  required LibraryReadStatusFilter statusFilter,
  required LibrarySortOption sortOption,
  required LibraryViewMode viewMode,
  required ValueChanged<LibraryReadStatusFilter> onStatusChanged,
  required ValueChanged<LibrarySortOption> onSortChanged,
  required ValueChanged<LibraryViewMode> onViewModeChanged,
  required VoidCallback onOpenReaderSettings,
}) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      var localStatus = statusFilter;
      var localSort = sortOption;
      var localView = viewMode;

      return StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: ctx.neo.inkBorder.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Sắp xếp & Bộ lọc',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                _DropdownRow<LibraryReadStatusFilter>(
                  label: 'Trạng thái đọc',
                  value: localStatus,
                  items: LibraryReadStatusFilter.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) {
                    setModalState(() => localStatus = v);
                    onStatusChanged(v);
                  },
                ),
                const SizedBox(height: 10),
                _DropdownRow<LibrarySortOption>(
                  label: 'Sắp xếp',
                  value: localSort,
                  items: LibrarySortOption.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) {
                    setModalState(() => localSort = v);
                    onSortChanged(v);
                  },
                ),
                const SizedBox(height: 10),
                _DropdownRow<LibraryViewMode>(
                  label: 'Chế độ xem',
                  value: localView,
                  items: LibraryViewMode.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) {
                    setModalState(() => localView = v);
                    onViewModeChanged(v);
                  },
                ),
                const SizedBox(height: 16),
                NeoPrimaryButton(
                  text: 'Cài đặt đọc sách',
                  leadingIcon: const Icon(Icons.settings_rounded, size: 16, color: Colors.white),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    onOpenReaderSettings();
                  },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _DropdownRow<T> extends StatelessWidget {
  const _DropdownRow({
    required this.label,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return Row(
      children: [
        Expanded(
          flex: 4,
          child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        ),
        Expanded(
          flex: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: neo.paperSurface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: neo.inkBorder, width: 1.4),
              boxShadow: [
                BoxShadow(color: neo.hardShadow, offset: const Offset(2, 2)),
              ],
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isExpanded: true,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                items: items
                    .map((item) => DropdownMenuItem<T>(
                          value: item,
                          child: Text(labelOf(item), overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) onChanged(v);
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 3. Reader General Settings Sheet (Paper Theme, Typography, Margins, Scroll/Flip, TTS Engine).
void showReaderGeneralSettingsSheet({
  required BuildContext context,
  required LibraryController controller,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => AnimatedBuilder(
      animation: controller,
      builder: (ctx, _) {
        final rp = controller.readerPrefs;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Cài đặt đọc sách chung',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                const Text('Màu giấy đọc sách',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ReaderPaperTheme.values.map((theme) {
                    final active = rp.paperTheme == theme;
                    return GestureDetector(
                      onTap: () => controller
                          .updateReaderPreferences(rp.copyWith(paperTheme: theme)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: theme.backgroundColor,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: active
                                ? BooknewColors.cobaltBlue
                                : ctx.neo.inkBorder,
                            width: active ? 2.2 : 1.2,
                          ),
                        ),
                        child: Text(
                          theme.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: theme.textColor,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text('Cỡ chữ: ${rp.fontSize.round()} pt',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                Slider(
                  value: rp.fontSize,
                  min: 13,
                  max: 28,
                  divisions: 15,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(fontSize: v)),
                ),
                Text('Giãn dòng: ${rp.lineHeight.toStringAsFixed(2)}x',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                Slider(
                  value: rp.lineHeight,
                  min: 1.2,
                  max: 2.2,
                  divisions: 10,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(lineHeight: v)),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Căn đều hai lề (Justify)',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  value: rp.justifyText,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(justifyText: v)),
                ),
                _DropdownRow<ReaderScrollDirection>(
                  label: 'Kiểu đọc trang',
                  value: rp.scrollDirection,
                  items: ReaderScrollDirection.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(scrollDirection: v)),
                ),
                const SizedBox(height: 8),
                _DropdownRow<HorizontalPageEffect>(
                  label: 'Hiệu ứng lật trang',
                  value: rp.pageEffect,
                  items: HorizontalPageEffect.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(pageEffect: v)),
                ),
                const SizedBox(height: 8),
                _DropdownRow<TtsEngineType>(
                  label: 'Bộ máy giọng đọc',
                  value: rp.ttsEngine,
                  items: TtsEngineType.values,
                  labelOf: (e) => e.label,
                  onChanged: (v) =>
                      controller.updateReaderPreferences(rp.copyWith(ttsEngine: v)),
                ),
                const SizedBox(height: 14),
                NeoPrimaryButton(
                  text: 'Hoàn tất',
                  onTap: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// 4. Edit Library Book / Audiobook Metadata & Cover Studio Dialog.
void showEditLibraryBookDialog({
  required BuildContext context,
  required String initialTitle,
  required String initialAuthor,
  required String initialGenre,
  required BookReadingStatus initialStatus,
  String? initialCoverPath,
  String? initialTemplateKey,
  int? initialAccentArgb,
  String dialogTitle = 'Sửa thông tin & bìa sách',
  required void Function({
    required String title,
    required String author,
    required String genre,
    required BookReadingStatus status,
    BookCoverTemplate? template,
    String? customCoverPath,
    int? accentArgb,
  }) onSave,
}) {
  final titleCtrl = TextEditingController(text: initialTitle);
  final authorCtrl = TextEditingController(text: initialAuthor);
  final genreCtrl = TextEditingController(text: initialGenre);
  var status = initialStatus;
  var selectedTemplate = BookCoverTemplate.fromKey(initialTemplateKey);
  var pickedCoverPath = initialCoverPath;
  var accentArgb = initialAccentArgb;

  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setStateDialog) => SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(dialogTitle, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LibraryBookCoverThumbnail(
                  title: titleCtrl.text.isEmpty ? initialTitle : titleCtrl.text,
                  author: authorCtrl.text,
                  coverPath: pickedCoverPath,
                  coverTemplateKey: selectedTemplate?.keyName,
                  coverAccentArgb: accentArgb,
                  width: 104,
                  height: 152,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(child: Text('Đổi ảnh bìa')),
                          NeoBlockButton(
                            icon: Icons.palette_rounded,
                            text: 'Màu',
                            height: 34,
                            onTap: () => setStateDialog(() {
                              const colors = [
                                null,
                                0xFFD9A648,
                                0xFFE86A33,
                                0xFFA62639,
                                0xFF2E6F5E,
                                0xFF2B56C5,
                                0xFF6A42A8,
                                0xFF7A3E24,
                                0xFF2C3643,
                              ];
                              accentArgb = colors[
                                  (colors.indexOf(accentArgb) + 1) %
                                      colors.length];
                            }),
                          ),
                        ],
                      ),
                      for (final keeps in const [true, false]) ...[
                        const SizedBox(height: 10),
                        Text(
                          keeps
                              ? 'Mẫu giữ nguyên ảnh bìa cũ:'
                              : 'Mẫu vẽ bìa mới (thay ảnh cũ):',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 7,
                          runSpacing: 9,
                          children: [
                            for (final t in BookCoverTemplate.values)
                              if (t.keepsImage == keeps)
                                GestureDetector(
                                  onTap: () => setStateDialog(() {
                                    selectedTemplate = t;
                                    if (!t.keepsImage) pickedCoverPath = null;
                                    if (t.keepsImage) {
                                      pickedCoverPath ??= initialCoverPath;
                                    }
                                  }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 9, vertical: 6),
                                    decoration: neoRaised(
                                      ctx,
                                      radius: 99,
                                      color: selectedTemplate == t
                                          ? BooknewColors.amberGold
                                          : null,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CircleAvatar(
                                            radius: 6,
                                            backgroundColor: keeps
                                                ? t.accent
                                                : t.swatch),
                                        const SizedBox(width: 5),
                                        Text(t.label,
                                            style:
                                                const TextStyle(fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      NeoBlockButton(
                        icon: Icons.image_rounded,
                        text: 'Chọn ảnh từ máy',
                        height: 40,
                        onTap: () async {
                          final res = await FilePicker.platform
                              .pickFiles(type: FileType.image);
                          if (res != null && res.files.single.path != null) {
                            setStateDialog(() {
                              pickedCoverPath = res.files.single.path;
                              if (!(selectedTemplate?.keepsImage ?? false)) {
                                selectedTemplate = null;
                              }
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            TextField(
              controller: titleCtrl,
              onChanged: (_) => setStateDialog(() {}),
              decoration: const InputDecoration(
                labelText: 'Tên sách',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: authorCtrl,
              onChanged: (_) => setStateDialog(() {}),
              decoration: const InputDecoration(
                labelText: 'Tác giả',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: genreCtrl,
              decoration: const InputDecoration(
                labelText: 'Thể loại',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            _DropdownRow<BookReadingStatus>(
              label: 'Trạng thái đọc',
              value: status,
              items: BookReadingStatus.values,
              labelOf: (e) => e.label,
              onChanged: (v) => setStateDialog(() => status = v),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: NeoSurfacePillButton(
                    text: 'Hủy',
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NeoPrimaryButton(
                    text: 'Lưu thay đổi',
                    onTap: () {
                      onSave(
                        title: titleCtrl.text,
                        author: authorCtrl.text,
                        genre: genreCtrl.text,
                        status: status,
                        template: selectedTemplate,
                        customCoverPath: pickedCoverPath == initialCoverPath
                            ? null
                            : pickedCoverPath,
                        accentArgb: accentArgb,
                      );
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

/// 5. Collection CRUD Dialogs (Create, Rename, Color Picker, Multi-Select Books, Pick Collection).
void showCreateCollectionDialog({
  required BuildContext context,
  String title = 'Tạo bộ sưu tập mới',
  required ValueChanged<String> onConfirm,
}) {
  final ctrl = TextEditingController();
  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Nhập tên bộ sưu tập…',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: NeoSurfacePillButton(
                  text: 'Hủy',
                  onTap: () => Navigator.of(ctx).pop(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: NeoPrimaryButton(
                  text: 'Tạo',
                  onTap: () {
                    if (ctrl.text.trim().isNotEmpty) {
                      onConfirm(ctrl.text.trim());
                      Navigator.of(ctx).pop();
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

void showRenameCollectionDialog({
  required BuildContext context,
  required String currentName,
  required ValueChanged<String> onConfirm,
}) {
  final ctrl = TextEditingController(text: currentName);
  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Đổi tên bộ sưu tập',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: NeoSurfacePillButton(
                  text: 'Hủy',
                  onTap: () => Navigator.of(ctx).pop(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: NeoPrimaryButton(
                  text: 'Lưu tên',
                  onTap: () {
                    if (ctrl.text.trim().isNotEmpty) {
                      onConfirm(ctrl.text.trim());
                      Navigator.of(ctx).pop();
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

void showCollectionColorPickerDialog({
  required BuildContext context,
  required BookCollection collection,
  required ValueChanged<int?> onSelectColor,
}) {
  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Chọn màu cho "${collection.name}"',
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: BooknewColors.collectionPalette.map((color) {
              final argb = color.toARGB32();
              final isSelected = collection.colorArgb == argb;
              return GestureDetector(
                onTap: () {
                  onSelectColor(
                    color == BooknewColors.collectionPalette.first ? null : argb,
                  );
                  Navigator.of(ctx).pop();
                },
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected
                          ? BooknewColors.cobaltBlue
                          : ctx.neo.inkBorder,
                      width: isSelected ? 2.5 : 1.5,
                    ),
                  ),
                  child: isSelected
                      ? const Icon(Icons.check_rounded, size: 18)
                      : null,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          NeoSurfacePillButton(
            text: 'Đóng',
            onTap: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    ),
  );
}

void showAddBooksToCollectionDialog({
  required BuildContext context,
  required BookCollection collection,
  required List<LibraryBook> allBooks,
  required ValueChanged<Set<String>> onSaveSelection,
}) {
  final selected = collection.bookIds.toSet();
  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setStateDialog) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Chọn sách cho "${collection.name}"',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: allBooks.length,
                itemBuilder: (_, idx) {
                  final b = allBooks[idx];
                  final checked = selected.contains(b.id);
                  return CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: checked,
                    title: Text(b.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(b.author,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    onChanged: (_) => setStateDialog(() {
                      if (checked) {
                        selected.remove(b.id);
                      } else {
                        selected.add(b.id);
                      }
                    }),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: NeoSurfacePillButton(
                    text: 'Hủy',
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NeoPrimaryButton(
                    text: 'Lưu (${selected.length})',
                    onTap: () {
                      onSaveSelection(selected);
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

void showPickCollectionDialog({
  required BuildContext context,
  required String dialogTitle,
  required List<BookCollection> collections,
  required ValueChanged<BookCollection> onSelectCollection,
  required VoidCallback onCreateNew,
}) {
  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(dialogTitle,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          if (collections.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('Chưa có bộ sưu tập nào. Hãy tạo bộ sưu tập mới!',
                  textAlign: TextAlign.center),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: collections.length,
                itemBuilder: (_, idx) {
                  final col = collections[idx];
                  return ListTile(
                    dense: true,
                    leading: const Icon(Icons.folder_rounded,
                        color: BooknewColors.cloudAccent),
                    title: Text(col.name,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    trailing: Text('${col.bookIds.length} sách',
                        style: const TextStyle(fontSize: 11)),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      onSelectCollection(col);
                    },
                  );
                },
              ),
            ),
          const SizedBox(height: 10),
          NeoPrimaryButton(
            text: '+ Tạo bộ sưu tập mới',
            onTap: () {
              Navigator.of(ctx).pop();
              onCreateNew();
            },
          ),
        ],
      ),
    ),
  );
}

/// 6. Quick Preview Reader Screen so tapping any book in the Library opens
/// the chapter content immediately and persists reading progress.
class QuickBookReaderPage extends StatefulWidget {
  const QuickBookReaderPage({
    super.key,
    required this.book,
    required this.controller,
  });

  final LibraryBook book;
  final LibraryController controller;

  @override
  State<QuickBookReaderPage> createState() => _QuickBookReaderPageState();
}

class _QuickBookReaderPageState extends State<QuickBookReaderPage> {
  List<LibraryChapterContent> _chapters = [];
  int _chapterIndex = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _chapterIndex = widget.book.lastChapterIndex;
    _load();
  }

  Future<void> _load() async {
    final loaded = await widget.controller.loadBookChapters(widget.book.id);
    if (!mounted) return;
    setState(() {
      _chapters = loaded;
      _chapterIndex = _chapterIndex.clamp(0, loaded.isEmpty ? 0 : loaded.length - 1);
      _loading = false;
    });
    widget.controller.markBookOpened(
      widget.book.id,
      chapterIndex: _chapterIndex,
    );
  }

  void _goToChapter(int idx) {
    if (idx < 0 || idx >= _chapters.length) return;
    setState(() => _chapterIndex = idx);
    final isLast = idx == _chapters.length - 1;
    widget.controller.markBookOpened(
      widget.book.id,
      chapterIndex: idx,
      status: isLast ? BookReadingStatus.completed : BookReadingStatus.reading,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final rp = widget.controller.readerPrefs;
        final paper = rp.paperTheme;
        final chapter = _chapters.isNotEmpty ? _chapters[_chapterIndex] : null;

        return Scaffold(
          backgroundColor: paper.backgroundColor,
          appBar: AppBar(
            backgroundColor: paper.backgroundColor,
            foregroundColor: paper.textColor,
            elevation: 0,
            title: Text(
              widget.book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => showReaderGeneralSettingsSheet(
                  context: context,
                  controller: widget.controller,
                ),
              ),
            ],
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : chapter == null
                  ? Center(
                      child: Text(
                        'Chưa có nội dung chương',
                        style: TextStyle(color: paper.textColor),
                      ),
                    )
                  : ListView(
                      padding: EdgeInsets.symmetric(
                        horizontal: rp.pageMargin,
                        vertical: 14,
                      ),
                      children: [
                        Text(
                          chapter.title,
                          style: TextStyle(
                            fontSize: rp.fontSize + 3,
                            fontWeight: FontWeight.w900,
                            color: paper.textColor,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ...chapter.paragraphs.map(
                          (p) => Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Text(
                              p,
                              textAlign:
                                  rp.justifyText ? TextAlign.justify : TextAlign.left,
                              style: TextStyle(
                                fontSize: rp.fontSize,
                                height: rp.lineHeight,
                                color: paper.textColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            ElevatedButton.icon(
                              onPressed: _chapterIndex > 0
                                  ? () => _goToChapter(_chapterIndex - 1)
                                  : null,
                              icon: const Icon(Icons.chevron_left_rounded),
                              label: const Text('Chương trước'),
                            ),
                            Text(
                              '${_chapterIndex + 1}/${_chapters.length}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: paper.textColor,
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: _chapterIndex < _chapters.length - 1
                                  ? () => _goToChapter(_chapterIndex + 1)
                                  : null,
                              icon: const Icon(Icons.chevron_right_rounded),
                              label: const Text('Chương sau'),
                            ),
                          ],
                        ),
                      ],
                    ),
        );
      },
    );
  }
}
