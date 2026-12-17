import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart'
    show ChromeSafariBrowser, WebUri;

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../library/models/library_models.dart';
import '../../library/state/library_controller.dart';
import '../data/archive_org.dart';

/// Thư viện cộng đồng: chỉ được dựng (và chỉ gọi mạng) khi người dùng mở vào.
class CommunityLibraryView extends StatefulWidget {
  const CommunityLibraryView({
    super.key,
    required this.library,
    required this.onBack,
    required this.onOpenLibraryBook,
  });

  final LibraryController library;
  final VoidCallback onBack;
  final void Function(String? libraryBookId) onOpenLibraryBook;

  @override
  State<CommunityLibraryView> createState() => _CommunityLibraryViewState();
}

class _CommunityLibraryViewState extends State<CommunityLibraryView> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<CommunityBook> _items = [];
  bool _loading = true;
  bool _more = false;
  String? _error;
  String? _genre;
  CommunitySort _sort = CommunitySort.newest;
  int _page = 1;
  int _request = 0;
  String? _downloadingId;
  Set<String> _hidden = {};

  @override
  void initState() {
    super.initState();
    ArchiveOrg.hiddenIds().then((v) {
      if (mounted) setState(() => _hidden = v);
    });
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({required bool reset}) async {
    final mine = ++_request;
    if (reset) {
      _page = 1;
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final got = await ArchiveOrg.search(
          text: _search.text, genre: _genre, sort: _sort, page: _page);
      if (!mounted || mine != _request) return;
      setState(() {
        _items = reset ? got : [..._items, ...got];
        _more = got.length >= 10;
        _loading = false;
      });
    } on ArchiveException catch (e) {
      if (!mounted || mine != _request) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  void _onChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () => _load(reset: true));
  }

  Future<void> _pickGenre() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ChoiceChip(
                label: const Text('Tất cả'),
                selected: _genre == null,
                onSelected: (_) => Navigator.pop(ctx, ''),
              ),
              for (final g in kCommunityGenres)
                ChoiceChip(
                  label: Text(g),
                  selected: _genre == g,
                  onSelected: (_) => Navigator.pop(ctx, g),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _genre = picked.isEmpty ? null : picked);
    _load(reset: true);
  }

  Future<void> _pickSort() async {
    final picked = await showModalBottomSheet<CommunitySort>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in CommunitySort.values)
              ListTile(
                title: Text(s.label),
                trailing: s == _sort ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.pop(ctx, s),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _sort = picked);
    _load(reset: true);
  }

  Future<void> _upload() async {
    final books = widget.library.books
        .where((b) =>
            b.sourceFilePath != null && File(b.sourceFilePath!).existsSync())
        .toList();
    final book = await showModalBottomSheet<LibraryBook>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, scroll) => Column(
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Chọn sách để đăng',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            ),
            Expanded(
              child: books.isEmpty
                  ? const Center(child: Text('Thư viện chưa có sách để đăng.'))
                  : ListView.builder(
                      controller: scroll,
                      itemCount: books.length,
                      itemBuilder: (_, i) => ListTile(
                        dense: true,
                        title: Text(books[i].title,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(books[i].author,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => Navigator.pop(ctx, books[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
    if (book == null || !mounted) return;
    final id = await showCommunityUploadDialog(context, book);
    if (id != null && mounted) _load(reset: true);
  }

  Future<void> _download(CommunityBook b) async {
    setState(() => _downloadingId = b.id);
    try {
      final file = await ArchiveOrg.download(b);
      final name = file.path.split('/').last;
      final dot = name.lastIndexOf('.');
      final count = await widget.library.importDirect([
        PendingImportItem(
          filePath: file.path,
          fileName: name,
          extension: dot > 0 ? name.substring(dot + 1).toLowerCase() : 'epub',
        ),
      ], convertToEpub: false);
      if (!mounted) return;
      if (count > 0 && widget.library.books.isNotEmpty) {
        widget.onOpenLibraryBook(widget.library.books.first.id);
      } else {
        _toast('Không nhập được sách này.');
      }
    } on ArchiveException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _downloadingId = null);
    }
  }

  /// Báo cáo vi phạm: ẩn sách trên máy này và mở trang sách trên archive.org
  /// để gắn cờ chính thức (app không có máy chủ riêng để nhận báo cáo).
  Future<void> _report(CommunityBook b) async {
    await ArchiveOrg.hide(b.id);
    if (!mounted) return;
    setState(() => _hidden = {..._hidden, b.id});
    _toast('Đã ẩn sách này trên máy bạn. Hãy gắn cờ báo cáo ở trang archive.org vừa mở để gỡ hẳn.');
    try {
      await ChromeSafariBrowser().open(url: WebUri(ArchiveOrg.pageUrl(b.id)));
    } catch (_) {}
  }

  void _toast(String m) => ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(SnackBar(content: Text(m)));

  Widget _pillButton(IconData icon, String? label, VoidCallback onTap,
      {bool active = false}) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 40,
        padding: EdgeInsets.symmetric(horizontal: label == null ? 11 : 13),
        decoration: neoCapsuleDecoration(context, shadow: 2.5, border: 1.5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 18,
                color: active ? BooknewColors.coralRed : cs.onSurface),
            if (label != null) ...[
              const SizedBox(width: 5),
              Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: active ? BooknewColors.coralRed : null)),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    NeoCircleIconButton(
                      size: 36,
                      onTap: widget.onBack,
                      child: const Icon(Icons.arrow_back_ios_new_rounded,
                          size: 15),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text('Thư viện cộng đồng',
                          style: TextStyle(
                              fontSize: 19, fontWeight: FontWeight.w900)),
                    ),
                    _pillButton(Icons.cloud_upload_rounded, 'Đăng', _upload),
                  ],
                ),
                const SizedBox(height: 10),
                // Ô tìm kiếm dài: tag chung có sẵn, chỉ cần gõ tên sách.
                Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration:
                      neoCapsuleDecoration(context, shadow: 2.5, border: 1.5),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded,
                          size: 18, color: cs.onSurfaceVariant),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: BooknewColors.amberGoldSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(kCommunityTag,
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: BooknewColors.neoInkLight)),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: TextField(
                          controller: _search,
                          onChanged: _onChanged,
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            hintText: 'Gõ tên sách…',
                            hintStyle: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant),
                            isDense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                      ),
                      if (_search.text.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _search.clear();
                            _onChanged('');
                          },
                          child: Icon(Icons.cancel_rounded,
                              size: 16, color: cs.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _pillButton(Icons.sell_rounded, _genre ?? 'Thể loại',
                        _pickGenre,
                        active: _genre != null),
                    const SizedBox(width: 8),
                    _pillButton(Icons.sort_rounded, _sort.label, _pickSort),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 13, color: cs.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Booknew chỉ là cầu nối để đăng và tải sách qua '
                        'archive.org, không lưu sách trên máy chủ riêng. Nếu '
                        'có khiếu nại về nội dung hay bản quyền, vui lòng liên '
                        'hệ trực tiếp archive.org, nơi lưu trữ sách.',
                        style: TextStyle(
                            fontSize: 10.5,
                            height: 1.35,
                            color: cs.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(child: _body(cs)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(ColorScheme cs) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            NeoSurfacePillButton(
                text: 'Thử lại', height: 36, onTap: () => _load(reset: true)),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(child: Text('Chưa có sách nào khớp.'));
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 114),
      children: [
        for (final b in _items.where((b) => !_hidden.contains(b.id)))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: NeoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(b.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(
                    b.genres.isEmpty ? 'Chưa phân loại' : b.genres.join(' · '),
                    style:
                        TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: NeoPrimaryButton(
                          text: _downloadingId == b.id
                              ? 'Đang tải…'
                              : 'Tải xuống & Đọc',
                          height: 40,
                          enabled: _downloadingId == null,
                          onTap: () => _download(b),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        alignment: Alignment.center,
                        decoration: neoCapsuleDecoration(context,
                            shadow: 2, border: 1.4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.download_done_rounded, size: 15),
                            const SizedBox(width: 4),
                            Text('${b.downloads}',
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _TripleTapReportButton(onConfirmed: () => _report(b)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (_more)
          Center(
            child: NeoSurfacePillButton(
              text: 'Xem thêm',
              height: 36,
              onTap: () {
                _page++;
                _load(reset: false);
              },
            ),
          ),
      ],
    );
  }
}

/// Bảng đăng sách: tên sách, thể loại, tag chung có sẵn. Trả về mã sách đã đăng
/// (null nếu hủy). Chưa đăng nhập archive.org thì hỏi đăng nhập trước.
Future<String?> showCommunityUploadDialog(
    BuildContext context, LibraryBook book) async {
  final path = book.sourceFilePath;
  if (path == null || !File(path).existsSync()) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Không tìm thấy tệp gốc của sách này.')));
    return null;
  }
  var keys = await ArchiveOrg.savedKeys();
  if (keys == null) {
    if (!context.mounted) return null;
    keys = await _signInDialog(context);
    if (keys == null) return null;
  }
  if (!context.mounted) return null;
  final title = TextEditingController(text: book.title);
  final genres = <String>{};
  var agreed = false;
  var busy = false;
  String? error;
  final result = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: const Text('Đăng lên thư viện cộng đồng',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: title,
                enabled: !busy,
                decoration: const InputDecoration(labelText: 'Tên sách'),
              ),
              const SizedBox(height: 12),
              const Text('Tag', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 2,
                children: [
                  const Chip(
                    label: Text(kCommunityTag,
                        style: TextStyle(fontSize: 11.5)),
                    avatar: Icon(Icons.lock_rounded, size: 14),
                  ),
                  for (final g in kCommunityGenres)
                    FilterChip(
                      label: Text(g, style: const TextStyle(fontSize: 11.5)),
                      selected: genres.contains(g),
                      onSelected: busy
                          ? null
                          : (v) => setS(() {
                                v ? genres.add(g) : genres.remove(g);
                              }),
                    ),
                ],
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: agreed,
                onChanged: busy ? null : (v) => setS(() => agreed = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                    'Tôi có quyền chia sẻ cuốn sách này. Sách đăng lên là công khai.',
                    style: TextStyle(fontSize: 12)),
              ),
              if (error != null)
                Text(error!,
                    style: const TextStyle(color: Colors.red, fontSize: 12)),
              if (busy) const LinearProgressIndicator(),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: const Text('Hủy')),
          FilledButton(
            onPressed: busy || !agreed || title.text.trim().isEmpty
                ? null
                : () async {
                    setS(() {
                      busy = true;
                      error = null;
                    });
                    try {
                      final id = await ArchiveOrg.upload(
                        keys: keys!,
                        file: File(path),
                        title: title.text.trim(),
                        genres: genres.toList(),
                      );
                      if (ctx.mounted) Navigator.pop(ctx, id);
                    } on ArchiveException catch (e) {
                      setS(() {
                        busy = false;
                        error = e.message;
                      });
                    }
                  },
            child: const Text('Đăng'),
          ),
        ],
      ),
    ),
  );
  title.dispose();
  if (result != null && context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
        content: Text('Đã đăng. archive.org có thể mất vài phút để hiện lên.')));
  }
  return result;
}

Future<ArchiveKeys?> _signInDialog(BuildContext context) {
  final email = TextEditingController();
  final pass = TextEditingController();
  var busy = false;
  String? error;
  return showDialog<ArchiveKeys>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: const Text('Đăng nhập archive.org',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                'Cần tài khoản archive.org để đăng sách. App chỉ giữ khóa tải '
                'lên, không lưu mật khẩu.',
                style: TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            TextField(
              controller: email,
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            TextField(
              controller: pass,
              enabled: !busy,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Mật khẩu'),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        try {
                          await ChromeSafariBrowser().open(
                              url: WebUri('https://archive.org/signup'));
                        } catch (_) {
                          await Clipboard.setData(const ClipboardData(
                              text: 'https://archive.org/signup'));
                          if (ctx.mounted) {
                            ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Không mở được trình duyệt, đã chép link archive.org/signup.')));
                          }
                        }
                      },
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('Đăng ký tài khoản archive.org',
                    style: TextStyle(fontSize: 12.5)),
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(error!,
                    style: const TextStyle(color: Colors.red, fontSize: 12)),
              ),
            if (busy) const LinearProgressIndicator(),
          ],
        ),
        actions: [
          TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: const Text('Hủy')),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    setS(() {
                      busy = true;
                      error = null;
                    });
                    try {
                      final k = await ArchiveOrg.signIn(email.text, pass.text);
                      if (ctx.mounted) Navigator.pop(ctx, k);
                    } on ArchiveException catch (e) {
                      setS(() {
                        busy = false;
                        error = e.message;
                      });
                    }
                  },
            child: const Text('Đăng nhập'),
          ),
        ],
      ),
    ),
  );
}


/// Báo cáo vi phạm bản quyền: phải bấm 3 lần liên tiếp mới gửi.
class _TripleTapReportButton extends StatefulWidget {
  const _TripleTapReportButton({required this.onConfirmed});
  final VoidCallback onConfirmed;

  @override
  State<_TripleTapReportButton> createState() => _TripleTapReportButtonState();
}

class _TripleTapReportButtonState extends State<_TripleTapReportButton> {
  int _taps = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tap() {
    _timer?.cancel();
    if (_taps >= 2) {
      setState(() => _taps = 0);
      widget.onConfirmed();
      return;
    }
    setState(() => _taps++);
    _timer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _taps = 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final armed = _taps > 0;
    return GestureDetector(
      onTap: _tap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: neoCapsuleDecoration(context, shadow: 2, border: 1.4)
            .copyWith(color: armed ? BooknewColors.coralRed : null),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.flag_rounded,
                size: 15, color: armed ? Colors.white : BooknewColors.coralRed),
            const SizedBox(width: 4),
            Text(
              _taps == 0 ? 'Báo cáo' : 'Bấm tiếp ${_taps + 1}/3',
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: armed ? Colors.white : BooknewColors.coralRedText),
            ),
          ],
        ),
      ),
    );
  }
}
