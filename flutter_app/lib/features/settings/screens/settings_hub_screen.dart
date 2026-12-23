import 'package:flutter/material.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/hub_pill.dart';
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
  int _index = 0;
  bool _studioVisited = false;

  @override
  Widget build(BuildContext context) {
    if (_index == 1) _studioVisited = true;
    return Column(
      children: [
        // Hai mục lớn: viên thuốc gọn ở trên cùng để chuyển qua lại.
        HubPill(
          labels: const ['Cài đặt chung', 'Studio'],
          index: _index,
          height: 36,
          maxWidth: 250,
          onChanged: (i) => setState(() => _index = i),
        ),
        Expanded(
          child: IndexedStack(
            index: _index,
            children: [
              ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 120),
                children: [
                  _GeneralSettings(
                    library: widget.library,
                    cleanbook: widget.cleanbook,
                    cloudSync: widget.cloudSync,
                  ),
                ],
              ),
              _studioVisited
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.only(top: 8, bottom: 120),
                      child: widget.studio,
                    )
                  : const SizedBox.shrink(),
            ],
          ),
        ),
      ],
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
