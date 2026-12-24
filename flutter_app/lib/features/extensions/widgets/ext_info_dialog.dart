import 'package:flutter/material.dart';

import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';

/// Các mục hướng dẫn sau nút chấm than của Thư viện mở rộng. Điều kiện ở
/// mục 1 phải khớp với `ExtStore.importLocal`.
const _sections = <({String title, List<String> lines, String code})>[
  (
    title: '1. Yêu cầu tệp tiện ích để nhập',
    lines: [
      'Tệp đuôi .zip, tối đa 10 MB; mỗi tệp bên trong tối đa 2 MB.',
      'Bên trong gồm plugin.json, thư mục src/ chứa các tệp .js và icon.png '
          '(không bắt buộc). Nén cả thư mục cũng được.',
      'plugin.json bắt buộc có "name" và "source" (địa chỉ trang). "type" là '
          'novel, chinese_novel, comic hoặc audio (sách nói); bỏ trống là novel.',
      'Script bắt buộc: detail, toc, chap, và ít nhất một trong home, genre, '
          'search. page không bắt buộc.',
      'Mỗi tệp script có hàm execute(...) trả về Response.success(dữ liệu). '
          'Cùng định dạng với tiện ích VBook; tiện ích đã mã hóa không chạy được.',
    ],
    code: '{\n'
        '  "metadata": {\n'
        '    "name": "Nguồn của tôi",\n'
        '    "source": "https://vidu.com",\n'
        '    "type": "novel",\n'
        '    "version": 1\n'
        '  },\n'
        '  "script": {\n'
        '    "home": "home.js",\n'
        '    "detail": "detail.js",\n'
        '    "toc": "toc.js",\n'
        '    "chap": "chap.js"\n'
        '  }\n'
        '}',
  ),
  (
    title: 'Dữ liệu mỗi script trả về',
    lines: [
      'home, genre: danh sách {title, input, script}.',
      'Script được home, genre gọi và search: [{name, link, cover, description}].',
      'detail: {name, author, cover, description}.',
      'toc: [{name, url}].',
      'chap: truyện chữ trả HTML; truyện tranh trả danh sách link ảnh; sách nói '
          'trả link âm thanh (mp3, m4a...).',
    ],
    code: '',
  ),
];

void showExtInfoDialog(BuildContext context) {
  showNeoFloatingDialog<void>(
    context: context,
    builder: (ctx) => SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in _sections) ...[
            Text(s.title,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            for (final line in s.lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• $line',
                    style: const TextStyle(fontSize: 12.5, height: 1.4)),
              ),
            if (s.code.isNotEmpty) ...[
              const Text('Ví dụ plugin.json:',
                  style:
                      TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              SelectableText(s.code,
                  style:
                      const TextStyle(fontSize: 11.5, fontFamily: 'monospace')),
            ],
            const SizedBox(height: 14),
          ],
          NeoBlockButton(text: 'Đóng', onTap: () => Navigator.of(ctx).pop()),
        ],
      ),
    ),
  );
}
