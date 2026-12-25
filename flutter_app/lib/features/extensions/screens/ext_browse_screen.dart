import 'ext_audio_screen.dart';
import 'dart:async';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/entrance_animations.dart';
import '../../../core/widgets/fast_scrollbar.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../library/state/library_controller.dart';
import '../../library/widgets/book_open_route.dart';
import '../../wde/widgets/wde_browser_widgets.dart';
import '../data/ext_youtube.dart';
import '../widgets/ext_job_dialog.dart';
import 'ext_reader_screen.dart';
import '../state/ext_store.dart';
import '../widgets/ext_widgets.dart';
import '../../settings/widgets/reading_surface.dart';

/// Trang của một nguồn: các danh mục, tìm kiếm, lưới truyện.
class ExtBrowseScreen extends StatefulWidget {
  const ExtBrowseScreen({super.key, required this.ext, required this.library});

  final ExtInfo ext;
  final LibraryController library;

  @override
  State<ExtBrowseScreen> createState() => _ExtBrowseScreenState();
}

class _ExtBrowseScreenState extends State<ExtBrowseScreen> {
  final store = ExtStore.instance;
  final _search = TextEditingController();
  List<ExtTab> _tabs = [];
  ExtTab? _tab;
  String _query = '';
  final List<ExtItem> _items = [];
  String _next = '';
  bool _loading = true;
  String? _error;
  int _request = 0;
  /// Đang hiện bản đã lưu và tải bản mới.
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final home = widget.ext.scripts['home'] != null
          ? await store.savedTabs(widget.ext, 'home') ??
              await store.tabs(widget.ext, 'home')
          : <ExtTab>[];
      if (!mounted) return;
      _tabs = home;
      if (home.isNotEmpty) {
        _select(home.first);
      } else {
        setState(() => _loading = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  void _select(ExtTab tab) {
    _tab = tab;
    _query = '';
    _fetch(reset: true);
  }

  Future<void> _fetch({bool reset = false}) async {
    final request = ++_request;
    bool stale() => !mounted || request != _request;
    final tab = _tab;
    final query = _query;
    final from = reset ? '' : _next;
    var saved = false;
    setState(() {
      _loading = true;
      _error = null;
      _refreshing = false;
      if (reset) {
        _items.clear();
        _next = '';
      }
    });
    try {
      if (reset && query.isEmpty) {
        final old = await store.savedList(widget.ext, tab!);
        if (stale()) return;
        if (old != null && old.items.isNotEmpty) {
          saved = true;
          setState(() {
            _items.addAll(old.items);
            _next = old.next;
            _refreshing = true;
          });
        }
      }
      final page = query.isNotEmpty
          ? await store.search(widget.ext, query, from, stale: stale)
          : await store.list(widget.ext, tab!, from, stale: stale);
      if (stale()) return;
      setState(() {
        if (saved) _items.clear();
        _refreshing = false;
        final seen = {for (final i in _items) i.url};
        _items.addAll(page.items.where((i) => seen.add(i.url)));
        _next = page.next;
        _loading = false;
      });
    } catch (e) {
      if (stale()) return;
      setState(() {
        if (!saved) _error = '$e';
        _refreshing = false;
        _loading = false;
      });
      if (saved) {
        extToast(context, 'Chưa tải được bản mới, đang xem bản đã lưu.');
      }
    }
  }

  Future<void> _genres() async {
    try {
      final genres = await store.savedTabs(widget.ext, 'genre') ??
          await store.tabs(widget.ext, 'genre');
      if (!mounted) return;
      showNeoFloatingDialog<void>(
        context: context,
        builder: (ctx) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 8,
            runSpacing: 10,
            children: [
              for (final g in genres)
                ExtPill(
                  label: g.title,
                  selected: false,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _select(g);
                  },
                ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) extToast(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.neo.solidSecondary,
      body: SafeArea(
        child: Column(
          children: [
            ExtHeader(title: widget.ext.name, actions: [
              ExtKindBadge(widget.ext.isComic, audio: widget.ext.isAudio),
              if (widget.ext.scripts['genre'] != null)
                NeoCircleIconButton(
                    onTap: _genres, child: const Icon(Icons.category_rounded, size: 18)),
            ]),
            if (widget.ext.scripts['search'] != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (v) {
                    if (v.trim().isEmpty) return;
                    _query = v.trim();
                    _fetch(reset: true);
                  },
                  decoration: const InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'Tìm truyện trong nguồn này'),
                ),
              ),
            if (_tabs.isNotEmpty)
              SizedBox(
                height: 54,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                  itemCount: _tabs.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ExtPill(
                    label: _tabs[i].title,
                    selected: _query.isEmpty && _tab == _tabs[i],
                    onTap: () => _select(_tabs[i]),
                  ),
                ),
              ),
            ExtDownloadBanner(library: widget.library),
            if (_refreshing) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: KeyedSubtree(
                key: ValueKey('${_tab?.title}|$_query'),
                child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.all(14),
                    sliver: SliverGrid.builder(
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 150,
                        childAspectRatio: 0.54,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                      ),
                      itemCount: _items.length,
                      itemBuilder: (context, i) {
                        final item = _items[i];
                        return StaggerIn(
                          index: i % 12,
                          child: GestureDetector(
                          onTap: () => Navigator.of(context).push(BookOpenRoute<void>(
                              cover: (w, h) => ExtImage(item.cover,
                                  referer: widget.ext.source),
                              builder: (_) => ExtDetailScreen(
                                  ext: widget.ext, item: item, library: widget.library))),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: ExtImage(item.cover, referer: widget.ext.source)),
                              const SizedBox(height: 4),
                              Text(item.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12, fontWeight: FontWeight.w700)),
                            ],
                          ),
                          ),
                        );
                      },
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                      child: _loading
                          ? const Center(child: CircularProgressIndicator())
                          : _error != null
                              ? Column(
                                  children: [
                                    Text(_error!, textAlign: TextAlign.center),
                                    const SizedBox(height: 10),
                                    NeoBlockButton(
                                        text: 'Thử lại',
                                        onTap: () =>
                                            _tab == null && _query.isEmpty ? _start() : _fetch()),
                                  ],
                                )
                              : _next.isNotEmpty
                                  ? NeoBlockButton(text: 'Xem thêm', onTap: _fetch)
                                  : _items.isEmpty
                                      ? const Text('Không có truyện.', textAlign: TextAlign.center)
                                      : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Trang truyện; Yêu thích, Lưu đọc online, Tải truyện nằm trong nút home ảo.
class ExtDetailScreen extends StatefulWidget {
  const ExtDetailScreen(
      {super.key, required this.ext, required this.item, required this.library});

  final ExtInfo ext;
  final ExtItem item;
  final LibraryController library;

  @override
  State<ExtDetailScreen> createState() => _ExtDetailScreenState();
}

class _ExtDetailScreenState extends State<ExtDetailScreen> {
  final store = ExtStore.instance;
  List<ExtChapter>? _chapters;
  String? _error;
  bool _reversed = false;
  bool _menu = false;
  /// Mục lục đang hiện đã là bản vừa tải (không phải bản đã lưu).
  bool _fresh = false;
  final _scroll = ScrollController();

  ExtItem get item => widget.item;

  @override
  void dispose() {
    _loader?.count.removeListener(_syncFromLoader);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Mục lục tải dần (khi chưa có bản đã lưu): mỗi lần vài chục chương.
  ExtTocLoader? _loader;
  static const _window = 10;

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      // Hiện ngay bản của lần xem trước rồi mới tải bản mới.
      await store.applySavedDetail(widget.ext, item);
      final old = await store.savedToc(widget.ext, item);
      if (!mounted) return;
      setState(() => _chapters ??= old);
      if (old != null) {
        // Đã có mục lục lưu sẵn: hiện luôn, làm mới ngầm cả bộ như trước.
        final tocFuture = store.toc(widget.ext, item,
            ahead: true, stop: () => !mounted);
        tocFuture.ignore();
        await store.detail(widget.ext, item, stale: () => !mounted);
        if (!mounted) return;
        setState(() {});
        final chapters = await tocFuture;
        if (!mounted) return;
        if (chapters.isEmpty) {
          unawaited(store.markLink(item, lost: true));
          return;
        }
        _fresh = true;
        item.chapterCount = chapters.length;
        setState(() => _chapters = chapters);
        unawaited(store.markLink(item, lost: false));
        return;
      }
      // Chưa có: chỉ tải đợt đầu (hoặc quanh chương đang đọc), phần còn lại
      // tải thêm khi bấm "Tải thêm" hoặc ngầm lúc đang đọc.
      final loader = _loader = store.loaderFor(widget.ext, item);
      loader.count.addListener(_syncFromLoader);
      final first = loader.loadUntil(item.chapterIndex + _window,
          stop: () => !mounted);
      first.ignore();
      await store.detail(widget.ext, item, stale: () => !mounted);
      if (!mounted) return;
      setState(() {});
      await first;
      if (!mounted) return;
      if (loader.chapters.isEmpty) {
        unawaited(store.markLink(item, lost: true));
        setState(() => _error = 'Mục lục trống hoặc trang truyện bị lỗi.');
        return;
      }
      _syncFromLoader();
      unawaited(store.markLink(item, lost: false));
      // Đọc được rồi thì tải ngầm nốt mục lục, tải đủ sẽ lưu cho lần sau.
      unawaited(loader.loadRestInBackground());
    } catch (e) {
      // Truyện trong tủ mà không mở được: đánh dấu mất link (mất mạng thì không).
      unawaited(store.markLink(item, lost: true));
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _syncFromLoader() {
    final loader = _loader;
    if (loader == null || !mounted) return;
    _fresh = loader.done;
    if (loader.done) item.chapterCount = loader.chapters.length;
    setState(() => _chapters = List.of(loader.chapters));
  }

  Future<void> _save({bool? favorite, bool? online}) async {
    item.favorite = favorite ?? item.favorite;
    item.online = online ?? item.online;
    if (item.addedAt == 0) item.addedAt = DateTime.now().millisecondsSinceEpoch;
    store.shelf[item.key] = item;
    await store.saveShelf();
  }

  void _read(int index) {
    final chapters = _chapters;
    if (chapters == null || chapters.isEmpty) return;
    if (widget.ext.isAudio) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ExtAudioScreen(
          ext: widget.ext,
          item: item,
          chapters: chapters,
          start: index.clamp(0, chapters.length - 1),
        ),
      ));
      return;
    }
    Navigator.of(context).push(ReadingPageRoute<void>(
      builder: (_) => ExtReaderScreen(
        ext: widget.ext,
        item: item,
        chapters: chapters,
        start: index.clamp(0, chapters.length - 1),
        loader: _loader,
      ),
    ));
  }

  bool _finding = false;

  bool get _isYtVideo =>
      widget.ext.id == ExtYoutube.id && !item.url.contains('/playlist');

  /// Video YouTube đăng lẻ: tìm danh sách phát chứa nó để nghe các tập khác.
  Future<void> _findPlaylists() async {
    setState(() => _finding = true);
    List<Map<String, dynamic>> lists = const [];
    try {
      lists = await ExtYoutube.instance
          .findPlaylists(item.url, item.title, item.author);
    } catch (e) {
      if (mounted) extToast(context, e);
    }
    if (!mounted) return;
    setState(() => _finding = false);
    if (lists.isEmpty) {
      extToast(context, 'Không tìm thấy danh sách phát nào của video này.');
      return;
    }
    final pick = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final p in lists)
              ListTile(
                leading: Icon((p['index'] as int) >= 0
                    ? Icons.playlist_add_check_rounded
                    : Icons.playlist_play_rounded),
                title: Text('${p['name']}'),
                subtitle: Text((p['index'] as int) >= 0
                    ? '${p['count']} video · video này là số ${(p['index'] as int) + 1}'
                    : '${p['count']} video · tên giống, không thấy video này'),
                onTap: () => Navigator.of(sheet).pop(p),
              ),
          ],
        ),
      ),
    );
    if (pick == null || !mounted) return;
    final link = '${pick['link']}';
    final next = store.shelf['${widget.ext.id}|$link'] ??
        ExtItem(
          extId: widget.ext.id,
          url: link,
          title: '${pick['name']}',
          cover: item.cover,
          author: item.author,
        );
    // Mở đúng chỗ video đang xem.
    final index = pick['index'] as int;
    if (index >= 0 && next.chapterIndex != index) {
      next.chapterIndex = index;
      next.audioMs = 0;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) =>
          ExtDetailScreen(ext: widget.ext, item: next, library: widget.library),
    ));
  }

  void _download() {
    try {
      // Tải về thì phải dùng mục lục đầy đủ và mới nhất: chưa tải hết thì để
      // lượt tải tự quét lại cả bộ.
      store.startScan(widget.ext, item, widget.library,
          known: _fresh ? _chapters : null);
      showExtJobDialog(context, widget.library);
    } catch (e) {
      extToast(context, e);
    }
  }

  List<WdeMenuEntry> _actions() => [
        WdeMenuEntry(
          item.favorite ? 'Bỏ yêu thích' : 'Yêu thích',
          item.favorite
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          const Color(0xFFD32F2F),
          () {
            setState(() => _menu = false);
            final next = !item.favorite;
            _save(favorite: next);
            extToast(context, next ? 'Đã thêm yêu thích' : 'Đã bỏ yêu thích');
          },
        ),
        WdeMenuEntry(
          item.online ? 'Bỏ lưu đọc online' : 'Lưu đọc online',
          item.online
              ? Icons.bookmark_added_rounded
              : Icons.bookmark_add_outlined,
          const Color(0xFF2B56C5),
          () {
            setState(() => _menu = false);
            final next = !item.online;
            _save(online: next);
            extToast(context,
                next ? 'Đã lưu đọc online' : 'Đã bỏ lưu đọc online');
          },
        ),
        // Sách nói chỉ nghe trực tuyến, chưa hỗ trợ tải về.
        if (!widget.ext.isAudio)
          WdeMenuEntry('Tải truyện', Icons.download_rounded,
              const Color(0xFFD9A648), () {
            setState(() => _menu = false);
            _download();
          }),
      ];

  @override
  Widget build(BuildContext context) {
    final chapters = _chapters;
    return Scaffold(
      backgroundColor: context.neo.solidSecondary,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: store,
          builder: (context, _) => Stack(fit: StackFit.expand, children: [
            Column(
            children: [
              ExtHeader(title: widget.ext.name),
              Expanded(
                child: FastScrollbar(controller: _scroll, child: CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                      sliver: SliverList.list(children: [
                        // Giống trang giới thiệu sách ở Thư viện: bìa to giữa, tên, tác giả.
                        Center(
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: const [
                                BoxShadow(
                                    color: Color(0x40000000),
                                    blurRadius: 18,
                                    offset: Offset(0, 8)),
                              ],
                            ),
                            child: ExtImage(item.cover,
                                referer: widget.ext.source,
                                width: 160,
                                height: 228),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(item.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text(item.author,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Center(child: ExtKindBadge(widget.ext.isComic, audio: widget.ext.isAudio)),
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (chapters != null)
                              '${chapters.length}${(_loader != null && !_loader!.done) ? '+' : ''} chương',
                            if (item.chapterIndex > 0)
                              'đang ở chương ${item.chapterIndex + 1}',
                          ].join(' · '),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12),
                        ),
                        const SizedBox(height: 14),
                        ExtDownloadBanner(library: widget.library),
                        NeoBlockButton(
                          text: item.chapterIndex > 0
                              ? '${widget.ext.isAudio ? 'Nghe' : 'Đọc'} tiếp chương ${item.chapterIndex + 1}'
                              : (widget.ext.isAudio ? 'Nghe ngay' : 'Đọc ngay'),
                          icon: widget.ext.isAudio
                              ? Icons.headphones_rounded
                              : Icons.menu_book_rounded,
                          enabled: chapters?.isNotEmpty == true,
                          onTap: () => _read(item.chapterIndex),
                        ),
                        if (_isYtVideo) ...[
                          const SizedBox(height: 10),
                          NeoBlockButton(
                            text: _finding
                                ? 'Đang tìm danh sách phát…'
                                : 'Tìm danh sách phát có video này',
                            icon: Icons.playlist_play_rounded,
                            enabled: !_finding,
                            onTap: _findPlaylists,
                          ),
                        ],
                        if (item.description.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(item.description,
                              maxLines: 8,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, height: 1.4)),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            const Expanded(
                              child: Text('Mục lục',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                            ),
                            IconButton(
                              tooltip: 'Đảo thứ tự',
                              icon: const Icon(Icons.swap_vert_rounded),
                              onPressed: () => setState(() => _reversed = !_reversed),
                            ),
                          ],
                        ),
                        if (_error != null) ...[
                          Text(_error!),
                          const SizedBox(height: 8),
                          NeoBlockButton(text: 'Thử lại', onTap: _load),
                        ] else if (chapters == null)
                          const Center(child: CircularProgressIndicator()),
                      ]),
                    ),
                    if (chapters != null)
                      SliverList.builder(
                        itemCount: chapters.length,
                        itemBuilder: (context, i) {
                          final index = _reversed ? chapters.length - 1 - i : i;
                          return ListTile(
                            dense: true,
                            title: Text(chapters[index].title),
                            trailing: index == item.chapterIndex
                                ? const Icon(Icons.play_arrow_rounded, size: 18)
                                : null,
                            onTap: () => _read(index),
                          );
                        },
                      ),
                    if (chapters != null && _loader != null && !_loader!.done)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(14, 10, 14, 24),
                          child: Center(
                            child: Text('Đang tải ngầm phần mục lục còn lại…',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ),
                  ],
                )),
              ),
            ],
          ),
            Positioned.fill(
              child: WdeFloatingHome(
                open: _menu,
                busy: false,
                onTap: () => setState(() => _menu = !_menu),
                actions: _actions(),
                groupKey: 'ext',
                // Mới vào nằm bên phải, cao khoảng 1/3 màn hình tính từ đáy.
                initialY: 0.66,
                label: 'Menu',
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
