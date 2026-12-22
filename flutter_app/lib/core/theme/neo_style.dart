/// Bốn phong cách giao diện. Chỉ đổi hình thức (viền, bóng, bo góc, màu),
/// vị trí các nút và mục giữ nguyên.
enum NeoStyle { goc, ios, eink, lumia }

extension NeoStyleInfo on NeoStyle {
  String get id => name;

  String get label {
    switch (this) {
      case NeoStyle.goc:
        return 'Nổi khối';
      case NeoStyle.ios:
        return 'iOS';
      case NeoStyle.eink:
        return 'E-ink';
      case NeoStyle.lumia:
        return 'Lumia';
    }
  }

  String get hint {
    switch (this) {
      case NeoStyle.goc:
        return 'Kiểu gốc: viền mực, bóng cứng';
      case NeoStyle.ios:
        return 'Kính mờ như iOS mới, nền xám nhóm, bo tròn';
      case NeoStyle.eink:
        return 'Đen trắng, viền đậm, hợp máy đọc sách';
      case NeoStyle.lumia:
        return 'Phẳng, vuông vức, không viền';
    }
  }

  static NeoStyle fromId(String? id) {
    for (final style in NeoStyle.values) {
      if (style.name == id) return style;
    }
    return NeoStyle.goc;
  }
}
