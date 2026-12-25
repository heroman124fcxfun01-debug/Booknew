/// Dựng nội dung file .txt liệt kê mọi truyện/sách theo từng mục.
library;

/// Một mục lớn (thư viện) gồm nhiều mục con; mỗi mục con là danh sách dòng.
typedef TitleSection = ({String name, Map<String, List<String>> groups});

/// "Tên - Tác giả"; bỏ tác giả nếu trống.
String titleLine(String title, String author) {
  String flat(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
  final a = flat(author);
  return a.isEmpty ? flat(title) : '${flat(title)} - $a';
}

String buildTitleList(List<TitleSection> sections, DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  final out = StringBuffer()
    ..writeln('DANH SÁCH TRUYỆN BOOKNEW')
    ..writeln('Xuất ngày ${two(now.day)}/${two(now.month)}/${now.year}');
  for (final section in sections) {
    final total =
        section.groups.values.fold<int>(0, (sum, list) => sum + list.length);
    out
      ..writeln()
      ..writeln('========================================')
      ..writeln('${section.name.toUpperCase()} ($total)')
      ..writeln('========================================');
    section.groups.forEach((name, lines) {
      out
        ..writeln()
        ..writeln('--- ${section.name} > $name (${lines.length}) ---');
      if (lines.isEmpty) out.writeln('(chưa có)');
      final sorted = [...lines]
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      for (var i = 0; i < sorted.length; i++) {
        out.writeln('${i + 1}. ${sorted[i]}');
      }
    });
  }
  return out.toString();
}
