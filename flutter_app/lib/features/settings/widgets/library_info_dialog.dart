import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/neo_style.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../library/models/library_models.dart';
import '../../library/state/library_controller.dart';
import '../data/app_appearance.dart';
import 'appearance_sheet.dart';
import 'reading_stats_dialog.dart';

const _appVersion = '2.0';

/// Nút "!" ở thư viện: giao diện, hướng dẫn, thống kê và điều khoản.
void showLibraryInfoStatsDialog({
  required BuildContext context,
  required LibraryController controller,
}) {
  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height - 64),
      child: AnimatedBuilder(
        animation: controller,
        builder: (ctx, _) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Header(),
              const SizedBox(height: 10),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(right: 4, bottom: 4),
                  children: [
                    _ThemeCard(controller: controller),
                    const SizedBox(height: 8),
                    _AppearanceCard(onTap: () {
                      Navigator.of(ctx).pop();
                      showAppearanceSheet(context);
                    }),
                    const SizedBox(height: 8),
                    const _StyleCard(),
                    const SizedBox(height: 8),
                    _ReadingTimeCard(onTap: () {
                      Navigator.of(ctx).pop();
                      showReadingStatsDialog(context);
                    }),
                    const SizedBox(height: 8),
                    _LibraryGuide(controller: controller),
                    const SizedBox(height: 8),
                    const _CleanbookGuide(),
                    const SizedBox(height: 10),
                    const _LegalSections(),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              NeoPrimaryButton(
                text: 'Đóng',
                height: 40,
                onTap: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Hộp thoại một mục riêng của Cài đặt chung.
void _showPanel({
  required BuildContext context,
  required String title,
  required String subtitle,
  required LibraryController? controller,
  required List<Widget> Function(BuildContext ctx) children,
}) {
  Widget body(BuildContext ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            const SizedBox(height: 2),
            Text(subtitle,
                style: const TextStyle(fontSize: 11, color: Color(0xFF71717A))),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(right: 4, bottom: 4),
                children: children(ctx),
              ),
            ),
            const SizedBox(height: 10),
            NeoPrimaryButton(
              text: 'Đóng',
              height: 40,
              onTap: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      );
  showNeoFloatingDialog(
    context: context,
    builder: (ctx) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height - 64),
      child: controller == null
          ? body(ctx)
          : AnimatedBuilder(
              animation: controller, builder: (ctx, _) => body(ctx)),
    ),
  );
}

/// Giao diện ứng dụng: nền sáng/tối, phong cách giao diện, nền và cỡ chữ.
void showAppInterfaceDialog({
  required BuildContext context,
  required LibraryController controller,
}) {
  _showPanel(
    context: context,
    title: 'Giao diện ứng dụng',
    subtitle: 'Nền sáng tối và phong cách giao diện',
    controller: controller,
    children: (ctx) => [
      _ThemeCard(controller: controller),
      const SizedBox(height: 8),
      const _StyleCard(),
      const SizedBox(height: 8),
      _AppearanceCard(onTap: () {
        Navigator.of(ctx).pop();
        showAppearanceSheet(context);
      }),
    ],
  );
}

/// Hướng dẫn sử dụng thư viện và Cleanbook.
void showGuideDialog({
  required BuildContext context,
  required LibraryController controller,
}) {
  _showPanel(
    context: context,
    title: 'Hướng dẫn',
    subtitle: 'Phiên bản $_appVersion · Đọc sách ngoại tuyến',
    controller: controller,
    children: (ctx) => [
      _LibraryGuide(controller: controller),
      const SizedBox(height: 8),
      const _CleanbookGuide(),
    ],
  );
}

/// Pháp lý và quyền riêng tư: chính sách, điều khoản...
void showLegalDialog({required BuildContext context}) {
  _showPanel(
    context: context,
    title: 'Pháp lý và quyền riêng tư',
    subtitle: 'Chính sách quyền riêng tư, điều khoản sử dụng',
    controller: null,
    children: (ctx) => [const _LegalSections()],
  );
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            boxShadow: neoDrop(context),
            color: BooknewColors.amberGold,
            shape: BoxShape.circle,
            border: Border.all(color: context.neo.inkBorder, width: 1.5),
          ),
          child: const Text('!',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: BooknewColors.neoInkLight)),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Hướng dẫn & Thông tin Booknew',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
              Text('Phiên bản $_appVersion · Đọc sách ngoại tuyến',
                  style: TextStyle(fontSize: 11, color: Color(0xFF71717A))),
            ],
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: neoRaised(context, radius: 14),
        child: child,
      );
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.controller});
  final LibraryController controller;

  @override
  Widget build(BuildContext context) {
    final dark = controller.isDarkMode;
    return _Card(
      child: Row(
        children: [
          Icon(dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
              size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Giao diện Sáng/Tối',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                Text('Đang bật Chế độ ${dark ? 'Tối' : 'Sáng'}',
                    style: const TextStyle(fontSize: 11)),
              ],
            ),
          ),
          NeoDropletSwitch(value: dark, onChanged: controller.setDarkMode),
        ],
      ),
    );
  }
}

class _AppearanceCard extends StatelessWidget {
  const _AppearanceCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return NeoPressEffect(
      onTap: onTap,
      child: const _Card(
        child: Row(
          children: [
            Icon(Icons.wallpaper_rounded, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Nền giao diện',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  Text('Màu, ảnh nền, phông chữ, cỡ chữ, thu phóng',
                      style: TextStyle(fontSize: 11)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 20),
          ],
        ),
      ),
    );
  }
}

/// Chọn phong cách giao diện: chỉ đổi hình thức, vị trí các nút giữ nguyên.
class _StyleCard extends StatelessWidget {
  const _StyleCard();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppAppearance.instance,
      builder: (context, _) {
        final current = AppAppearance.instance.style;
        final cs = Theme.of(context).colorScheme;
        return _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.style_rounded, size: 20),
                  SizedBox(width: 10),
                  Text('Phong cách giao diện',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 4),
              Text(current.hint, style: const TextStyle(fontSize: 11)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final style in NeoStyle.values)
                    NeoPressEffect(
                      onTap: () => AppAppearance.instance.setStyle(style),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        decoration: neoRaised(context,
                            radius: 999,
                            color:
                                style == current ? cs.primary : cs.surface),
                        child: Text(
                          style.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color:
                                style == current ? cs.onPrimary : cs.onSurface,
                          ),
                        ),
                      ),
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

class _ReadingTimeCard extends StatelessWidget {
  const _ReadingTimeCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return NeoPressEffect(
      onTap: onTap,
      child: const _Card(
        child: Row(
          children: [
            Icon(Icons.timer_rounded, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Thời gian đọc',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  Text('Số giờ đọc theo tuần, tháng, năm và sách đọc xong',
                      style: TextStyle(fontSize: 11)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 20),
          ],
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style:
                const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
      );
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('•  ',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900)),
            Expanded(
              child: Text(text,
                  style: const TextStyle(fontSize: 11.5, height: 1.45)),
            ),
          ],
        ),
      );
}

class _LibraryGuide extends StatelessWidget {
  const _LibraryGuide({required this.controller});
  final LibraryController controller;

  @override
  Widget build(BuildContext context) {
    var epub = 0, pdf = 0, comic = 0, other = 0, chapters = 0, done = 0;
    for (final book in controller.books) {
      final type = book.sourceType.toUpperCase();
      if (type == 'EPUB') {
        epub++;
      } else if (type == 'PDF') {
        pdf++;
      } else if (type == 'CBZ' || type == 'CBR') {
        comic++;
      } else {
        other++;
      }
      chapters += book.chapterCount;
      if (book.readingStatus == BookReadingStatus.completed ||
          book.progressPercent >= 100) {
        done++;
      }
    }
    final rows = [
      ('Tổng số sách', '${controller.books.length} cuốn'),
      (
        'Định dạng sách chữ',
        '$epub EPUB · $pdf PDF${other > 0 ? ' · $other khác' : ''}'
      ),
      if (comic > 0) ('Truyện tranh (CBZ/CBR)', '$comic bộ'),
      ('Tổng số chương / trang', '$chapters mục'),
      ('Bộ sưu tập', '${controller.collections.length} bộ'),
      ('Đã đọc xong', '$done cuốn'),
    ];
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Title('1. Hướng dẫn Thư viện sách'),
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                      child: Text(label,
                          style: const TextStyle(fontSize: 11.5))),
                  Text(value,
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          const _Bullet(
              'Nhập nhanh EPUB, PDF, TXT, MOBI, AZW3, FB2, CBZ bằng nút + góc '
              'trên phải. Sách khóa DRM và truyện CBR nén kiểu RAR chưa mở được.'),
          const _Bullet(
              'Bấm menu 3 chấm (⋮) bên cạnh từng cuốn để sửa tên, tác giả, thể '
              'loại và đổi bìa, dịch sách, làm sạch, xuất EPUB / chia sẻ, thêm '
              'vào bộ sưu tập hoặc xóa.'),
          const _Bullet(
              'Đọc cuộn dọc hoặc lật trang 3D, nghe bằng giọng máy hoặc giọng '
              'AI VieNeu v3 Turbo 48 kHz, nhấn giữ một từ để nghe từ đó, đánh '
              'dấu trang và ghi chú.'),
        ],
      ),
    );
  }
}

class _CleanbookGuide extends StatelessWidget {
  const _CleanbookGuide();

  @override
  Widget build(BuildContext context) => const _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Title('2. Hướng dẫn bộ lọc làm sạch CleanBook'),
            _Bullet(
                'Lớp 1 · Dọn tự động: xóa link quảng cáo, tiêu đề rác và chú '
                'thích; chuẩn hóa hội thoại, khoảng trắng, dấu câu; sửa lỗi '
                'chính tả thường gặp; chạy Thư viện thay thế và Ghi nhớ lỗi của '
                'riêng bạn.'),
            _Bullet(
                'Lớp 2 · Rà theo ngữ cảnh: dùng từ điển hơn 45.000 từ ghép '
                'tiếng Việt để đánh dấu câu đáng ngờ, kể cả âm tiết bị cắt rời '
                '(ngư ời → người), rồi gợi ý để bạn duyệt trước khi sửa.'),
            _Bullet(
                'Sửa tay và làm sạch hàng loạt: chọn 1 tệp để rà từng lỗi trước '
                'khi lưu, hoặc chọn nhiều tệp để tự dọn một lượt.'),
          ],
        ),
      );
}

const _legal = [
  (
    'Chính sách quyền riêng tư (Privacy Policy)',
    'Sách, từ điển sửa lỗi, ghi chú và thiết lập được lưu ngay trên máy bạn. '
        'Booknew không có máy chủ riêng, không quảng cáo, không thu thập hay '
        'bán dữ liệu cá nhân.\n\n'
        'Ứng dụng chỉ dùng mạng khi bạn dùng tính năng cần mạng: quét truyện từ '
        'web và extension (trang nguồn sẽ thấy yêu cầu từ máy bạn), tải gói '
        'giọng đọc hoặc từ điển dịch, và đồng bộ Google Drive (lưu vào Drive '
        'của chính bạn). Bộ dịch và nhận chữ ML Kit của Google chạy trên máy, '
        'nhưng Google có thể thu số liệu kỹ thuật của bộ này.'
  ),
  (
    'Điều khoản sử dụng (Terms of Use)',
    'Booknew là công cụ hỗ trợ làm sạch định dạng, biên tập, đọc sách và '
        'chuyển văn bản thành giọng nói (TTS) phục vụ mục đích cá nhân. Người '
        'dùng tự chịu trách nhiệm pháp lý đối với nguồn gốc và quyền sử dụng '
        'các tệp nhập vào và nội dung tải từ web.\n\n'
        'Extension là mã của bên thứ ba, do tác giả của từng nguồn duy trì; '
        'Booknew không sở hữu nội dung trên các trang đó.'
  ),
  (
    'Tuyên bố bản quyền nội dung & Khiếu nại (DMCA)',
    'Booknew không cung cấp sẵn nội dung sách. Mọi tài liệu đều do người dùng '
        'chủ động nạp từ máy hoặc tải từ trang web mình chọn. Nếu có thắc mắc '
        'hoặc yêu cầu liên quan đến bản quyền và kỹ thuật, vui lòng liên hệ '
        'qua email: support@booktiflo.app.'
  ),
  (
    'Phần mềm & Thư viện mã nguồn mở',
    '• ONNX Runtime (Microsoft, MIT)\n'
        '• VieNeu-TTS v3 Turbo (Phạm Nguyễn Ngọc Bảo / pnnbao97, Apache 2.0)\n'
        '• Flutter & Dart (Google, BSD)\n'
        '• pdfrx / PDFium, flutter_inappwebview và các gói Dart khác\n'
        '• Google ML Kit (dịch và nhận chữ trên máy)'
  ),
];

class _LegalSections extends StatelessWidget {
  const _LegalSections();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title('Pháp lý, Quyền riêng tư & Mã nguồn mở'),
        for (final (title, body) in _legal)
          NeoTile(
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 12),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              shape: const Border(),
              collapsedShape: const Border(),
              dense: true,
              title: Text(title,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700)),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(body,
                      style: const TextStyle(fontSize: 11.5, height: 1.45)),
                ),
              ],
            ),
          ),
        TextButton(
          onPressed: () => showLicensePage(
            context: context,
            applicationName: 'Booknew',
            applicationVersion: _appVersion,
          ),
          child: const Text('Xem toàn bộ giấy phép',
              style: TextStyle(fontSize: 12)),
        ),
      ],
    );
  }
}
