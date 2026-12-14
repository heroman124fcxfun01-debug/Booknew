import '../../../ui/widgets/neo_controls.dart';
import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../ui/widgets/neo_components.dart';
import '../data/cleanbook_pipeline.dart';
import '../../library/models/library_models.dart';
import '../../library/widgets/book_cover_studio.dart';
import '../models/cleanbook_models.dart';
import '../state/cleanbook_controller.dart';

/// 1. Cleanbook Compact Settings Dialog matching `SettingsDialog.kt`:
/// - Auto-save draft switch
/// - Error Memory Library switch + Export / Import JSON
/// - Custom Replace Rules Library with live search, add row & scrollable list
/// - 5-Test Vietnamese Spacing Self-Test button
void showCleanbookSettingsDialog({
  required BuildContext context,
  required CleanbookController controller,
}) {
  final findCtrl = TextEditingController();
  final replaceCtrl = TextEditingController();
  final searchCtrl = TextEditingController();
  bool searchOpen = false;

  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setStateDialog) => AnimatedBuilder(
        animation: controller,
        builder: (ctx, _) {
          final neo = ctx.neo;
          final cs = Theme.of(ctx).colorScheme;
          final q = searchCtrl.text.trim().toLowerCase();
          final filteredRules = q.isEmpty
              ? controller.customRules
              : controller.customRules
                  .where((r) =>
                      r.findText.toLowerCase().contains(q) ||
                      r.replaceText.toLowerCase().contains(q))
                  .toList();

          return SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Cài đặt Cleanbook',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
                      ),
                    ),
                    NeoCircleIconButton(
                      onTap: () => Navigator.of(ctx).pop(),
                      size: 30,
                      child: const Icon(Icons.close_rounded, size: 15),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // 1. Auto-Save Draft
                _CompactSettingCard(
                  child: NeoTile(child: SwitchListTile.adaptive(
                    dense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 12),
                    title: const Text('Lưu nháp khi thoát',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                    subtitle: Text(
                      controller.autoSaveDraft
                          ? 'Lưu ngầm mỗi 2 phút & khi chuyển chương'
                          : 'Đang tắt (chỉ lưu khi bấm Lưu nháp)',
                      style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
                    ),
                    value: controller.autoSaveDraft,
                    onChanged: controller.setAutoSaveDraft,
                  )),
                ),
                const SizedBox(height: 8),

                // 2. Error Memory Library
                _CompactSettingCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      NeoTile(child: SwitchListTile.adaptive(
                        dense: true,
                        contentPadding: EdgeInsets.symmetric(horizontal: 12),
                        title: Text(
                          'Thư viện ghi nhớ lỗi (${controller.errorMemoryRules.length})',
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          'Tự động áp dụng lỗi đã học khi quét sách mới',
                          style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
                        ),
                        value: controller.errorMemoryAutoApply,
                        onChanged: controller.setErrorMemoryAutoApply,
                      )),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: NeoSurfacePillButton(
                              text: 'Xuất JSON',
                              height: 32,
                              leadingIcon: const Icon(Icons.file_upload_rounded, size: 14),
                              onTap: controller.exportErrorMemoryJson,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: NeoSurfacePillButton(
                              text: 'Nhập JSON',
                              height: 32,
                              leadingIcon:
                                  const Icon(Icons.file_download_rounded, size: 14),
                              onTap: controller.importErrorMemoryJson,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // 3. Custom Replace Rules Table
                _CompactSettingCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Thư viện thay thế (${controller.customRules.length})',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                          NeoCircleIconButton(
                            onTap: () => setStateDialog(() {
                              searchOpen = !searchOpen;
                              if (!searchOpen) searchCtrl.clear();
                            }),
                            size: 28,
                            highlighted: searchOpen,
                            highlightBg: BooknewColors.amberGold,
                            child: Icon(
                              searchOpen ? Icons.close_rounded : Icons.search_rounded,
                              size: 14,
                              color: searchOpen
                                  ? BooknewColors.neoInkLight
                                  : cs.onSurface,
                            ),
                          ),
                        ],
                      ),
                      if (searchOpen) ...[
                        const SizedBox(height: 6),
                        TextField(
                          controller: searchCtrl,
                          onChanged: (_) => setStateDialog(() {}),
                          style: const TextStyle(fontSize: 12),
                          decoration: const InputDecoration(
                            hintText: 'Lọc theo từ lỗi hoặc từ đúng…',
                            isDense: true,
                            contentPadding:
                                EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: findCtrl,
                              style: const TextStyle(fontSize: 12),
                              decoration: const InputDecoration(
                                hintText: 'Từ lỗi',
                                isDense: true,
                                contentPadding:
                                    EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              controller: replaceCtrl,
                              style: const TextStyle(fontSize: 12),
                              decoration: const InputDecoration(
                                hintText: 'Từ đúng',
                                isDense: true,
                                contentPadding:
                                    EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          NeoCircleIconButton(
                            onTap: () {
                              if (findCtrl.text.isNotEmpty) {
                                controller.addCustomReplaceRule(
                                  findCtrl.text,
                                  replaceCtrl.text,
                                );
                                findCtrl.clear();
                                replaceCtrl.clear();
                              }
                            },
                            size: 32,
                            highlighted: true,
                            highlightBg: BooknewColors.cobaltBlue,
                            child: const Icon(Icons.add_rounded,
                                size: 17, color: Colors.white),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 155,
                        decoration: BoxDecoration(boxShadow: neoDrop(ctx),
                          color: neo.paperSurface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: neo.inkBorder.withValues(alpha: 0.45), width: 1.2),
                        ),
                        child: filteredRules.isEmpty
                            ? Center(
                                child: Text(
                                  'Chưa có quy tắc thay thế nào',
                                  style: TextStyle(
                                      fontSize: 11.5, color: cs.onSurfaceVariant),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(6),
                                itemCount: filteredRules.length,
                                separatorBuilder: (_, __) => const Divider(height: 8),
                                itemBuilder: (_, idx) {
                                  final r = filteredRules[idx];
                                  return Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '"${r.findText}"  →  "${r.replaceText}"',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () =>
                                            controller.deleteCustomReplaceRule(r.id),
                                        child: const Padding(
                                          padding: EdgeInsets.all(4),
                                          child: Icon(Icons.delete_outline_rounded,
                                              size: 16, color: BooknewColors.coralRed),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // 4. 5-Test Vietnamese Spacing Self-Test
                NeoSurfacePillButton(
                  text: 'Kiểm thử sửa khoảng trắng (5 test)',
                  height: 38,
                  leadingIcon:
                      Icon(Icons.science_rounded, size: 16, color: neo.accentBlue),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    showSpacingSelfTestDialog(context: context);
                  },
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// 2. 5-Test Vietnamese Spacing Self-Test Dialog
void showSpacingSelfTestDialog({required BuildContext context}) {
  final results = CleanbookPipeline.runSpacingSelfTests();
  final passCount = results.where((r) => r.passed).length;

  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.science_rounded,
                  size: 20, color: BooknewColors.cobaltBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Kiểm thử khoảng trắng ($passCount/${results.length} PASS)',
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: results.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, idx) {
                final r = results[idx];
                return Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(boxShadow: neoDrop(ctx),
                    color: r.passed
                        ? BooknewColors.emeraldGreenSoft
                        : BooknewColors.coralRedSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: ctx.neo.inkBorder, width: 1.2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            r.passed
                                ? Icons.check_circle_rounded
                                : Icons.cancel_rounded,
                            size: 15,
                            color: r.passed
                                ? BooknewColors.emeraldGreen
                                : BooknewColors.coralRed,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              r.name,
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: BooknewColors.neoInkLight),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('Vào: ${r.input}',
                          style: const TextStyle(
                              fontSize: 10.5, color: Color(0xFF52525B))),
                      Text('Ra : ${r.actual}',
                          style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: BooknewColors.neoInkLight)),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          NeoPrimaryButton(
            text: 'Đóng',
            onTap: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    ),
  );
}

/// 3. Pre-Import Metadata Editor Dialog before starting Cleanbook 5-step pipeline.
void showCleanbookMetadataDialog({
  required BuildContext context,
  required CleanbookMetadata initialMetadata,
  required String confirmButtonLabel,
  required ValueChanged<CleanbookMetadata> onConfirm,
  VoidCallback? onCancel,
}) {
  final titleCtrl = TextEditingController(text: initialMetadata.title);
  final authorCtrl = TextEditingController(text: initialMetadata.author);
  final genreCtrl = TextEditingController(text: initialMetadata.genre);
  var coverPath = initialMetadata.coverPath;
  var template = BookCoverTemplate.fromKey(initialMetadata.coverTemplateKey);
  var accentArgb = initialMetadata.coverAccentArgb;

  showNeoFloatingDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setStateDialog) => SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Thông tin sách (Metadata)',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            BookCoverStudio(
              title: titleCtrl.text,
              author: authorCtrl.text,
              originalCoverPath: initialMetadata.coverPath,
              coverPath: coverPath,
              template: template,
              accentArgb: accentArgb,
              onChanged: (path, t, accent) => setStateDialog(() {
                coverPath = path;
                template = t;
                accentArgb = accent;
              }),
            ),
            const SizedBox(height: 10),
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
                labelText: 'Thể loại (tùy chọn)',
                isDense: true,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: NeoSurfacePillButton(
                    text: 'Hủy',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      onCancel?.call();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NeoPrimaryButton(
                    text: confirmButtonLabel,
                    onTap: () {
                      final meta = CleanbookMetadata(
                        language: initialMetadata.language,
                        title: titleCtrl.text.trim().isEmpty
                            ? initialMetadata.title
                            : titleCtrl.text.trim(),
                        author: authorCtrl.text.trim().isEmpty
                            ? 'Chưa rõ tác giả'
                            : authorCtrl.text.trim(),
                        genre: genreCtrl.text.trim(),
                        coverPath: coverPath,
                        coverTemplateKey: template?.keyName,
                        coverAccentArgb: accentArgb,
                      );
                      Navigator.of(ctx).pop();
                      onConfirm(meta);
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

/// 4. Save EPUB Mode Choice Dialog (used by ReviewScreen & ManualEditorScreen).
void showCleanbookSaveModeDialog({
  required BuildContext context,
  required void Function(CleanbookSaveMode mode, String? newName) onSelectMode,
  required String suggestedName,
}) {
  showNeoFloatingDialog(
    context: context,
    builder: (ctx) {
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      void pick(CleanbookSaveMode mode) {
        Navigator.of(ctx).pop();
        onSelectMode(mode, null);
      }

      Future<void> pickName() async {
        final field = TextEditingController(text: suggestedName);
        final name = await showDialog<String>(
          context: ctx,
          builder: (d) => AlertDialog(
            title: const Text('Đặt tên file mới'),
            content: TextField(
              controller: field,
              autofocus: true,
              decoration: const InputDecoration(suffixText: '.epub'),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(d).pop(), child: const Text('Hủy')),
              TextButton(
                  onPressed: () => Navigator.of(d).pop(field.text.trim()),
                  child: const Text('Lưu')),
            ],
          ),
        );
        if (name == null || name.isEmpty || !ctx.mounted) return;
        Navigator.of(ctx).pop();
        onSelectMode(CleanbookSaveMode.saveNewFile, name);
      }

      return Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Lưu file EPUB',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 19)),
            const SizedBox(height: 14),
            NeoBlockButton(
              text: 'Lưu thành file mới',
              icon: Icons.file_copy_rounded,
              fill: BooknewColors.cobaltBlue,
              onTap: pickName,
            ),
            const SizedBox(height: 12),
            NeoBlockButton(
              text: 'Lưu ghi đè file gốc',
              icon: Icons.save_as_rounded,
              fill: isDark ? const Color(0xFF47211B) : const Color(0xFFFDE8E6),
              foreground:
                  isDark ? const Color(0xFFFF7A6B) : const Color(0xFFDC2626),
              onTap: () => pick(CleanbookSaveMode.overwriteOriginal),
            ),
            const SizedBox(height: 12),
            NeoBlockButton(
              text: 'Lưu vào Thư viện',
              icon: Icons.auto_stories_rounded,
              onTap: () => pick(CleanbookSaveMode.importToLibrary),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Hủy'),
            ),
          ],
        ),
      );
    },
  );
}

class _CompactSettingCard extends StatelessWidget {
  const _CompactSettingCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(boxShadow: neoDrop(context),
        color: neo.secondaryPaper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: neo.inkBorder, width: 1.3),
      ),
      child: child,
    );
  }
}
