import 'package:flutter/material.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../cleanbook/state/cleanbook_controller.dart';
import '../../cleanbook/widgets/cleanbook_dialogs.dart';
import '../../library/state/library_controller.dart';
import '../../library/widgets/library_dialogs.dart';
import '../../sync/screens/sync_settings_screen.dart';
import '../../sync/state/cloud_sync_controller.dart';
import '../widgets/library_info_dialog.dart';
import '../widgets/reading_stats_dialog.dart';

/// Mục Cài đặt: viên thuốc trên cùng chuyển giữa "Cài đặt chung" và Studio.
class SettingsHubScreen extends StatefulWidget {
  const SettingsHubScreen({
    super.key,
    required this.library,
    required this.cleanbook,
    required this.cloudSync,
    required this.studio,
  });

  final LibraryController library;
  final CleanbookController cleanbook;
  final CloudSyncController cloudSync;
  final Widget studio;

  @override
  State<SettingsHubScreen> createState() => _SettingsHubScreenState();
}

class _SettingsHubScreenState extends State<SettingsHubScreen> {
  bool _generalOpen = true;
  bool _studioOpen = true;

  Widget _section(String title, IconData icon, bool open, VoidCallback toggle,
      Widget body) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: toggle,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Icon(icon, size: 22),
                const SizedBox(width: 10),
                Text(title,
                    style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.3)),
                const Spacer(),
                Container(
                  width: 34,
                  height: 34,
                  decoration: neoRaised(context, radius: 99),
                  child: AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: const Icon(Icons.keyboard_arrow_down_rounded,
                        size: 22),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Thu gọn thì giữ nguyên trạng thái bên trong, chỉ ẩn đi.
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Offstage(
            offstage: !open,
            child: TickerMode(enabled: open, child: body),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          _section(
            'Cài đặt chung',
            Icons.settings_rounded,
            _generalOpen,
            () => setState(() => _generalOpen = !_generalOpen),
            _GeneralSettings(
              library: widget.library,
              cleanbook: widget.cleanbook,
              cloudSync: widget.cloudSync,
            ),
          ),
          _section(
            'Studio',
            Icons.graphic_eq_rounded,
            _studioOpen,
            () => setState(() => _studioOpen = !_studioOpen),
            widget.studio,
          ),
        ],
      ),
    );
  }
}

class _GeneralSettings extends StatelessWidget {
  const _GeneralSettings({
    required this.library,
    required this.cleanbook,
    required this.cloudSync,
  });

  final LibraryController library;
  final CleanbookController cleanbook;
  final CloudSyncController cloudSync;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget tile(IconData icon, String title, String subtitle,
        {VoidCallback? onTap, Widget? trailing}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: NeoCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            cornerRadius: 18,
            child: Row(
              children: [
                Icon(icon, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style: TextStyle(
                              fontSize: 11.5, color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                trailing ?? const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: AnimatedBuilder(
              animation: library,
              builder: (context, _) => Column(
                children: [
                  tile(
                    library.isDarkMode
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_rounded,
                    'Chế độ tối',
                    'Đổi giữa nền sáng và nền tối',
                    onTap: () => library.setDarkMode(!library.isDarkMode),
                    trailing: Switch(
                      value: library.isDarkMode,
                      onChanged: library.setDarkMode,
                    ),
                  ),
                  tile(
                    Icons.palette_rounded,
                    'Giao diện ứng dụng',
                    'Nền sáng tối, phong cách giao diện',
                    onTap: () => showAppInterfaceDialog(
                        context: context, controller: library),
                  ),
                  tile(
                    Icons.menu_book_rounded,
                    'Cài đặt đọc sách',
                    'Chung cho mọi sách trong thư viện',
                    onTap: () => showReaderGeneralSettingsSheet(
                        context: context, controller: library),
                  ),
                  tile(
                    Icons.auto_awesome_rounded,
                    'Cài đặt Cleanbook',
                    'Dọn và làm sạch nội dung sách',
                    onTap: () => showCleanbookSettingsDialog(
                        context: context, controller: cleanbook),
                  ),
                  tile(
                    Icons.timer_rounded,
                    'Thời gian đọc',
                    'Thống kê theo tuần, tháng, năm',
                    onTap: () => showReadingStatsDialog(context),
                  ),
                  tile(
                    Icons.cloud_sync_rounded,
                    'Đồng bộ đám mây',
                    'Sao lưu và khôi phục thư viện',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            SyncSettingsScreen(controller: cloudSync),
                      ),
                    ),
                  ),
                  tile(
                    Icons.help_outline_rounded,
                    'Hướng dẫn',
                    'Cách dùng thư viện, đọc sách và Cleanbook',
                    onTap: () => showGuideDialog(
                        context: context, controller: library),
                  ),
                  tile(
                    Icons.privacy_tip_rounded,
                    'Pháp lý và quyền riêng tư',
                    'Chính sách, điều khoản sử dụng',
                    onTap: () => showLegalDialog(context: context),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
      ),
    );
  }
}
