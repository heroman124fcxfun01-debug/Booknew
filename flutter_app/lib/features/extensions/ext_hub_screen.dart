import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../ui/widgets/neo_components.dart';
import '../../ui/widgets/neo_controls.dart';
import '../library/state/library_controller.dart';
import 'ext_browse_screen.dart';
import 'ext_store.dart';
import 'ext_widgets.dart';

/// "Thư viện mở rộng": nguồn đã cài, hai kho tiện ích và tủ truyện.
class ExtHubScreen extends StatefulWidget {
  const ExtHubScreen({super.key, required this.library});

  final LibraryController library;

  @override
  State<ExtHubScreen> createState() => _ExtHubScreenState();
}

class _ExtHubScreenState extends State<ExtHubScreen> {
  final store = ExtStore.instance;
  int _tab = 0;
  String _repo = kExtRepos.first.key;
  String _filter = '';
  bool _onlyFavorite = false;
  String? _repoError;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    store.load().then((_) {
      if (mounted && store.installed.isEmpty) _openStore();
    });
  }

  void _openStore() {
    setState(() => _tab = 1);
    _loadRepo(_repo);
  }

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
            Text(ext.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            Text('${ext.source} · bản ${ext.version}', style: const TextStyle(fontSize: 11.5)),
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
              text: 'Gỡ tiện ích',
              icon: Icons.delete_outline_rounded,
              onTap: () async {
                Navigator.of(ctx).pop();
                await store.uninstall(ext);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _card({required Widget leading, required String title, required String subtitle,
      required Widget trailing, VoidCallback? onTap, VoidCallback? onLongPress}) {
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
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11)),
                  ],
                ),
              ),
              trailing,
            ],
          ),
        ),
      ),
    );
  }

  String _kind(ExtInfo e) => [
        e.isComic ? 'Truyện tranh' : e.type == 'chinese_novel' ? 'Truyện Trung' : 'Truyện chữ',
        if (e.nsfw) '18+',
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
    return [
      for (final e in store.installed)
        _card(
          leading: ExtImage(e.icon, width: 46, height: 46, radius: 12),
          title: e.name,
          subtitle: '${_kind(e)} · ${Uri.tryParse(e.source)?.host ?? e.source}',
          onTap: () => _open(e),
          onLongPress: () => _manage(e),
          trailing: IconButton(
              icon: const Icon(Icons.more_vert_rounded), onPressed: () => _manage(e)),
        ),
    ];
  }

  List<Widget> _storeList() {
    final items = store.repoItems[_repo];
    final query = _filter.toLowerCase();
    return [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final r in kExtRepos)
            ExtPill(label: r.name, selected: r.key == _repo, onTap: () => _loadRepo(r.key)),
        ],
      ),
      const SizedBox(height: 10),
      TextField(
        onChanged: (v) => setState(() => _filter = v),
        decoration: const InputDecoration(
            isDense: true, prefixIcon: Icon(Icons.search_rounded), hintText: 'Tìm tiện ích'),
      ),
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
          if ((store.showAdult || !e.nsfw) && e.name.toLowerCase().contains(query))
            _card(
              leading: ExtImage(e.icon, width: 46, height: 46, radius: 12),
              title: e.name,
              subtitle: '${_kind(e)} · ${e.author} · bản ${e.version}',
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

  List<Widget> _shelfList() {
    final items = [
      for (final i in store.shelf.values)
        if (_onlyFavorite ? i.favorite : i.online) i,
    ];
    return [
      Row(
        children: [
          ExtPill(
              label: 'Đọc online',
              selected: !_onlyFavorite,
              onTap: () => setState(() => _onlyFavorite = false)),
          const SizedBox(width: 8),
          ExtPill(
              label: 'Yêu thích',
              selected: _onlyFavorite,
              onTap: () => setState(() => _onlyFavorite = true)),
        ],
      ),
      const SizedBox(height: 12),
      if (items.isEmpty)
        const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Chưa có truyện nào.', textAlign: TextAlign.center)),
      for (final i in items)
        _card(
          leading: ExtImage(i.cover,
              referer: store.byId(i.extId)?.source ?? '', width: 46, height: 64),
          title: i.title,
          subtitle: [
            store.byId(i.extId)?.name ?? 'Nguồn đã gỡ',
            if (i.chapterCount > 0) 'Chương ${i.chapterIndex + 1}/${i.chapterCount}',
          ].join(' · '),
          onTap: () {
            final ext = store.byId(i.extId);
            if (ext == null) {
              extToast(context, 'Cài lại nguồn của truyện này để đọc.');
              return;
            }
            Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ExtDetailScreen(ext: ext, item: i, library: widget.library)));
          },
          trailing: const Icon(Icons.chevron_right_rounded),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.neo.secondaryPaper,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: store,
          builder: (context, _) => Column(
            children: [
              const ExtHeader(title: 'Thư viện mở rộng'),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: Row(
                  children: [
                    for (final (i, label) in ['Nguồn của tôi', 'Kho tiện ích', 'Tủ truyện'].indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: Center(
                          child: FittedBox(
                            child: ExtPill(
                              label: label,
                              selected: _tab == i,
                              onTap: () => i == 1 ? _openStore() : setState(() => _tab = i),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const ExtDownloadBanner(),
              Expanded(
                child: ListView(
                  key: ValueKey('$_tab$_repo'),
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                  children: [_installedList, _storeList, _shelfList][_tab](),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
