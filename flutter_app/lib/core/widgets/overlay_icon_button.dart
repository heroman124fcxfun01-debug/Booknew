import 'package:flutter/material.dart';

/// Nút đặt trên trang ảnh tối. Tự vẽ nền đen, biểu tượng trắng, vì kiểu
/// IconButton chung của app có nền sáng làm biểu tượng trắng bị chìm mất.
class OverlayIconButton extends StatelessWidget {
  const OverlayIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(4),
        child: Tooltip(
          message: tooltip,
          child: Material(
            color: const Color(0x99000000),
            shape: const CircleBorder(side: BorderSide(color: Colors.white54)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 38,
                height: 38,
                child: Icon(icon, size: 20, color: Colors.white),
              ),
            ),
          ),
        ),
      );
}
