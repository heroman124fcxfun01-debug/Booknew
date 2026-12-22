import 'package:flutter/material.dart';
import '../../../core/widgets/neo_controls.dart';

/// Mục Thư viện: tiêu đề bên trái, nút hai chiều bên phải để chuyển giữa thư
/// viện sách và thư viện mở rộng. Cả hai giữ nguyên trạng thái khi chuyển.
class LibraryHubScreen extends StatefulWidget {
  const LibraryHubScreen({
    super.key,
    required this.main,
    required this.extended,
  });

  /// Dựng màn hình, nhận nút chuyển mục để đặt vào dòng tiêu đề.
  final Widget Function(Widget modeSwitch) main;
  final Widget Function(Widget modeSwitch) extended;

  @override
  State<LibraryHubScreen> createState() => _LibraryHubScreenState();
}

class _LibraryHubScreenState extends State<LibraryHubScreen> {
  int _index = 0;
  bool _extVisited = false;

  Widget _switch(BuildContext context, String label) => GestureDetector(
        onTap: () => setState(() => _index = _index == 0 ? 1 : 0),
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: neoRaised(context, radius: 99),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.swap_horiz_rounded, size: 17),
              const SizedBox(width: 6),
              Text(label,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_index == 1) _extVisited = true;
    return IndexedStack(
      index: _index,
      children: [
        widget.main(_switch(context, 'Mở rộng')),
        _extVisited
            ? widget.extended(_switch(context, 'Thư viện'))
            : const SizedBox.shrink(),
      ],
    );
  }
}
