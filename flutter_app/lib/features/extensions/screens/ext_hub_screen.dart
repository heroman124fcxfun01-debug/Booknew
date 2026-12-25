import '../../../core/widgets/hanging_sign.dart';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/entrance_animations.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../library/models/library_models.dart';
import '../../library/state/library_controller.dart';
import '../../library/widgets/book_open_route.dart';
import '../../library/widgets/library_dialogs.dart';
import '../../library/widgets/library_view_modes.dart';
import 'ext_browse_screen.dart';
import '../widgets/ext_info_dialog.dart';
import '../widgets/ext_job_dialog.dart';
import '../widgets/ext_source_cover.dart';
import '../state/ext_store.dart';
import '../widgets/ext_widgets.dart';

/// "Thư viện mở rộng": nguồn đã cài, hai kho tiện ích và tủ truyện.
class ExtHubScreen extends StatefulWidget {
  const ExtHubScreen(
      {super.key,
      required this.library,
      this.embedded = false,
      this.modeSwitch});

  final LibraryController library;
  /// true: là một tab trên thanh dock (không nút quay lại, chừa chỗ cho dock).
  final bool embedded;

  /// Nút chuyển về thư viện sách, đặt bên phải dòng tiêu đề.
  final Widget? modeSwitch;

  @override
  State<ExtHubScreen> createState() => _ExtHubScreenState();
}

class _ExtHubScreenState extends State<ExtHubScreen> {
  final store = ExtStore.instance;
  // Mở lên mặc định ở Tủ truyện (2); thứ tự nút: Tủ truyện · Kho tiện ích · Nguồn của tôi.
  int _tab = 2;
  String _repo = '';
  /// Ô tìm kiếm trên đầu, lọc theo tab đang mở.
  final _search = TextEditingController();
  // Ô tìm kiếm chỉ nhận con trỏ khi người dùng chạm vào, không tự bật bàn phím
  // lúc vừa vào trang hay đổi mục.
  final _searchFocus = FocusNode(canRequestFocus: false);

  /// Lọc theo loại: '' cả hai, 'text' truyện chữ, 'comic' truyện tranh.
  String _kindFilter = '';

  // Bộ lọc tủ truyện.
  String _shelfKind = '';
  String _shelfSource = '';
  String _shelfAuthor = '';
  LibraryReadStatusFilter _status = LibraryReadStatusFilter.all;
  LibrarySortOption _sort = LibrarySortOption.recent;
  String? _repoError;
  final Set<String> _busy = {};

  @override
  void dispose() {
    _searchFocus.dispose();
    _search.dispose();
    super.dispose();
  }

  String get _query => normalizeVietnameseQuery(_search.text);

  bool _matches(String text) =>
      _query.isEmpty || normalizeVietnameseQuery(text).contains(_query);

  void _switchTab(int tab) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _tab = tab;
      _search.clear();
    });
    if (tab == 1) _openRepo();
  }

  /// Mở kho đang chọn; nếu kho đó đã bị xóa thì chuyển sang kho đầu tiên.
  void _openRepo() {
    if (!store.repos.any((r) => r.key == _repo)) {
      _repo = store.repos.isEmpty ? '' : store.repos.first.key;
    }
    if (_repo.isEmpty) {
      setState(() => _repoError = null);
      return;
    }
    _loadRepo(_repo);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => FocusManager.instance.primaryFocus?.unfocus());
    _searchFocus.addListener(() {
      if (!_searchFocus.hasFocus) _searchFocus.canRequestFocus = false;
    });
    store.load().then((_) {
      if (mounted && store.installed.isEmpty) _openStore();
    });
  }

  void _openStore() => _switchTab(1);

  Future<void> _checkSources() async {
    if (store.checking) {
      store.stopCheck();
      return;
    }
    if (store.installed.isEmpty) {
      extToast(context, 'Chưa cài nguồn nào để quét.');
      return;
    }
    if (_tab != 0) _switchTab(0);
    final online = await store.checkSources();
    if (!mounted) return;
    if (!online) {
      extToast(context, 'Mất mạng, chưa quét xong.');
      return;
    }
    final bad = store.installed.where((e) => store.broken.containsKey(e.id));
    extToast(
        context,
        bad.isEmpty
            ? 'Đã quét ${store.checkDone} nguồn, không thấy lỗi.'
            : 'Đã quét ${store.checkDone} nguồn, ${bad.length} nguồn đang lỗi.');
  }

  /// Hộp dán link kho: xong thì mở luôn danh sách nguồn của kho đó.
  Future<void> _addRepoDialog() async {
    final nameCtl = TextEditingController();
    final urlCtl = TextEditingController();
    var busy = false;
    String? error;
    final added = await showNeoFloatingDialog<ExtRepo>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
        Future<void> submit() async {
          if (busy) return;
          refresh(() {
            busy = true;
            error = null;
          });
          try {
            final repo = await store.addRepo(urlCtl.text, name: nameCtl.text);
            if (ctx.mounted) Navigator.of(ctx).pop(repo);
          } catch (e) {
            refresh(() {
              busy = false;
              error = e is ExtError ? e.message : 'Không thêm được: $e';
            });
          }
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(
              18, 18, 18, 18 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Thêm nguồn từ link',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              TextField(
                controller: urlCtl,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(
                    labelText: 'Link kho (GitHub hoặc plugin.json)'),
                onSubmitted: (_) => submit(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nameCtl,
                decoration: const InputDecoration(
                    labelText: 'Tên gọi (không bắt buộc), ví dụ datbi'),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!,
                    style: const TextStyle(
                        color: Color(0xFFD32F2F), fontSize: 12.5)),
              ],
              const SizedBox(height: 14),
              busy
                  ? const Center(
                      child: SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(strokeWidth: 2.5)))
                  : NeoBlockButton(text: 'Thêm', onTap: submit),
            ],
          ),
        );
      }),
    );
    nameCtl.dispose();
    urlCtl.dispose();
    if (added == null || !mounted) return;
    setState(() => _repo = added.key);
    _switchTab(1);
    extToast(context, 'Đã thêm ${added.name}. Bấm Tải ở nguồn bạn muốn.');
  }

  /// Danh sách kho đã thêm; xóa kho thì cả danh sách của kho đó biến mất.
  Future<void> _manageRepos() async {
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
        return Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Nguồn',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              const Text(
                  'Xóa kho chỉ gỡ danh sách của kho đó. Nguồn đã cài vẫn giữ nguyên.',
                  style: TextStyle(fontSize: 11.5)),
              const SizedBox(height: 8),
              if (store.repos.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: Text('Chưa có kho nào.')),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.45),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final r in List.of(store.repos))
                        Material(
                          color: Colors.transparent,
                          child: ListTile(
                            contentPadding: const EdgeInsets.only(left: 4),
                            title: Text(r.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w800)),
                            subtitle: Text(r.url,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11)),
                            trailing: IconButton(
                              tooltip: 'Xóa kho',
                              icon: const Icon(Icons.delete_outline_rounded,
                                  color: Color(0xFFD32F2F)),
                              onPressed: () async {
                                await store.removeRepo(r.key);
                                if (_repo == r.key && mounted) {
                                  setState(() => _repo = '');
                                  if (_tab == 1) _openRepo();
                                }
                                refresh(() {});
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      }),
    );
  }

  Future<void> _importMacro() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.any);
    final file = picked?.files.single;
    final path = file?.path;
    if (file == null || path == null || !mounted) return;
    if (!file.name.toLowerCase().endsWith('.zip') ||
        file.size > 10 * 1024 * 1024) {
      extToast(context, 'Hãy chọn tệp .zip của tiện ích (dưới 10 MB).');
      return;
    }
    try {
      final info = await store.importLocal(await File(path).readAsBytes());
      if (!mounted) return;
      _switchTab(0);
      extToast(context, 'Đã cài ${info.name}');
    } catch (e) {
      if (mounted) {
        extToast(context, e is ExtError ? e : 'Không nhập được tệp này: $e');
      }
    }
  }

  Widget _redMark(String reason) => IconButton(
        tooltip: reason,
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.error_rounded, color: Color(0xFFD32F2F), size: 22),
        onPressed: () => extToast(context, reason),
      );

  Widget _checkBar() => Padding(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 8),
        child: Row(
          children: [
            const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                store.checkStopping
                    ? 'Đang dừng…'
                    : 'Đang quét ${store.checkDone + 1}/${store.checkTotal}: ${store.checkName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            TextButton(onPressed: store.stopCheck, child: const Text('Dừng')),
          ],
        ),
      );

  Future<void> _loadRepo(String key, {bool force = false}) async {
    setState(() {
      _repo = key;
      _repoError = null;
    });
    try {
      await store.loadRepo(key, force: force);
    } catch (e) {
      if (mounted) setState(() => _repoError = 'Không tải được danh sách: $e');
    }
  }

  Future<void> _install(ExtInfo info) async {
    setState(() => _busy.add(info.id));
    try {
      await store.install(info);
      if (mounted) extToast(context, 'Đã cài ${info.name}');
    } catch (e) {
      if (mounted) extToast(context, e);
    }
    if (mounted) setState(() => _busy.remove(info.id));
  }

  void _open(ExtInfo ext) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ExtBrowseScreen(ext: ext, library: widget.library)));

  void _manage(ExtInfo ext) {
    final inputs = [
      for (final e in ext.config.entries)
        if (e.value is Map && (e.value as Map)['mode'] == 'input') e,
    ];
    final fields = {
      for (final e in inputs)
        e.key: TextEditingController(
            text: ext.userConfig[e.key] ?? '${(e.value as Map)['default'] ?? ''}'),
    };
    showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ExtImage(ext.icon, width: 46, height: 46, radius: 12),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(ext.name,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Bảng thông tin nguồn; thêm mục mới thì thêm dòng ở [_details].
            for (final (label, value) in _details(ext))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 88,
                      child: Text(label,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      child: SelectableText(value,
                          style: const TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            StatefulBuilder(builder: (_, refresh) {
              Widget option(String label, String key, int current,
                  List<int> values, String Function(int) show) {
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(label,
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w800)),
                      ),
                      NeoDropdown<int>(
                        values: ({...values, current}.toList()..sort()),
                        selected: current,
                        labelOf: show,
                        title: label,
                        onChanged: (v) async {
                          ext.userConfig[key] = '$v';
                          refresh(() {});
                          await store.saveConfig(ext);
                        },
                      ),
                    ],
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  option('Kết nối song song', '_threads', ext.threads,
                      const [1, 2, 3, 4, 5, 6, 8, 10], (v) => '$v luồng'),
                  option('Giãn cách kết nối', '_delay', ext.delayMs,
                      const [0, 10, 50, 100, 300, 500, 1000, 2000], (v) => '${v}ms'),
                  const SizedBox(height: 6),
                  const Text(
                    'Tải nhiều luồng hoặc giãn cách quá ngắn có thể bị trang chặn.',
                    style: TextStyle(fontSize: 11),
                  ),
                ],
              );
            }),
            for (final e in inputs) ...[
              const SizedBox(height: 10),
              TextField(
                controller: fields[e.key],
                decoration: InputDecoration(labelText: '${(e.value as Map)['title'] ?? e.key}'),
              ),
            ],
            const SizedBox(height: 14),
            if (inputs.isNotEmpty) ...[
              NeoBlockButton(
                text: 'Lưu cài đặt',
                onTap: () async {
                  for (final f in fields.entries) {
                    ext.userConfig[f.key] = f.value.text.trim();
                  }
                  await store.saveConfig(ext);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
              ),
              const SizedBox(height: 10),
            ],
            NeoBlockButton(
              text: 'Đổi ảnh bìa',
              icon: Icons.image_outlined,
              onTap: () {
                Navigator.of(ctx).pop();
                _pickSourceCover(ext);
              },
            ),
            const SizedBox(height: 10),
            NeoBlockButton(
              text: 'Gỡ tiện ích',
              icon: Icons.delete_outline_rounded,
              onTap: () async {
                // Hỏi lại một lần để khỏi lỡ tay gỡ mất.
                final ok = await showDialog<bool>(
                  context: ctx,
                  builder: (d) => AlertDialog(
                    title: const Text('Gỡ tiện ích?'),
                    content: Text('Gỡ "${ext.name}" khỏi danh sách nguồn?'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(d, false),
                          child: const Text('Hủy')),
                      TextButton(
                          onPressed: () => Navigator.pop(d, true),
                          child: const Text('Gỡ',
                              style: TextStyle(color: Color(0xFFD32F2F)))),
                    ],
                  ),
                );
                if (ok != true || !ctx.mounted) return;
                Navigator.of(ctx).pop();
                await store.uninstall(ext);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Thông tin hiện trong bảng của một nguồn.
  List<(String, String)> _details(ExtInfo ext) {
    var origin = 'Tự nhập từ máy';
    for (final r in store.repos) {
      if (ext.id.startsWith('${r.key}_')) origin = r.name;
    }
    return [
      ('Trang nguồn', ext.source),
      ('Loại', ext.isAudio ? 'Sách nói' : (ext.isComic ? 'Truyện tranh' : 'Truyện chữ')),
      if (ext.author.isNotEmpty) ('Tác giả', ext.author),
      ('Phiên bản', '${ext.version}'),
      if (ext.locale.isNotEmpty) ('Ngôn ngữ', ext.locale),
      ('Kho', origin),
      if (ext.nsfw) ('Độ tuổi', '18+'),
      ('Tình trạng', store.broken[ext.id] ?? 'Chưa phát hiện lỗi'),
    ];
  }

  bool _ofKind(ExtInfo? e) {
    if (_kindFilter.isEmpty) return true;
    final kind = e == null
        ? 'text'
        : (e.isAudio ? 'audio' : (e.isComic ? 'comic' : 'text'));
    return kind == _kindFilter;
  }

  /// Hàng lọc ở "Nguồn đã cài": nút đổi kiểu xem đứng bên trái.
  Widget _installedHeader() => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            message: store.sourceGrid ? 'Xem dạng danh sách' : 'Xem dạng lưới bìa',
            child: NeoCircleIconButton(
              size: 34,
              onTap: () => store.setSourceGrid(!store.sourceGrid),
              child: Icon(
                  store.sourceGrid
                      ? Icons.view_list_rounded
                      : Icons.grid_view_rounded,
                  size: 18),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: _kindRow()),
        ],
      );

  Widget _sourceGrid(List<ExtInfo> list) => GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 130,
          childAspectRatio: 0.6,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        itemCount: list.length,
        itemBuilder: (_, index) {
          final e = list[index];
          final problem = store.broken[e.id];
          return GestureDetector(
            onTap: () => _open(e),
            onLongPress: () => _manage(e),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ExtSourceCover(e),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: NeoCircleIconButton(
                          size: 28,
                          onTap: () => _manage(e),
                          child: const Icon(Icons.more_vert_rounded, size: 16),
                        ),
                      ),
                      if (store.pinned.contains(e.id))
                        const Positioned(
                          top: 6,
                          left: 6,
                          child: Icon(Icons.push_pin_rounded,
                              size: 18, color: Color(0xFFD32F2F)),
                        ),
                      if (problem != null)
                        Positioned(left: 0, bottom: 0, child: _redMark(problem)),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(e.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w800)),
              ],
            ),
          );
        },
      );

  /// Chọn bìa cho nguồn: 10 mẫu có sẵn hoặc ảnh trong máy.
  Future<void> _pickSourceCover(ExtInfo ext) async {
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Đổi ảnh bìa nguồn',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (_, box) {
              final width = (box.maxWidth - 24) / 4;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < kSourceCoverPresets.length; i++)
                    GestureDetector(
                      onTap: () {
                        store.setSourceCover(ext.id, 'preset:$i');
                        Navigator.of(ctx).pop();
                      },
                      child: Container(
                        width: width,
                        height: width * 1.45,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              width: 2,
                              color: store.sourceCovers[ext.id] == 'preset:$i'
                                  ? BooknewColors.cobaltBlue
                                  : Colors.transparent),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: SourcePresetCover(index: i, ext: ext),
                        ),
                      ),
                    ),
                ],
              );
            }),
            const SizedBox(height: 14),
            NeoBlockButton(
              text: 'Nhập ảnh từ máy',
              icon: Icons.add_photo_alternate_outlined,
              onTap: () async {
                try {
                  final picked =
                      await FilePicker.platform.pickFiles(type: FileType.image);
                  final path = picked?.files.single.path;
                  if (path == null) return;
                  await store.importSourceCover(ext.id, path);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                } catch (e) {
                  if (mounted) extToast(context, 'Không lấy được ảnh: $e');
                }
              },
            ),
            const SizedBox(height: 8),
            NeoBlockButton(
              text: 'Dùng bìa mặc định',
              onTap: () {
                store.setSourceCover(ext.id, null);
                Navigator.of(ctx).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _kindRow() => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        // Luôn một dòng: hẹp quá thì thu nhỏ vừa khít, không xuống dòng.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (kind, label) in const [
                ('', 'Tất cả'),
                ('text', 'Truyện chữ'),
                ('comic', 'Truyện tranh'),
                ('audio', 'Sách nói'),
              ]) ...[
                ExtPill(
                    label: label,
                    selected: _kindFilter == kind,
                    onTap: () => setState(() => _kindFilter = kind)),
                if (kind != 'audio') const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      );

  Widget _card({required Widget leading, required String title, required String subtitle,
      required Widget trailing, Widget? badge, String? problem,
      VoidCallback? onTap, VoidCallback? onLongPress}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: neoRaised(context, radius: 16),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (badge != null) ...[badge, const SizedBox(width: 6)],
                        Expanded(
                          child: Text(subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11)),
                        ),
                      ],
                    ),
                    if (problem != null) ...[
                      const SizedBox(height: 3),
                      Text(problem,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11, color: Color(0xFFD32F2F))),
                    ],
                  ],
                ),
              ),
              if (problem != null) _redMark(problem),
              trailing,
            ],
          ),
        ),
      ),
    );
  }

  String _meta(ExtInfo e, List<String> rest) => [
        if (e.type == 'chinese_novel') 'Tiếng Trung',
        if (e.nsfw) '18+',
        ...rest,
      ].join(' · ');

  List<Widget> _installedList() {
    if (store.installed.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('Chưa cài nguồn nào.', textAlign: TextAlign.center),
        ),
        NeoBlockButton(text: 'Mở kho tiện ích', icon: Icons.extension_rounded, onTap: _openStore),
      ];
    }
    final list = [
      for (final e in store.ordered)
        if (_ofKind(e) && _matches('${e.name} ${e.source}')) e,
    ];
    return [
      _installedHeader(),
      if (list.isEmpty)
        const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Không tìm thấy nguồn.', textAlign: TextAlign.center)),
      if (store.sourceGrid && list.isNotEmpty) _sourceGrid(list),
      for (final e in store.sourceGrid ? const <ExtInfo>[] : list)
        _card(
          leading: store.sourceCovers.containsKey(e.id)
              ? ExtSourceCover(e, width: 46, height: 62, radius: 8)
              : ExtImage(e.icon, width: 46, height: 46, radius: 12),
          title: e.name,
          badge: ExtKindBadge(e.isComic, audio: e.isAudio),
          subtitle: _meta(e, [Uri.tryParse(e.source)?.host ?? e.source]),
          problem: store.broken[e.id],
          onTap: () => _open(e),
          onLongPress: () => _manage(e),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: store.pinned.contains(e.id) ? 'Bỏ ghim' : 'Ghim lên đầu',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  store.pinned.contains(e.id)
                      ? Icons.push_pin_rounded
                      : Icons.push_pin_outlined,
                  size: 20,
                  color: store.pinned.contains(e.id) ? const Color(0xFFD32F2F) : null,
                ),
                onPressed: () => store.togglePin(e.id),
              ),
              IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.more_vert_rounded),
                  onPressed: () => _manage(e)),
            ],
          ),
        ),
    ];
  }

  List<Widget> _storeList() {
    if (store.repos.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: Text(
                'Kho đang trống. Hãy tìm nguồn được chia sẻ hoặc tự tạo macro '
                'của riêng bạn.\n\nCó link kho rồi thì vào Tổng nguồn → '
                'Thêm nguồn từ link để dán vào.',
                textAlign: TextAlign.center),
          ),
        ),
      ];
    }
    final items = store.repoItems[_repo];
    return [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final r in store.repos)
            ExtPill(label: r.name, selected: r.key == _repo, onTap: () => _loadRepo(r.key)),
        ],
      ),
      const SizedBox(height: 10),
      _kindRow(),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text('Hiện nguồn 18+'),
        value: store.showAdult,
        onChanged: (v) {
          store.showAdult = v;
          store.saveShelf();
        },
      ),
      if (_repoError != null) ...[
        Text(_repoError!),
        const SizedBox(height: 8),
        NeoBlockButton(text: 'Thử lại', onTap: () => _loadRepo(_repo, force: true)),
      ] else if (items == null)
        const Center(child: Padding(padding: EdgeInsets.all(30), child: CircularProgressIndicator()))
      else
        for (final e in items)
          if ((store.showAdult || !e.nsfw) && _ofKind(e) && _matches(e.name))
            _card(
              leading: ExtImage(e.icon, width: 46, height: 46, radius: 12),
              title: e.name,
              badge: ExtKindBadge(e.isComic, audio: e.isAudio),
              subtitle: _meta(e, [e.author, 'bản ${e.version}']),
              problem: store.broken[e.id],
              trailing: _storeButton(e),
            ),
    ];
  }

  Widget _storeButton(ExtInfo e) {
    if (_busy.contains(e.id)) {
      return const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5));
    }
    final have = store.byId(e.id);
    final label = have == null ? 'Tải' : have.version < e.version ? 'Cập nhật' : 'Mở';
    return SizedBox(
      width: 92,
      child: NeoBlockButton(
        text: label,
        height: 36,
        onTap: () => label == 'Mở' ? _open(have!) : _install(e),
      ),
    );
  }

  // ------------------------------------------------------------- tủ truyện

  /// Tên nhóm để lọc: mọi truyện mất link gom vào "Nguồn hết hạn".
  String _sourceName(ExtItem i) =>
      store.isExpired(i) ? kExpiredSource : store.extOf(i)!.name;

  /// Đổi truyện online thành "sách" để dùng chung 5 kiểu xem của Thư viện.
  LibraryBook _asBook(ExtItem i) => LibraryBook(
        id: i.key,
        title: i.title,
        author: i.author.isEmpty ? 'Chưa rõ tác giả' : i.author,
        sourceType: store.extOf(i)?.isAudio == true
            ? 'NÓI'
            : (store.extOf(i)?.isComic == true ? 'TRANH' : 'CHỮ'),
        genre: store.isExpired(i) ? kExpiredSource : _sourceName(i),
        coverPath: store.coverFile(i),
        chapterCount: i.chapterCount,
        addedAtMillis: i.addedAt,
        lastOpenedAtMillis: i.openedAt,
        lastChapterIndex: i.chapterIndex,
        readingStatus: i.openedAt > 0 &&
                i.chapterCount > 0 &&
                i.chapterIndex + 1 >= i.chapterCount
            ? BookReadingStatus.completed
            : BookReadingStatus.reading,
      );

  List<ExtItem> get _saved => [
        for (final i in store.shelf.values)
          if (i.favorite || i.online) i,
      ];

  List<LibraryBook> _shelfBooks() {
    final books = <LibraryBook>[];
    for (final i in _saved) {
      if (_shelfKind == 'online' && !i.online) continue;
      if (_shelfKind == 'favorite' && !i.favorite) continue;
      if (!_ofKind(store.extOf(i))) continue;
      if (_shelfSource.isNotEmpty && _sourceName(i) != _shelfSource) continue;
      if (_shelfAuthor.isNotEmpty && i.author != _shelfAuthor) continue;
      if (!_matches('${i.title} ${i.author} ${_sourceName(i)}')) continue;
      final b = _asBook(i);
      final pct = b.progressPercent;
      final keep = switch (_status) {
        LibraryReadStatusFilter.all => true,
        LibraryReadStatusFilter.reading => pct > 0 && pct < 100,
        LibraryReadStatusFilter.unread => pct == 0,
        LibraryReadStatusFilter.completed => pct >= 100,
      };
      if (keep) books.add(b);
    }
    int byText(String a, String b) =>
        normalizeVietnameseQuery(a).compareTo(normalizeVietnameseQuery(b));
    books.sort((a, b) => switch (_sort) {
          LibrarySortOption.recent =>
            a.lastOpenedAtMillis != b.lastOpenedAtMillis
                ? b.lastOpenedAtMillis.compareTo(a.lastOpenedAtMillis)
                : b.addedAtMillis.compareTo(a.addedAtMillis),
          LibrarySortOption.newest => b.addedAtMillis.compareTo(a.addedAtMillis),
          LibrarySortOption.titleAz => byText(a.title, b.title),
          LibrarySortOption.authorAz => byText(a.author, b.author),
          LibrarySortOption.progressDesc =>
            b.progressPercent.compareTo(a.progressPercent),
        });
    return books;
  }

  void _openStory(ExtItem i) {
    final ext = store.extOf(i);
    if (ext == null || store.isExpired(i)) {
      _lostLinkDialog(i, ext);
      return;
    }
    _openDetail(ext, i);
  }

  void _openDetail(ExtInfo ext, ExtItem i) {
    Navigator.of(context).push(BookOpenRoute<void>(
        cover: (w, h) => ExtImage(i.cover, referer: ext.source),
        builder: (_) => ExtDetailScreen(ext: ext, item: i, library: widget.library)));
  }

  /// Truyện mất link: báo lỗi nhưng vẫn cho biết đã đọc tới đâu.
  Future<void> _lostLinkDialog(ExtItem i, ExtInfo? ext) {
    final read = i.openedAt == 0 && i.chapterIndex == 0
        ? 'Bạn chưa đọc truyện này.'
        : 'Bạn đã đọc tới chương ${i.chapterIndex + 1}'
            '${i.chapterCount > 0 ? '/${i.chapterCount}' : ''}.';
    final why = ext == null
        ? 'Nguồn của truyện này đã bị gỡ hoặc chưa cài lại.'
        : store.broken[ext.id] ?? 'Trang truyện đang lỗi hoặc đã chặn link.';
    return showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Mất link truyện',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text(i.title,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(read, style: const TextStyle(fontSize: 13.5)),
            const SizedBox(height: 6),
            Text(why, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 14),
            if (ext != null) ...[
              NeoBlockButton(
                text: 'Vẫn thử mở',
                onTap: () {
                  Navigator.of(ctx).pop();
                  _openDetail(ext, i);
                },
              ),
              const SizedBox(height: 8),
            ],
            NeoBlockButton(text: 'Đóng', onTap: () => Navigator.of(ctx).pop()),
          ],
        ),
      ),
    );
  }

  /// Tự đặt tên truyện trong tủ; để trống thì trả về tên gốc của trang.
  Future<void> _renameStory(ExtItem i) async {
    final ctl = TextEditingController(text: i.title);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đổi tên'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Tên truyện'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctl.text),
              child: const Text('Lưu')),
        ],
      ),
    );
    if (name == null) return;
    setState(() {
      final t = name.trim();
      if (t.isEmpty) {
        i.titleLocked = false;
      } else {
        i.title = t;
        i.titleLocked = true;
      }
    });
    await store.saveShelf();
  }

  List<NeoMenuItem> _storyMenu(ExtItem i) {
    final ext = store.extOf(i);
    return [
      NeoMenuItem('Mở truyện', Icons.menu_book_rounded, () => _openStory(i)),
      NeoMenuItem('Đổi tên', Icons.edit_rounded, () => _renameStory(i)),
      NeoMenuItem(i.favorite ? 'Bỏ yêu thích' : 'Yêu thích',
          i.favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded, () {
        i.favorite = !i.favorite;
        store.saveShelf();
      }),
      NeoMenuItem(i.online ? 'Bỏ lưu đọc online' : 'Lưu đọc online',
          i.online ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined, () {
        i.online = !i.online;
        store.saveShelf();
      }),
      if (ext != null)
        NeoMenuItem('Tải truyện', Icons.download_rounded, () {
          try {
            store.startScan(ext, i, widget.library);
            showExtJobDialog(context, widget.library);
          } catch (e) {
            extToast(context, e);
          }
        }),
      NeoMenuItem('Xóa khỏi tủ truyện', Icons.delete_outline_rounded, () {
        i.favorite = false;
        i.online = false;
        store.shelf.remove(i.key);
        store.saveShelf();
      }),
    ];
  }

  void _openShelfFilter() => showLibrarySortFilterSheet(
        context: context,
        statusFilter: _status,
        sortOption: _sort,
        viewMode: store.shelfView,
        onStatusChanged: (v) => setState(() => _status = v),
        onSortChanged: (v) => setState(() => _sort = v),
        onViewModeChanged: (v) {
          // Phải dựng lại trang, nếu không chế độ mới không hiện và trông như
          // bị nhảy về chế độ cũ.
          setState(() => store.shelfView = v);
          store.saveShelf();
        },
        gridColumns: libraryGridColumns.value,
        onGridColumnsChanged: widget.library.setGridColumns,
      );

  void _pickShelfSource() {
    final names = {
      ..._saved.map(_sourceName).where((v) => v.isNotEmpty && v != kExpiredSource),
    }.toList()
      ..sort();
    final all = ['', ...names, if (_saved.any(store.isExpired)) kExpiredSource];
    showNeoMenu(context, [
      for (final v in all)
        NeoMenuItem(
          v.isEmpty ? 'Mọi nguồn' : v,
          v == _shelfSource ? Icons.check_circle_rounded : Icons.dns_rounded,
          () => setState(() => _shelfSource = v),
          color: v == _shelfSource ? BooknewColors.cobaltBlue : null,
          tintText: v == _shelfSource,
        ),
    ]);
  }

  void _pickShelfKind() {
    final current = _kindFilter.isNotEmpty ? _kindFilter : _shelfKind;
    showNeoMenu(context, [
      for (final (v, label, icon) in const [
        ('', 'Tất cả', Icons.apps_rounded),
        ('online', 'Đọc online', Icons.public_rounded),
        ('favorite', 'Yêu thích', Icons.favorite_rounded),
        ('text', 'Truyện chữ', Icons.menu_book_rounded),
        ('comic', 'Truyện tranh', Icons.photo_library_rounded),
        ('audio', 'Sách nói', Icons.headphones_rounded),
      ])
        NeoMenuItem(
          label,
          v == current ? Icons.check_circle_rounded : icon,
          () => setState(() {
            _shelfKind = (v == 'online' || v == 'favorite') ? v : '';
            _kindFilter =
                (v == 'text' || v == 'comic' || v == 'audio') ? v : '';
          }),
          color: v == current ? BooknewColors.cobaltBlue : null,
          tintText: v == current,
        ),
    ]);
  }

  Widget _shelfView() {
    final books = _shelfBooks();
    List<String> options(Iterable<String> values) =>
        ['', ...(values.where((v) => v.isNotEmpty).toSet().toList()..sort())];
    // "Nguồn hết hạn" luôn đứng cuối danh sách nguồn.
    final sources = [
      ...options(_saved.map(_sourceName).where((v) => v != kExpiredSource)),
      if (_saved.any(store.isExpired)) kExpiredSource,
    ];
    final authors = options(_saved.map((i) => i.author));
    // Giá trị đang lọc có thể vừa biến mất khỏi tủ.
    if (!sources.contains(_shelfSource)) _shelfSource = '';
    if (!authors.contains(_shelfAuthor)) _shelfAuthor = '';
    final filtering =
        _status != LibraryReadStatusFilter.all || _sort != LibrarySortOption.recent;

    ExtItem item(String key) => store.shelf[key]!;
    void nothing(Object _) {}
    final callbacks = LibraryBookCallbacks(
      onOpenBook: (b) => _openStory(item(b.id)),
      onToggleSelect: nothing,
      onEditBook: nothing,
      onPreTranslateBook: nothing,
      onCleanBook: nothing,
      onAddToCollection: nothing,
      onExportBook: nothing,
      onDeleteBook: nothing,
      menuItems: (b) => _storyMenu(item(b.id)),
    );

    return Padding(
      // Các chế độ hiển thị tự chừa chỗ cho thanh dock, không chừa thêm lần nữa
      // (trước đây trừ hai lần nên bìa ở tủ 3D và thẻ bài nhỏ hơn trong Thư viện).
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: books.isEmpty
                ? const Center(child: Text('Chưa có truyện nào.'))
                : BodyEntrance(
                    key: ValueKey(
                        '$_shelfKind|$_shelfSource|$_shelfAuthor|${store.shelfView}'),
                    burst: _shelfSource.isNotEmpty || _shelfAuthor.isNotEmpty,
                    child: LibraryBooksDisplaySwitch(
                      viewMode: store.shelfView,
                      books: books,
                      isMultiSelectMode: false,
                      selectedBookIds: const {},
                      callbacks: callbacks,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _capsuleDivider(BuildContext context) => Container(
        width: 1.2,
        height: 16,
        color: context.neo.inkBorder.withValues(alpha: 0.35),
      );

  /// Tab 4: các việc quản lý nguồn gom một chỗ (trước nằm trong nút bánh răng).
  Widget _manageView() {
    var cardIndex = 0;
    Widget card(IconData icon, String label, String hint, VoidCallback onTap) =>
        StaggerIn(
          index: cardIndex++,
          child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: neoRaised(context, radius: 18),
              child: Row(
                children: [
                  Icon(icon, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label,
                            style: const TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(hint,
                            style: TextStyle(
                                fontSize: 11.5,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
          ),
        );
    return ListView(
      padding: EdgeInsets.only(top: 4, bottom: widget.embedded ? 114 : 24),
      children: [
        card(
            Icons.health_and_safety_outlined,
            store.checking ? 'Dừng kiểm tra' : 'Kiểm tra nguồn',
            'Quét các nguồn đã cài, đánh dấu đỏ nguồn lỗi',
            _checkSources),
        card(Icons.file_upload_outlined, 'Nhập macro',
            'Cài tiện ích tự làm từ tệp .zip', _importMacro),
        card(
            Icons.add_link_rounded,
            'Thêm nguồn từ link',
            'Dán link kho, nguồn hiện ra rồi bấm tải mục nào cũng được',
            _addRepoDialog),
        card(
            Icons.folder_special_outlined,
            'Quản lý kho đã thêm',
            'Xem các kho đã thêm, bấm xóa để gỡ cả kho khỏi danh sách',
            _manageRepos),
      ],
    );
  }

  /// Ô tìm kiếm dạng viên thuốc, y như Library.
  /// Nút chỉ dành cho Tủ truyện: mục khác thì làm mờ nhẹ, không bấm được.
  Widget _shelfOnly(Widget child) => AnimatedOpacity(
        opacity: _tab == 2 ? 1 : 0.35,
        duration: const Duration(milliseconds: 150),
        child: IgnorePointer(ignoring: _tab != 2, child: child),
      );

  Widget _searchRow(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        // Kho và Tổng nguồn: hai icon riêng nằm ngang, trước ô tìm kiếm.
        Tooltip(
          message: 'Kho',
          child: NeoCircleIconButton(
            size: 37,
            highlighted: _tab == 1,
            onTap: () => _switchTab(1),
            child: const Icon(Icons.storefront_rounded, size: 18),
          ),
        ),
        const SizedBox(width: 6),
        Tooltip(
          message: 'Tổng nguồn',
          child: NeoCircleIconButton(
            size: 37,
            highlighted: _tab == 3,
            onTap: () => _switchTab(3),
            child: const Icon(Icons.hub_rounded, size: 18),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: neoCapsuleDecoration(context, shadow: 2.5, border: 1.5),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 7),
                Expanded(
                  child: Listener(
                    onPointerDown: (_) {
                      _searchFocus.canRequestFocus = true;
                      _searchFocus.requestFocus();
                    },
                    child: TextField(
                    focusNode: _searchFocus,
                    autofocus: false,
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      hintText: const [
                        'Tìm nguồn đã cài…',
                        'Tìm tiện ích trong kho…',
                        'Tìm truyện trong tủ…',
                        'Tìm trong quản lý nguồn…',
                      ][_tab],
                      hintStyle:
                          TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    ),
                  ),
                ),
                if (_search.text.isNotEmpty)
                  GestureDetector(
                    onTap: () => setState(_search.clear),
                    child: Icon(Icons.cancel_rounded,
                        size: 16, color: cs.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Chỉ dùng được ở Tủ truyện; mục khác thì mờ đi và không bấm được.
        _shelfOnly(
          NeoCircleIconButton(
            highlighted: _tab == 2 &&
                (_status != LibraryReadStatusFilter.all ||
                    _sort != LibrarySortOption.recent),
            onTap: _openShelfFilter,
            child: const Icon(Icons.tune_rounded, size: 18),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Nằm trên thanh dock thì để trong suốt cho thấy nền chung như Library.
    return Scaffold(
      backgroundColor:
          widget.embedded ? Colors.transparent : context.neo.solidSecondary,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: AnimatedBuilder(
                animation: store,
                builder: (context, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (!widget.embedded) ...[
                          NeoCircleIconButton(
                            size: 34,
                            onTap: () => Navigator.of(context).pop(),
                            child: const Icon(
                                Icons.arrow_back_ios_new_rounded,
                                size: 15),
                          ),
                          const SizedBox(width: 8),
                        ],
                        HangingSign(
                          text: 'Kho mở rộng',
                          trailing: SignInfoButton(
                              onTap: () => showExtInfoDialog(context)),
                        ),
                        const Spacer(),
                        if (widget.modeSwitch != null) widget.modeSwitch!,
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${store.installed.length} nguồn • ${store.shelf.length} truyện trong tủ',
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    _searchRow(context),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: NeoSegmentedCapsule(
                            labels: const ['Tủ truyện', 'Nguồn'],
                            // Thứ tự hiển thị → số tab bên trong (Kho, Tổng nguồn ở icon).
                            selectedIndex: const [2, 0].indexOf(_tab),
                            onSelect: (pos) => _switchTab(const [2, 0][pos]),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _shelfOnly(
                          Tooltip(
                            message: 'Nguồn',
                            child: NeoCircleIconButton(
                              size: 32,
                              highlighted: _tab == 2 && _shelfSource.isNotEmpty,
                              onTap: _pickShelfSource,
                              child: const Icon(Icons.dns_rounded, size: 16),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _shelfOnly(
                          Tooltip(
                            message: 'Loại truyện',
                            child: NeoCircleIconButton(
                              size: 32,
                              highlighted: _tab == 2 &&
                                  (_shelfKind.isNotEmpty ||
                                      _kindFilter.isNotEmpty),
                              onTap: _pickShelfKind,
                              child: const Icon(Icons.category_rounded, size: 16),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (store.checking) _checkBar(),
                    ExtDownloadBanner(library: widget.library),
                    Expanded(
                      // Đổi mục: dòng trượt từ dưới lên lần lượt (như thư viện).
                      child: BodyEntrance(
                        key: ValueKey('$_tab$_repo'),
                        burst: false,
                        child: _tab == 2
                            ? _shelfView()
                            : _tab == 3
                                ? _manageView()
                                : ListView(
                                    padding: EdgeInsets.only(
                                        top: 4,
                                        bottom: widget.embedded ? 114 : 24),
                                    children: [
                                      for (final e in (_tab == 0
                                              ? _installedList()
                                              : _storeList())
                                          .asMap()
                                          .entries)
                                        StaggerIn(
                                            index: e.key, child: e.value),
                                    ],
                                  ),
                      ),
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
