import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/hanging_sign.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../cleanbook/state/cleanbook_controller.dart';
import '../../cleanbook/widgets/cleanbook_dialogs.dart';
import '../../extensions/state/ext_store.dart';
import '../../library/data/title_list_export.dart';
import '../../library/state/library_controller.dart';
import '../../library/widgets/library_dialogs.dart';
import '../../sync/screens/sync_settings_screen.dart';
import '../../sync/state/cloud_sync_controller.dart';
import '../widgets/library_info_dialog.dart';
import '../widgets/reading_stats_dialog.dart';

/// Mục Cài đặt (chung). Studio đã tách thành mục lớn riêng trên thanh dock.
class SettingsHubScreen extends StatelessWidget {
  const SettingsHubScreen({
    super.key,
    required this.library,
    required this.cleanbook,
    required this.cloudSync,
  });

  final LibraryController library;
  final CleanbookController cleanbook;
  final CloudSyncController cloudSync;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(top: 10, bottom: 120),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
                alignment: Alignment.centerLeft,
                child: HangingSign(text: 'Cài đặt chung')),
          ),
          _GeneralSettings(
            library: library,
            cleanbook: cleanbook,
            cloudSync: cloudSync,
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

  /// Lưu file .txt liệt kê mọi truyện theo từng mục của hai thư viện.
  Future<void> _exportTitles(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final store = ExtStore.instance;
      await store.load();
      final text = <String>[];
      final comics = <String>[];
      for (final b in library.books) {
        (b.isComic ? comics : text).add(titleLine(b.title, b.author));
      }
      final extText = <String>[];
      final extComics = <String>[];
      final extAudio = <String>[];
      for (final i in store.shelf.values) {
        if (!i.favorite && !i.online) continue;
        final ext = store.extOf(i);
        final list = (ext?.isAudio ?? false)
            ? extAudio
            : ((ext?.isComic ?? false) ? extComics : extText);
        list.add(titleLine(i.title, i.author));
      }
      final content = buildTitleList([
        (
          name: 'Thư viện chung',
          groups: {
            'Sách chữ': text,
            'Truyện tranh': comics,
            'Sách nói': [
              for (final a in library.audiobooks) titleLine(a.title, a.author),
            ],
          },
        ),
        (
          name: 'Thư viện mở rộng',
          groups: {
            'Truyện tranh': extComics,
            'Truyện chữ': extText,
            'Sách nói': extAudio,
          },
        ),
      ], DateTime.now());
      // BOM để các app đọc file nhận đúng tiếng Việt.
      final out = await FilePicker.platform.saveFile(
        dialogTitle: 'Lưu danh sách truyện',
        fileName: 'Danh sach truyen Booknew.txt',
        bytes: Uint8List.fromList(utf8.encode('\uFEFF$content')),
      );
      messenger.showSnackBar(SnackBar(
          content: Text(out == null ? 'Đã hủy lưu.' : 'Đã lưu danh sách.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Không xuất được: $e')));
    }
  }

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
                    Icons.description_rounded,
                    'Xuất danh sách truyện (.txt)',
                    'Tên mọi sách, truyện, sách nói theo từng mục',
                    onTap: () => _exportTitles(context),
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
