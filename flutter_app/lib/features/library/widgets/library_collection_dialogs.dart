part of 'library_dialogs.dart';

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
                  decoration: BoxDecoration(boxShadow: neoDrop(ctx),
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
                  return NeoTile(child: CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 12),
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
                  ));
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
                  return NeoTile(child: ListTile(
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
                  ));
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
