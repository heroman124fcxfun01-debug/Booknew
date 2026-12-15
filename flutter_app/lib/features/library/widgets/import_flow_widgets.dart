import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../data/book_converter.dart';

/// Câu hỏi khi nhập tệp chưa phải EPUB, dùng chung Thư viện và CleanBook.
class ImportChoiceBody extends StatelessWidget {
  const ImportChoiceBody({
    super.key,
    required this.what,
    required this.hasScanned,
    required this.onChoose,
    required this.onCancel,
  });

  final String what;
  final bool hasScanned;
  final ValueChanged<ImportChoice> onChoose;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Chuyển thành EPUB?',
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text('$what chưa phải EPUB. Bạn muốn nhập thế nào?',
            style: const TextStyle(fontSize: 12.5, height: 1.4)),
        if (hasScanned) ...[
          const SizedBox(height: 6),
          const Text(
              'Có PDF dạng ảnh: chuyển EPUB sẽ nhận dạng chữ (OCR), lâu hơn. '
              'Truyện tranh thì nên giữ nguyên.',
              style: TextStyle(fontSize: 11.5, height: 1.4)),
        ],
        const SizedBox(height: 14),
        NeoPrimaryButton(
          text: 'Chuyển thành EPUB',
          onTap: () => onChoose(ImportChoice.epub),
        ),
        const SizedBox(height: 8),
        NeoSurfacePillButton(
          text: 'Chuyển EPUB + quét làm sạch',
          onTap: () => onChoose(ImportChoice.epubClean),
        ),
        const SizedBox(height: 8),
        NeoSurfacePillButton(
          text: 'Giữ nguyên định dạng gốc',
          onTap: () => onChoose(ImportChoice.keep),
        ),
        const SizedBox(height: 6),
        TextButton(onPressed: onCancel, child: const Text('Hủy')),
      ],
    );
  }
}

Future<ImportChoice?> showImportChoice(BuildContext context, String what,
        {required bool hasScanned}) =>
    showNeoFloatingDialog<ImportChoice>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: ImportChoiceBody(
          what: what,
          hasScanned: hasScanned,
          onChoose: (choice) => Navigator.of(ctx).pop(choice),
          onCancel: () => Navigator.of(ctx).pop(),
        ),
      ),
    );

/// Tiến độ nhập / chuyển đổi, có nút hủy.
class ImportProgressBody extends StatelessWidget {
  const ImportProgressBody({
    super.key,
    required this.status,
    required this.progress,
    required this.onCancel,
  });

  final String status;
  final double progress;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Đang xử lý sách…',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        LinearProgressIndicator(value: progress.clamp(0.0, 1.0)),
        const SizedBox(height: 10),
        Text(status, style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 6),
        TextButton(onPressed: onCancel, child: const Text('Hủy')),
      ],
    );
  }
}

/// Lớp phủ mờ với một thẻ ở giữa, đặt trong [Stack] của màn hình.
class ImportModal extends StatelessWidget {
  const ImportModal({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.45),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 380),
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: neo.paperSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: neo.inkBorder, width: 1.8),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
