import 'package:flutter/material.dart';
import '../../../core/widgets/hub_pill.dart';

/// Mục Thư viện: viên thuốc trên cùng chuyển giữa thư viện chính và thư viện
/// mở rộng. Cả hai giữ nguyên trạng thái khi chuyển qua lại.
class LibraryHubScreen extends StatefulWidget {
  const LibraryHubScreen({
    super.key,
    required this.main,
    required this.extended,
  });

  final Widget main;
  final Widget extended;

  @override
  State<LibraryHubScreen> createState() => _LibraryHubScreenState();
}

class _LibraryHubScreenState extends State<LibraryHubScreen> {
  int _index = 0;
  bool _extVisited = false;

  @override
  Widget build(BuildContext context) {
    if (_index == 1) _extVisited = true;
    return Column(
      children: [
        HubPill(
          labels: const ['Thư viện chính', 'Thư viện mở rộng'],
          index: _index,
          onChanged: (i) => setState(() => _index = i),
        ),
        Expanded(
          // Viên thuốc đã chừa tai thỏ: phần dưới không chừa thêm lần nữa.
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: IndexedStack(
            index: _index,
            children: [
              widget.main,
              _extVisited ? widget.extended : const SizedBox.shrink(),
            ],
            ),
          ),
        ),
      ],
    );
  }
}
