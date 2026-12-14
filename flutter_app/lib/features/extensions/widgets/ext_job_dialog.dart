import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../library/models/library_models.dart';
import '../../library/state/library_controller.dart';
import '../../library/widgets/library_dialogs.dart';
import '../state/ext_store.dart';
import 'ext_widgets.dart';

const _amber = Color(0xFFFFD66B);
const _ink = Color(0xFF17130F);

bool _open = false;

/// Hộp thông báo của lượt tải: đang quét (có Hủy), chọn chương, đang tải,
/// tải xong thì bấm Lưu. Chạm ra ngoài là cho chạy ẩn.
Future<void> showExtJobDialog(
    BuildContext context, LibraryController library) async {
  if (_open || ExtStore.instance.job == null) return;
  _open = true;
  String? action;
  try {
    action = await showNeoFloatingDialog<String>(
      context: context,
      builder: (ctx) => ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: AnimatedBuilder(
            animation: ExtStore.instance,
            builder: (ctx, _) => _body(ctx),
          ),
        ),
      ),
    );
  } finally {
    _open = false;
  }
  if (action == 'save' && context.mounted) {
    await openExtSaveForm(context, library);
  }
}

/// Chọn bìa và thông tin sách rồi lưu vào Thư viện chính.
Future<void> openExtSaveForm(
    BuildContext context, LibraryController library) async {
  final store = ExtStore.instance;
  final job = store.job;
  if (job == null || job.phase != ExtJobPhase.done) return;
  final item = job.item;
  if (item.cover.startsWith('http')) extToast(context, 'Đang lấy ảnh bìa…');
  final cover = await store.fetchCover(item.cover, job.ext.source);
  if (!context.mounted || store.job != job) return;
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  showEditLibraryBookDialog(
    context: context,
    dialogTitle: 'Chọn bìa & thông tin sách',
    saveLabel: 'Lưu vào Thư viện',
    initialTitle: item.title,
    initialAuthor: item.author.isEmpty ? job.ext.name : item.author,
    initialGenre: job.ext.name,
    initialStatus: BookReadingStatus.reading,
    initialCoverPath: cover,
    onSave: ({
      required title,
      required author,
      required genre,
      required status,
      template,
      customCoverPath,
      accentArgb,
    }) async {
      // Mẫu vẽ bìa mới thay ảnh; còn lại giữ ảnh đã chọn hoặc ảnh gốc.
      final drawn = template != null && !template.keepsImage;
      try {
        await store.saveJob(
          library,
          title: title,
          author: author,
          genre: genre,
          status: status,
          coverPath: drawn ? null : (customCoverPath ?? cover),
          template: template,
          accentArgb: accentArgb,
        );
        if (context.mounted) extToast(context, 'Đã lưu vào Thư viện sách');
      } catch (e) {
        if (context.mounted) extToast(context, 'Lưu lỗi: $e');
      }
    },
  );
}

Widget _body(BuildContext context) {
  final store = ExtStore.instance;
  final job = store.job;
  void close([String? result]) => Navigator.of(context).pop(result);

  if (job == null) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Lượt tải đã đóng.', textAlign: TextAlign.center),
        const SizedBox(height: 14),
        NeoBlockButton(text: 'Đóng', onTap: close),
      ],
    );
  }

  final title = switch (job.phase) {
    ExtJobPhase.scanning => 'Đang quét mục lục',
    ExtJobPhase.choose => 'Chọn chương để tải',
    ExtJobPhase.downloading => 'Đang tải truyện',
    ExtJobPhase.done => 'Tải xong',
    ExtJobPhase.failed => 'Không tải được',
  };

  Widget pair(Widget left, Widget right) => Row(
        children: [
          Expanded(child: left),
          const SizedBox(width: 10),
          Expanded(child: right),
        ],
      );

  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
      const SizedBox(height: 4),
      Text(job.item.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      Text(job.message, style: const TextStyle(fontSize: 12.5)),
      const SizedBox(height: 10),
      if (job.busy) ...[
        LinearProgressIndicator(
            value: job.total > 0 ? job.done / job.total : null),
        const SizedBox(height: 14),
      ],
      ...switch (job.phase) {
        ExtJobPhase.scanning => [
            pair(
              NeoBlockButton(text: 'Chạy ẩn', height: 42, onTap: close),
              NeoBlockButton(
                  text: 'Hủy',
                  height: 42,
                  onTap: () {
                    close();
                    store.discardJob();
                  }),
            ),
          ],
        ExtJobPhase.choose => [
            _RangeForm(key: ValueKey(job.toc), job: job, onClose: close),
          ],
        ExtJobPhase.downloading => [
            NeoBlockButton(text: 'Chạy ẩn', height: 42, onTap: close),
            const SizedBox(height: 10),
            pair(
              NeoBlockButton(
                  text: 'Dừng, giữ lại', height: 42, onTap: store.stopDownload),
              NeoBlockButton(
                  text: 'Hủy bỏ',
                  height: 42,
                  onTap: () {
                    close();
                    store.discardJob();
                  }),
            ),
          ],
        ExtJobPhase.done => [
            NeoBlockButton(
              text: 'Lưu vào Thư viện',
              icon: Icons.save_rounded,
              fill: _amber,
              foreground: _ink,
              onTap: () => close('save'),
            ),
            const SizedBox(height: 10),
            pair(
              NeoBlockButton(text: 'Để sau', height: 42, onTap: close),
              NeoBlockButton(
                  text: 'Bỏ',
                  height: 42,
                  onTap: () {
                    close();
                    store.discardJob();
                  }),
            ),
          ],
        ExtJobPhase.failed => [
            pair(
              NeoBlockButton(text: 'Thử lại', height: 42, onTap: store.rescan),
              NeoBlockButton(
                  text: 'Đóng',
                  height: 42,
                  onTap: () {
                    close();
                    store.discardJob();
                  }),
            ),
          ],
      },
    ],
  );
}

/// Chọn khoảng chương trước khi tải.
class _RangeForm extends StatefulWidget {
  const _RangeForm({super.key, required this.job, required this.onClose});

  final ExtJob job;
  final VoidCallback onClose;

  @override
  State<_RangeForm> createState() => _RangeFormState();
}

class _RangeFormState extends State<_RangeForm> {
  late final _from = TextEditingController(text: '1');
  late final _to = TextEditingController(text: '${widget.job.toc.length}');

  int get _count => widget.job.toc.length;

  /// Khoảng đang nhập (tính từ 1), null nếu không hợp lệ.
  (int, int)? get _range {
    final a = int.tryParse(_from.text.trim());
    final b = int.tryParse(_to.text.trim());
    if (a == null || b == null || a < 1 || b > _count || a > b) return null;
    return (a, b);
  }

  void _set(int a, int b) => setState(() {
        _from.text = '$a';
        _to.text = '$b';
      });

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final reading = widget.job.item.chapterIndex.clamp(0, _count - 1) + 1;
    final toc = widget.job.toc;
    Widget field(TextEditingController c, String label) => Expanded(
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: label, isDense: true),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ExtPill(
                label: 'Tất cả',
                selected: range == (1, _count),
                onTap: () => _set(1, _count)),
            for (final n in const [50, 100, 500])
              if (_count > n) ...[
                ExtPill(
                    label: '$n đầu',
                    selected: range == (1, n),
                    onTap: () => _set(1, n)),
              ],
            if (_count > 50)
              ExtPill(
                  label: '50 mới nhất',
                  selected: range == (_count - 49, _count),
                  onTap: () => _set(_count - 49, _count)),
            if (reading > 1)
              ExtPill(
                  label: 'Từ chương đang đọc',
                  selected: range == (reading, _count),
                  onTap: () => _set(reading, _count)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            field(_from, 'Từ chương'),
            const SizedBox(width: 10),
            field(_to, 'Đến chương'),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          range == null
              ? 'Nhập trong khoảng 1 đến $_count.'
              : '${range.$2 - range.$1 + 1} chương: '
                  '${toc[range.$1 - 1].title} → ${toc[range.$2 - 1].title}',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5),
        ),
        const SizedBox(height: 14),
        NeoBlockButton(
          text: 'Bắt đầu tải',
          icon: Icons.download_rounded,
          fill: _amber,
          foreground: _ink,
          enabled: range != null,
          onTap: () {
            final r = _range;
            if (r == null) return;
            ExtStore.instance
                .startDownload(math.max(0, r.$1 - 1), r.$2 - 1);
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: NeoBlockButton(
                  text: 'Quét lại',
                  height: 42,
                  onTap: ExtStore.instance.rescan),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: NeoBlockButton(
                  text: 'Hủy',
                  height: 42,
                  onTap: () {
                    widget.onClose();
                    ExtStore.instance.discardJob();
                  }),
            ),
          ],
        ),
      ],
    );
  }
}
