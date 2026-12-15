part of 'library_dialogs.dart';

/// 4. Edit Library Book / Audiobook Metadata & Cover Studio Dialog.
void showEditLibraryBookDialog({
  required BuildContext context,
  required String initialTitle,
  required String initialAuthor,
  required String initialGenre,
  List<String> initialTags = const [],
  void Function(List<String> tags)? onTagsChosen,
  required BookReadingStatus initialStatus,
  String? initialCoverPath,
  String? initialTemplateKey,
  int? initialAccentArgb,
  String dialogTitle = 'Sửa thông tin & bìa sách',
  String saveLabel = 'Lưu thay đổi',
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
  final tags = <String>{...initialTags};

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
            BookCoverStudio(
              title: titleCtrl.text.isEmpty ? initialTitle : titleCtrl.text,
              author: authorCtrl.text,
              originalCoverPath: initialCoverPath,
              coverPath: pickedCoverPath,
              template: selectedTemplate,
              accentArgb: accentArgb,
              onChanged: (path, template, accent) => setStateDialog(() {
                pickedCoverPath = path;
                selectedTemplate = template;
                accentArgb = accent;
              }),
            ),
            const Divider(height: 24),
            TextField(
              controller: titleCtrl,
              onChanged: (_) => setStateDialog(() {}),
              decoration: const InputDecoration(
                labelText: 'Tên sách',
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: authorCtrl,
              onChanged: (_) => setStateDialog(() {}),
              decoration: const InputDecoration(
                labelText: 'Tác giả',
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: genreCtrl,
              decoration: const InputDecoration(
                labelText: 'Thể loại',
                isDense: true,
              ),
            ),
            if (onTagsChosen != null) ...[
              const SizedBox(height: 12),
              Text(
                tags.isEmpty ? 'Tag (chọn nhiều)' : 'Tag · đã chọn ${tags.length}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 7,
                children: [
                  for (final t in {...kBookTagChoices, ...initialTags})
                    GestureDetector(
                      onTap: () => setStateDialog(() {
                        if (!tags.remove(t)) tags.add(t);
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: neoRaised(
                          ctx,
                          radius: 99,
                          color: tags.contains(t) ? BooknewColors.amberGold : null,
                        ),
                        child: Text(t, style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                ],
              ),
            ],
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
                    text: saveLabel,
                    onTap: () {
                      onTagsChosen?.call(tags.toList());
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
