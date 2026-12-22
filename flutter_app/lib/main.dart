import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'core/theme/neo_style.dart';
import 'core/widgets/book_intro.dart';
import 'features/cleanbook/screens/cleanbook_home_screen.dart';
import 'features/cleanbook/state/cleanbook_controller.dart';
import 'features/library/models/library_models.dart';
import 'features/library/screens/book_library_screen.dart';
import 'features/library/state/library_controller.dart';
import 'features/reader/screens/book_reader_screen.dart';
import 'features/extensions/screens/ext_hub_screen.dart';
import 'core/services/reading_stats.dart';
import 'features/studio/screens/studio_screen.dart';
import 'features/studio/state/studio_controller.dart';
import 'features/sync/state/cloud_sync_controller.dart';
import 'features/wde/screens/wde_screen.dart';
import 'features/wde/state/wde_controller.dart';
import 'features/settings/data/app_appearance.dart';
import 'features/studio/services/vieneu_bridge.dart';
import 'features/settings/widgets/app_scale.dart';
import 'features/settings/widgets/reading_surface.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/floating_bottom_nav_bar.dart';
import 'core/widgets/neo_controls.dart';
import 'features/reader/state/reader_audio_session.dart';
import 'features/cleanbook/models/cleanbook_models.dart';
import 'features/wde/models/wde_models.dart';
import 'core/services/background_keeper.dart';
import 'core/services/media_bridge.dart';
import 'core/services/wde_notice.dart';

final appNavigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  await MediaBridge.init();
  // Nhạc nền, giọng VieNeu và TTS phát chồng được, không giành nhau.
  await AudioPlayer.global.setAudioContext(AudioContext(
    android: const AudioContextAndroid(audioFocus: AndroidAudioFocus.none),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playback,
      options: const {AVAudioSessionOptions.mixWithOthers},
    ),
  ));

  await AppAppearance.instance.load();
  // Giới hạn bộ nhớ đệm ảnh (mặc định 100 MB) cho máy ít RAM.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 60 << 20;
  WidgetsBinding.instance.addObserver(_MemoryWatcher());

  final libraryController = LibraryController();
  await libraryController.initialize();
  await ReadingStats.instance.load();
  ReadingStats.instance.syncBooks(libraryController.books);
  libraryController.addListener(
      () => ReadingStats.instance.syncBooks(libraryController.books));

  final cleanbookController =
      CleanbookController(libraryController: libraryController);
  await cleanbookController.initialize();

  final studioController = StudioController();
  await studioController.initialize();

  final wdeController = WdeController(libraryController: libraryController);
  await wdeController.initialize();

  final cloudSyncController = CloudSyncController(
    libraryController: libraryController,
    cleanbookController: cleanbookController,
    studioController: studioController,
  );
  await cloudSyncController.initialize();

  // Đang quét truyện hoặc làm sạch hàng loạt thì giữ app chạy nền.
  libraryController.addListener(() {
    final playback = libraryController.audiobookPlayback;
    final item = playback.activeItem;
    MediaBridge.update(
      'audiobook',
      active: item != null,
      playing: playback.isPlaying,
      title: item?.title ?? '',
      subtitle: item?.author ?? '',
      onAction: (action) {
        final current = libraryController.audiobookPlayback.activeItem;
        if (current == null) return;
        if (action == 'toggle') {
          libraryController.playOrToggleAudiobook(current);
        } else if (action == 'next') {
          libraryController.seekAudiobookBy(10000);
        } else if (action == 'prev') {
          libraryController.seekAudiobookBy(-10000);
        } else if (action == 'stop') {
          libraryController.stopAudiobook();
        }
      },
    );
  });
  wdeController.addListener(() => BackgroundKeeper.set(
      'wde',
      const [
        WdeScrapePhase.scanningToc,
        WdeScrapePhase.scrapingChapters,
        WdeScrapePhase.buildingEpub,
      ].contains(wdeController.phase)));
  cleanbookController.addListener(() => BackgroundKeeper.set(
      'cleanbook',
      cleanbookController.batchState.phase == BatchCleanPhase.running));

  WdeNotice.attach(controller: wdeController, navigator: appNavigator);

  runApp(BooknewApp(
    libraryController: libraryController,
    cleanbookController: cleanbookController,
    studioController: studioController,
    wdeController: wdeController,
    cloudSyncController: cloudSyncController,
  ));
}


class _MemoryWatcher with WidgetsBindingObserver {
  @override
  void didHaveMemoryPressure() => VieNeuBridge.releaseIfIdle();
}

/// Root Application matching Booknew's Swiss Neo-Brutalist 3D Paper & Bookbinder design system.
class BooknewApp extends StatelessWidget {
  const BooknewApp({
    super.key,
    required this.libraryController,
    required this.cleanbookController,
    required this.studioController,
    required this.wdeController,
    required this.cloudSyncController,
  });

  final LibraryController libraryController;
  final CleanbookController cleanbookController;
  final StudioController studioController;
  final WdeController wdeController;
  final CloudSyncController cloudSyncController;

  @override
  Widget build(BuildContext context) {
    final appearance = AppAppearance.instance;
    final home = _Watch(
      listenable: libraryController,
      select: () => libraryController.isDarkMode,
      builder: () => BooknewHomeShell(
        libraryController: libraryController,
        cleanbookController: cleanbookController,
        studioController: studioController,
        wdeController: wdeController,
        cloudSyncController: cloudSyncController,
      ),
    );
    return _Watch(
      listenable: Listenable.merge([libraryController, appearance]),
      select: () => (libraryController.isDarkMode, appearance.themeKey),
      builder: () => MaterialApp(
        navigatorKey: appNavigator,
        title: 'Booknew',
        debugShowCheckedModeBanner: false,
        builder: (context, child) {
          final scaled = BookIntro(child: AppScale(child: child!));
          // E-ink: toàn app đen trắng (thang xám).
          if (appearance.style != NeoStyle.eink) return scaled;
          return ColorFiltered(
            colorFilter: const ColorFilter.matrix(<double>[
              0.2126, 0.7152, 0.0722, 0, 0,
              0.2126, 0.7152, 0.0722, 0, 0,
              0.2126, 0.7152, 0.0722, 0, 0,
              0, 0, 0, 1, 0,
            ]),
            child: scaled,
          );
        },
        theme: BooknewTheme.light(),
        darkTheme: BooknewTheme.dark(),
        themeMode:
            libraryController.isDarkMode ? ThemeMode.dark : ThemeMode.light,
        home: home,
      ),
    );
  }
}

/// Chỉ dựng lại phần con khi giá trị được chọn đổi, không phải mỗi lần thư
/// viện báo thay đổi.
class _Watch extends StatefulWidget {
  const _Watch({
    required this.listenable,
    required this.select,
    required this.builder,
  });

  final Listenable listenable;
  final Object Function() select;
  final Widget Function() builder;

  @override
  State<_Watch> createState() => _WatchState();
}

class _WatchState extends State<_Watch> {
  // Phải đọc ngay trong initState: để 'late' tự đọc thì lần đổi đầu tiên
  // đọc trúng giá trị mới và không dựng lại.
  late Object _value;

  void _check() {
    final next = widget.select();
    if (next == _value) return;
    setState(() => _value = next);
  }

  @override
  void initState() {
    super.initState();
    _value = widget.select();
    widget.listenable.addListener(_check);
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder();
}

/// Complete 4-tab App Shell: Cleanbook · Thư viện · Studio · Cộng đồng/WDE
/// + Cloud Sync reachable directly from Thư viện header.
class BooknewHomeShell extends StatefulWidget {
  const BooknewHomeShell({
    super.key,
    required this.libraryController,
    required this.cleanbookController,
    required this.studioController,
    required this.wdeController,
    required this.cloudSyncController,
  });

  final LibraryController libraryController;
  final CleanbookController cleanbookController;
  final StudioController studioController;
  final WdeController wdeController;
  final CloudSyncController cloudSyncController;

  @override
  State<BooknewHomeShell> createState() => _BooknewHomeShellState();
}

class _BooknewHomeShellState extends State<BooknewHomeShell> {
  AppMainTab _selectedTab = AppMainTab.bookLibrary;

  bool _playerHidden = false;

  void _openLibraryBookById(String? bookId, {bool listen = false}) {
    setState(() => _selectedTab = AppMainTab.bookLibrary);
    if (bookId == null) return;
    LibraryBook? found;
    for (final b in widget.libraryController.books) {
      if (b.id == bookId) {
        found = b;
        break;
      }
    }
    if (found == null) return;
    final targetBook = found;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).push(
        ReadingPageRoute<void>(
          builder: (_) => AdvancedBookReaderScreen(
            book: targetBook,
            libraryController: widget.libraryController,
            cleanbookController: widget.cleanbookController,
            autoListen: listen,
          ),
        ),
      );
    });
  }

  /// Cuốn mở gần nhất mà chưa đọc xong.
  LibraryBook? _unfinishedBook(List<LibraryBook> books) {
    LibraryBook? best;
    for (final b in books) {
      if (b.lastOpenedAtMillis <= 0) continue;
      if (b.readingStatus == BookReadingStatus.completed ||
          b.progressPercent >= 100) {
        continue;
      }
      if (best == null || b.lastOpenedAtMillis > best.lastOpenedAtMillis) {
        best = b;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final lib = widget.libraryController;
    final cleanbook = widget.cleanbookController;

    // Đang nghe mà bấm Back ở màn chính thì app lùi ra sau, không tắt tiếng.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (MediaBridge.active || BackgroundKeeper.busy) {
          MediaBridge.moveToBack();
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
      body: Stack(
        children: [
          _AnimatedTabStack(
            index: _selectedTab.index,
            children: [
              // Tab 1: Complete Cleanbook Module
              CleanbookHomeScreen(
                controller: cleanbook,
                isDarkMode: lib.isDarkMode,
                onToggleDarkMode: () => lib.setDarkMode(!lib.isDarkMode),
                onOpenLibraryTab: () =>
                    setState(() => _selectedTab = AppMainTab.bookLibrary),
                onOpenLibraryBook: _openLibraryBookById,
              ),

              // Tab 3: Complete Voice Studio Module
              StudioScreen(controller: widget.studioController),

              // Tab 2: Complete Book Library + Advanced Reader + Cloud Sync
              BookLibraryScreen(
                controller: lib,
                cleanbookController: cleanbook,
                cloudSyncController: widget.cloudSyncController,
              ),

              // Macro: Thư viện mở rộng (nguồn truyện, kho tiện ích, tủ truyện)
              ExtHubScreen(library: lib, embedded: true),

              // Tab 4: Complete WDE & Community Library Module
              WdeScreen(
                controller: widget.wdeController,
                onOpenLibraryBook: _openLibraryBookById,
              ),
            ],
          ),

          // Pinned Floating 3D Liquid-Glass Pill Bottom Navigation Bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedBuilder(
              animation: Listenable.merge([ReaderAudioSession.instance, lib]),
              builder: (context, _) {
                final session = ReaderAudioSession.instance;
                // Đang nghe nền thì đĩa quay; không thì đĩa nằm yên ở cuốn
                // đang đọc/nghe dở gần nhất để bấm vào đọc tiếp.
                final book = session.active
                    ? session.book
                    : _unfinishedBook(lib.books);
                // Dock luôn nằm yên giữa màn hình; phía trên có thanh phát nhỏ
                // (đĩa xoay, tên sách, nút phát/dừng) khi có sách đang nghe/đọc dở.
                return Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 362),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _VinylSlot(
                          book: book,
                          playing:
                              session.active && session.controller!.isPlaying,
                          hidden: _playerHidden,
                          onHide: () => setState(() => _playerHidden = true),
                          onShow: () => setState(() => _playerHidden = false),
                          onTap: _openLibraryBookById,
                          onToggle: () {
                            if (session.active) {
                              session.controller!.togglePlayPause();
                            } else if (book != null) {
                              _openLibraryBookById(book.id);
                            }
                          },
                          onRead: () {
                            if (book != null) _openLibraryBookById(book.id);
                          },
                          onListen: () {
                            if (session.active) {
                              session.controller!.togglePlayPause();
                            } else if (book != null) {
                              _openLibraryBookById(book.id, listen: true);
                            }
                          },
                        ),
                        FloatingBottomNavBar(
                          selectedTab: _selectedTab,
                          onSelectTab: (tab) {
                            widget.studioController.stopAmbientPreview();
                            setState(() => _selectedTab = tab);
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
    );
  }
}

/// Chỗ đĩa than phía trên dock: đĩa phóng ra dần, dock không bị đẩy đi.
class _VinylSlot extends StatefulWidget {
  const _VinylSlot({
    required this.book,
    required this.playing,
    required this.onTap,
    required this.onToggle,
    required this.hidden,
    required this.onHide,
    required this.onShow,
    required this.onRead,
    required this.onListen,
  });

  final LibraryBook? book;
  final bool playing;
  final bool hidden;
  final ValueChanged<String> onTap;
  final VoidCallback onToggle;
  final VoidCallback onHide;
  final VoidCallback onShow;
  final VoidCallback onRead;
  final VoidCallback onListen;

  @override
  State<_VinylSlot> createState() => _VinylSlotState();
}

class _VinylSlotState extends State<_VinylSlot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 180),
    value: widget.book == null ? 0 : 1,
  );
  // Giữ cuốn cuối để đĩa còn hình trong lúc thu vào.
  late LibraryBook? _book = widget.book;

  @override
  void didUpdateWidget(_VinylSlot old) {
    super.didUpdateWidget(old);
    if (widget.book != null) {
      _book = widget.book;
      _anim.forward();
    } else {
      _anim.reverse();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        final book = _book;
        if (book == null || _anim.isDismissed) return const SizedBox.shrink();
        final t = _anim.value;
        return Align(
          alignment: Alignment.bottomCenter,
          heightFactor: Curves.easeInOutCubic.transform(t),
          child: Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, (1 - t) * 10),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 0),
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutBack,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: ScaleTransition(scale: anim, child: child),
                    ),
                    child: widget.hidden
                        ? _showArrow(context)
                        : _pill(context, book),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Mũi tên nhỏ giữa dock: bấm để viên thuốc hiện lại.
  Widget _showArrow(BuildContext context) {
    return GestureDetector(
      key: const ValueKey('show'),
      onTap: widget.onShow,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 38,
        height: 20,
        margin: const EdgeInsets.only(bottom: 2),
        decoration: neoRaised(context, radius: 99),
        child: const Icon(Icons.keyboard_arrow_up_rounded, size: 18),
      ),
    );
  }

  Widget _pill(BuildContext context, LibraryBook book) {
    final scheme = Theme.of(context).colorScheme;
    Widget small(String label, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: 19,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.onSurface,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 10.5,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    color: scheme.surface)),
          ),
        );
    return Container(
      key: const ValueKey('pill'),
      height: 25,
      constraints: const BoxConstraints(maxWidth: 250),
      padding: const EdgeInsets.only(left: 3, right: 4),
      decoration: neoRaised(context, radius: 99),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Mũi tên nhỏ ngoài cùng bên trái: ẩn viên thuốc đi.
          GestureDetector(
            onTap: widget.onHide,
            behavior: HitTestBehavior.opaque,
            child: const SizedBox(
              width: 22,
              height: 25,
              child: Icon(Icons.keyboard_arrow_down_rounded, size: 18),
            ),
          ),
          Flexible(
            child: GestureDetector(
              onTap: () => widget.onTap(book.id),
              behavior: HitTestBehavior.opaque,
              child: _MarqueeText(
                text: book.title,
                running: widget.playing,
                style: const TextStyle(
                    fontSize: 11, height: 1.1, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(width: 7),
          if (widget.playing)
            // Đang nghe: sóng chạy, bấm để dừng.
            GestureDetector(
              onTap: widget.onToggle,
              behavior: HitTestBehavior.opaque,
              child: const _MiniWave(playing: true),
            )
          else ...[
            small('Đọc', widget.onRead),
            const SizedBox(width: 4),
            small('Nghe', widget.onListen),
          ],
        ],
      ),
    );
  }
}

/// IndexedStack giữ nguyên trạng thái từng tab, thêm hiệu ứng mờ dần + trượt.
class _AnimatedTabStack extends StatefulWidget {
  const _AnimatedTabStack({required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<_AnimatedTabStack> createState() => _AnimatedTabStackState();
}

class _AnimatedTabStackState extends State<_AnimatedTabStack>
    with SingleTickerProviderStateMixin {
  // Tab chưa mở thì chưa dựng, mở app nhanh và nhẹ hơn.
  final Set<int> _visited = {};

  // Kiểu kéo rèm: mọi mục đều kéo trang mới từ trên xuống; tới nơi nảy nhẹ lên. Trang cũ mờ dần phía sau.
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );
  int _from = 0;
  double _dir = 1; // 1: kéo từ trên xuống, -1: đẩy từ dưới lên

  @override
  void initState() {
    super.initState();
    _from = widget.index;
  }

  @override
  void didUpdateWidget(_AnimatedTabStack old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _from = old.index;
    _visited.add(_from);
    _dir = 1; // luôn kéo từ trên xuống, dù sang mục trái hay phải
    _anim.forward(from: 0);
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  Widget _plain() => RepaintBoundary(
        child: IndexedStack(
          index: widget.index,
          children: [
            for (var i = 0; i < widget.children.length; i++)
              _visited.contains(i) ? widget.children[i] : const SizedBox.shrink(),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.index);
    // Xong thì quay về cách dựng gọn, không giữ phép biến đổi nào.
    if (_anim.isCompleted) return _plain();
    final slide = CurvedAnimation(parent: _anim, curve: const _CurtainCurve());
    final fadeOld = CurvedAnimation(
        parent: _anim, curve: const Interval(0, 0.6, curve: Curves.easeIn));
    final cur = widget.index;
    // Trang mới nằm trên cùng; giữ nguyên key để trạng thái từng tab không mất.
    final order = [
      for (var i = 0; i < widget.children.length; i++)
        if (i != cur) i,
      cur,
    ];
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) => Stack(
        fit: StackFit.expand,
        children: [
          for (final i in order)
            KeyedSubtree(
              key: ValueKey('tab$i'),
              child: Offstage(
                offstage: i != cur && i != _from,
                child: !_visited.contains(i)
                    ? const SizedBox.shrink()
                    : i == cur
                        ? FractionalTranslation(
                            translation:
                                Offset(0, -_dir * (1 - slide.value)),
                            child: widget.children[i],
                          )
                        : Opacity(
                            opacity: 1 - fadeOld.value,
                            child: widget.children[i],
                          ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Đi tới nơi rồi nảy quá một chút (~4%) và về chỗ, như kéo rèm.
class _CurtainCurve extends Curve {
  const _CurtainCurve();

  @override
  double transformInternal(double t) {
    const s = 0.55;
    t -= 1.0;
    return t * t * ((s + 1) * t + s) + 1.0;
  }
}


/// Chữ dài chạy ngang trong khung ngắn (chỉ chạy khi đang phát); đứng yên thì
/// hiện phần đầu tên, cắt gọn khoảng 3-4 chữ.
class _MarqueeText extends StatefulWidget {
  const _MarqueeText(
      {required this.text, required this.running, required this.style});

  final String text;
  final bool running;
  final TextStyle style;

  @override
  State<_MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<_MarqueeText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(seconds: 8));

  @override
  void initState() {
    super.initState();
    if (widget.running) _c.repeat();
  }

  @override
  void didUpdateWidget(_MarqueeText old) {
    super.didUpdateWidget(old);
    if (widget.running && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.running && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: widget.style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
    final full = painter.width;
    return LayoutBuilder(
      builder: (context, box) {
        // Khung rộng tối đa ~110px (khoảng 3-4 chữ).
        final w = math.min(full, math.min(110.0, box.maxWidth));
        if (!widget.running || full <= w + 1) {
          return SizedBox(
            width: w,
            child: Text(widget.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: widget.style),
          );
        }
        final gap = 28.0;
        return SizedBox(
          width: w,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) => OverflowBox(
                alignment: Alignment.centerLeft,
                maxWidth: double.infinity,
                child: Transform.translate(
                  offset: Offset(-(full + gap) * _c.value, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.text, maxLines: 1, style: widget.style),
                      SizedBox(width: gap),
                      Text(widget.text, maxLines: 1, style: widget.style),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Đường thẳng nhỏ với vài vạch sóng nhạc nhún phía trên.
class _MiniWave extends StatefulWidget {
  const _MiniWave({required this.playing});

  final bool playing;

  @override
  State<_MiniWave> createState() => _MiniWaveState();
}

class _MiniWaveState extends State<_MiniWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.repeat();
  }

  @override
  void didUpdateWidget(_MiniWave old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.playing && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(
          size: const Size(40, 17),
          painter: _MiniWavePainter(_c.value, widget.playing, color),
        ),
      ),
    );
  }
}

class _MiniWavePainter extends CustomPainter {
  _MiniWavePainter(this.t, this.playing, this.color);

  final double t;
  final bool playing;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - 1.5;
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    const bars = 7;
    final step = size.width / bars;
    for (var i = 0; i < bars; i++) {
      final phase = t * 2 * math.pi + i * 0.9;
      final h = playing
          ? 3 + (size.height - 6) * (0.5 + 0.5 * math.sin(phase)).abs()
          : 3.0;
      final x = step * (i + 0.5);
      canvas.drawLine(Offset(x, base - 3), Offset(x, base - 3 - h + 3), paint);
    }
  }

  @override
  bool shouldRepaint(_MiniWavePainter old) =>
      old.t != t || old.playing != playing || old.color != color;
}
