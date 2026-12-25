import '../../../core/widgets/neo_controls.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../models/sync_models.dart';
import '../state/cloud_sync_controller.dart';

/// Complete Cloud Sync & Backup/Restore Screen ported from `SyncSettingsScreen.kt`.
class SyncSettingsScreen extends StatefulWidget {
  const SyncSettingsScreen({
    super.key,
    required this.controller,
  });

  final CloudSyncController controller;

  @override
  State<SyncSettingsScreen> createState() => _SyncSettingsScreenState();
}

class _SyncSettingsScreenState extends State<SyncSettingsScreen> {
  final TextEditingController _dropboxTokenCtrl = TextEditingController();
  final TextEditingController _webDavUrlCtrl = TextEditingController();
  final TextEditingController _webDavUserCtrl = TextEditingController();
  final TextEditingController _webDavPassCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _webDavUrlCtrl.text = widget.controller.webDavUrl;
    _webDavUserCtrl.text = widget.controller.webDavUsername;
    widget.controller.addListener(_onControllerEvent);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerEvent);
    _dropboxTokenCtrl.dispose();
    _webDavUrlCtrl.dispose();
    _webDavUserCtrl.dispose();
    _webDavPassCtrl.dispose();
    super.dispose();
  }

  void _onControllerEvent() {
    if (!mounted) return;
    final msg = widget.controller.statusMessage;
    if (msg != null) {
      widget.controller.clearStatusMessage();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(msg),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }

  void _showBackupExportDialog({required bool toCloud}) {
    final c = widget.controller;
    showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              toCloud
                  ? 'Đẩy bản sao lưu lên ${c.activeProvider.displayName}'
                  : 'Xuất bản sao lưu (.zip) ra máy',
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            const Text(
              'Bạn có muốn đính kèm thêm cấu hình giọng đọc Studio & giọng nhân bản trong tệp .zip không?',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 14),
            NeoPrimaryButton(
              text: 'Sao lưu Đầy đủ (Kèm dữ liệu Studio)',
              onTap: () {
                Navigator.of(ctx).pop();
                if (toCloud) {
                  c.exportBackupToCloud(includeStudioData: true);
                } else {
                  c.exportBackupToDevice(includeStudioData: true);
                }
              },
            ),
            const SizedBox(height: 8),
            NeoSurfacePillButton(
              text: 'Chỉ sao lưu Sách, Tiến độ & Cleanbook',
              onTap: () {
                Navigator.of(ctx).pop();
                if (toCloud) {
                  c.exportBackupToCloud(includeStudioData: false);
                } else {
                  c.exportBackupToDevice(includeStudioData: false);
                }
              },
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Hủy'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatExtShelf(int millis) {
    final dt = DateTime.fromMillisecondsSinceEpoch(millis);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return 'Lưu gần nhất: $hh:$mm • $dd/$mo/${dt.year}';
  }

  String _formatLastSync(int millis) {
    if (millis <= 0) return 'Chưa đồng bộ lần nào';
    final dt = DateTime.fromMillisecondsSinceEpoch(millis);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return 'Đồng bộ gần nhất: $hh:$mm • $dd/$mo/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final neo = context.neo;
        final cs = Theme.of(context).colorScheme;
        final connected = c.isActiveProviderConnected;

        return Scaffold(
          body: Stack(
            children: [
              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                      children: [
                        // 1. Header Bar
                        Row(
                          children: [
                            NeoCircleIconButton(
                              size: 38,
                              onTap: () => Navigator.of(context).pop(),
                              child: const Icon(Icons.arrow_back_ios_new_rounded,
                                  size: 15),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Đồng bộ đám mây',
                                    style: TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    '${CloudSyncController.rootFolderName} • ${CloudSyncController.progressFileName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(boxShadow: neoDrop(context),
                                color: connected
                                    ? BooknewColors.emeraldGreenSoft
                                    : neo.secondaryPaper,
                                borderRadius: BorderRadius.circular(999),
                                border:
                                    Border.all(color: neo.inkBorder, width: 1.2),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    connected
                                        ? Icons.cloud_done_rounded
                                        : Icons.cloud_queue_rounded,
                                    size: 14,
                                    color: connected
                                        ? BooknewColors.emeraldGreen
                                        : cs.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    connected
                                        ? c.activeProvider.displayName
                                        : 'Chưa kết nối',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                      color: connected
                                          ? BooknewColors.emeraldGreen
                                          : cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Busy Banner
                        if (c.isBusy) ...[
                          NeoCard(
                            backgroundColor: BooknewColors.cobaltBlueSoft,
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2.3),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    c.busyMessage,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: BooknewColors.neoInkLight,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        // 2. Provider Selector Pills
                        // Cả ba nằm gọn trên một dòng.
                        Row(
                          children: [
                            for (final p in CloudProviderType.values) ...[
                              if (p != CloudProviderType.values.first)
                                const SizedBox(width: 6),
                              Expanded(
                                child: ChoiceChip(
                                  showCheckmark: false,
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 2),
                                  labelPadding: EdgeInsets.zero,
                                  label: SizedBox(
                                    width: double.infinity,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        children: [
                                          Icon(
                                              switch (p) {
                                                CloudProviderType.googleDrive =>
                                                  Icons.add_to_drive_rounded,
                                                CloudProviderType.dropbox =>
                                                  Icons.inventory_2_rounded,
                                                CloudProviderType.webDav =>
                                                  Icons.dns_rounded,
                                              },
                                              size: 14),
                                          const SizedBox(width: 4),
                                          Text(p.displayName,
                                              style: const TextStyle(
                                                  fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                  ),
                                  selected: c.activeProvider == p,
                                  onSelected: (_) => c.selectProvider(p),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),

                        // 3. Unified Active Cloud Provider Card
                        _buildProviderCard(context, c, neo, cs),
                        const SizedBox(height: 14),

                        // 4. Backup & Restore (.zip) Card
                        NeoCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(boxShadow: neoDrop(context),
                                      color: BooknewColors.amberGoldSoft,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                          color: neo.inkBorder, width: 1.3),
                                    ),
                                    child: const Icon(
                                      Icons.folder_zip_rounded,
                                      size: 19,
                                      color: BooknewColors.neoInkLight,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Sao lưu & Khôi phục (.zip)',
                                          style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w900),
                                        ),
                                        Text(
                                          'Đóng gói tiến độ đọc, bộ sưu tập, quy tắc Cleanbook & Studio',
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: cs.onSurfaceVariant),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              NeoPrimaryButton(
                                text: 'Xuất sao lưu ra máy (.zip)',
                                enabled: !c.isBusy,
                                height: 42,
                                leadingIcon: const Icon(Icons.upload_rounded,
                                    size: 17, color: Colors.white),
                                onTap: () =>
                                    _showBackupExportDialog(toCloud: false),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: NeoSurfacePillButton(
                                      text: 'Đẩy lên Đám mây',
                                      enabled: !c.isBusy && connected,
                                      height: 40,
                                      leadingIcon: const Icon(
                                          Icons.cloud_upload_rounded,
                                          size: 16),
                                      onTap: () =>
                                          _showBackupExportDialog(toCloud: true),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: NeoSurfacePillButton(
                                      text: 'Khôi phục (.zip)',
                                      enabled: !c.isBusy,
                                      height: 40,
                                      leadingIcon: const Icon(
                                          Icons.download_rounded,
                                          size: 16),
                                      onTap: c.importBackupFromDevice,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Selective Sync Plan Dialog Overlay
              if (c.pendingSyncPlan != null)
                _SelectiveSyncOverlay(
                  items: c.pendingSyncPlan!,
                  providerName: c.activeProvider.displayName,
                  onToggle: c.toggleSyncPlanItem,
                  onConfirm: c.confirmSelectiveSync,
                  onDismiss: c.dismissSyncPlan,
                ),

              // Position Conflicts Resolution Overlay
              if (c.pendingConflicts.isNotEmpty)
                _ConflictResolutionOverlay(
                  conflicts: c.pendingConflicts,
                  onChoiceChanged: c.updateConflictChoice,
                  onConfirm: c.applyConflictResolutions,
                  onDismiss: c.dismissConflicts,
                ),

              // JSON Sync Report Dialog Overlay
              if (c.lastReport != null)
                _JsonReportOverlay(
                  report: c.lastReport!,
                  onDismiss: c.dismissReport,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProviderCard(
    BuildContext context,
    CloudSyncController c,
    NeoBrutalistTokens neo,
    ColorScheme cs,
  ) {
    final p = c.activeProvider;
    final connected = c.isActiveProviderConnected;

    return NeoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(boxShadow: neoDrop(context),
                  color: BooknewColors.cobaltBlueSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: neo.inkBorder, width: 1.3),
                ),
                child: const Icon(Icons.cloud_rounded,
                    size: 19, color: BooknewColors.cobaltBlue),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Đồng bộ ${p.displayName}',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      _formatLastSync(c.lastSyncAtMillis),
                      style: TextStyle(
                          fontSize: 11, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (p == CloudProviderType.googleDrive) ...[
            if (!c.isGoogleConnected) ...[
              NeoPrimaryButton(
                text: 'Đăng nhập bằng Google',
                enabled: !c.isBusy,
                height: 42,
                leadingIcon: const Icon(Icons.login_rounded,
                    size: 17, color: Colors.white),
                onTap: c.connectGoogleDrive,
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Tài khoản: ${c.googleAccountLabel}',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  TextButton(
                    onPressed: c.disconnectGoogleDrive,
                    child: const Text('Đăng xuất',
                        style: TextStyle(color: BooknewColors.coralRed)),
                  ),
                ],
              ),
            ],
          ] else if (p == CloudProviderType.dropbox) ...[
            if (!c.isDropboxConnected) ...[
              TextField(
                controller: _dropboxTokenCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Dropbox Access Token',
                  hintText: 'Chỉ lưu tạm trong RAM phiên làm việc',
                ),
              ),
              const SizedBox(height: 8),
              NeoPrimaryButton(
                text: 'Kết nối Dropbox',
                enabled: !c.isBusy,
                height: 42,
                onTap: () => c.connectDropbox(
                  accessToken: _dropboxTokenCtrl.text,
                  accountLabel: '',
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Tài khoản: ${c.dropboxAccountLabel}',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  TextButton(
                    onPressed: c.disconnectDropbox,
                    child: const Text('Ngắt kết nối',
                        style: TextStyle(color: BooknewColors.coralRed)),
                  ),
                ],
              ),
            ],
          ] else ...[
            if (!c.isWebDavConnected) ...[
              TextField(
                controller: _webDavUrlCtrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'URL máy chủ WebDAV (https://...)',
                  hintText: 'vd: https://dav.koofr.net/content/Booknew',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _webDavUserCtrl,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Tài khoản',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _webDavPassCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Mật khẩu ứng dụng',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              NeoPrimaryButton(
                text: 'Kiểm tra & Kết nối WebDAV',
                enabled: !c.isBusy,
                height: 42,
                onTap: () => c.connectWebDav(
                  url: _webDavUrlCtrl.text,
                  username: _webDavUserCtrl.text,
                  password: _webDavPassCtrl.text,
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'WebDAV: ${c.webDavUrl}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                  TextButton(
                    onPressed: c.disconnectWebDav,
                    child: const Text('Ngắt',
                        style: TextStyle(color: BooknewColors.coralRed)),
                  ),
                ],
              ),
            ],
          ],

          const Divider(height: 18),
          NeoTile(child: SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12),
            title: const Text('Tự động đồng bộ vị trí trang đọc',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            value: c.autoSyncPosition,
            onChanged: c.setAutoSyncPosition,
          )),
          const SizedBox(height: 6),
          NeoTile(child: SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12),
            title: const Text('Lưu thư viện mở rộng (tự động)',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            subtitle: Text(
                c.extShelfAtMillis > 0
                    ? _formatExtShelf(c.extShelfAtMillis)
                    : 'Tủ truyện và tiến độ đọc online, kèm danh sách kho',
                style: const TextStyle(fontSize: 11)),
            value: c.autoExtShelf,
            onChanged: c.setAutoExtShelf,
          )),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: NeoSurfacePillButton(
                  text: 'Lưu thư viện mở rộng',
                  enabled: !c.isBusy && connected,
                  height: 40,
                  onTap: () => c.saveExtShelfToCloud(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: NeoSurfacePillButton(
                  text: 'Khôi phục',
                  enabled: !c.isBusy && connected,
                  height: 40,
                  onTap: c.loadExtShelfFromCloud,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          NeoPrimaryButton(
            text: 'Đồng bộ file sách & dữ liệu',
            enabled: !c.isBusy && connected,
            height: 44,
            leadingIcon:
                const Icon(Icons.sync_rounded, size: 18, color: Colors.white),
            onTap: c.prepareSelectiveSyncPlan,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: NeoSurfacePillButton(
                  text: 'Lưu JSON lên Cloud',
                  enabled: !c.isBusy && connected,
                  height: 40,
                  onTap: () => c.saveProgressJsonToCloud(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: NeoSurfacePillButton(
                  text: 'Tải JSON từ Cloud',
                  enabled: !c.isBusy && connected,
                  height: 40,
                  onTap: c.loadProgressJsonFromCloud,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SelectiveSyncOverlay extends StatelessWidget {
  const _SelectiveSyncOverlay({
    required this.items,
    required this.providerName,
    required this.onToggle,
    required this.onConfirm,
    required this.onDismiss,
  });

  final List<SyncPlanItem> items;
  final String providerName;
  final ValueChanged<String> onToggle;
  final VoidCallback onConfirm;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final totalBytes = items
        .where((i) => i.selected)
        .fold<int>(0, (acc, i) => acc + i.sizeBytes);
    final selectedCount = items.where((i) => i.selected).length;

    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 520),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: NeoCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Chọn dữ liệu đồng bộ ($providerName)',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      'Đã chọn $selectedCount mục · Ước tính ${formatCloudBytes(totalBytes)}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (_, i) {
                          final it = items[i];
                          return NeoTile(child: CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 12),
                            value: it.selected,
                            onChanged: (_) => onToggle(it.id),
                            title: Text(it.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800)),
                            subtitle: Text(
                              '${it.subtitle} · ${formatCloudBytes(it.sizeBytes)}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ));
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: NeoSurfacePillButton(
                            text: 'Hủy',
                            height: 40,
                            onTap: onDismiss,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: NeoPrimaryButton(
                            text: 'Đồng bộ ($selectedCount)',
                            enabled: selectedCount > 0,
                            height: 40,
                            onTap: onConfirm,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConflictResolutionOverlay extends StatelessWidget {
  const _ConflictResolutionOverlay({
    required this.conflicts,
    required this.onChoiceChanged,
    required this.onConfirm,
    required this.onDismiss,
  });

  final List<ReadingPositionConflict> conflicts;
  final void Function(String bookId, ConflictResolutionChoice choice)
      onChoiceChanged;
  final VoidCallback onConfirm;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 500),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: NeoCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Xung đột vị trí đọc sách',
                      style:
                          TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: ListView.builder(
                        itemCount: conflicts.length,
                        itemBuilder: (_, i) {
                          final c = conflicts[i];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.bookTitle,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800)),
                                Text(
                                  'Máy: ${(c.localProgress * 100).round()}% · Cloud: ${(c.remoteProgress * 100).round()}%',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                Wrap(
                                  spacing: 4,
                                  children: ConflictResolutionChoice.values
                                      .map((ch) => ChoiceChip(
                                            label: Text(ch.label,
                                                style: const TextStyle(
                                                    fontSize: 10.5)),
                                            selected: c.choice == ch,
                                            onSelected: (_) =>
                                                onChoiceChanged(c.bookId, ch),
                                          ))
                                      .toList(),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: NeoSurfacePillButton(
                            text: 'Hủy',
                            height: 40,
                            onTap: onDismiss,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: NeoPrimaryButton(
                            text: 'Áp dụng',
                            height: 40,
                            onTap: onConfirm,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _JsonReportOverlay extends StatelessWidget {
  const _JsonReportOverlay({
    required this.report,
    required this.onDismiss,
  });

  final CloudSyncJsonReport report;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: NeoCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.check_circle_rounded,
                            color: BooknewColors.emeraldGreen),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            report.title,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(report.summary, style: const TextStyle(fontSize: 12.5)),
                    const SizedBox(height: 14),
                    NeoPrimaryButton(
                      text: 'Đóng',
                      height: 40,
                      onTap: onDismiss,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
