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
import 'core/widgets/vinyl_disc.dart';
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

  void _openLibraryBookById(String? bookId) {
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
                // Dock luôn nằm yên một chỗ; đĩa nhạc nhỏ nổi phía trên, góc phải.
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _VinylSlot(
                      book: book,
                      playing: session.active && session.controller!.isPlaying,
                      onTap: _openLibraryBookById,
                    ),
                    FloatingBottomNavBar(
                      selectedTab: _selectedTab,
                      onSelectTab: (tab) {
                        widget.studioController.stopAmbientPreview();
                        setState(() => _selectedTab = tab);
                      },
                    ),
                  ],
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
  });

  final LibraryBook? book;
  final bool playing;
  final ValueChanged<String> onTap;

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
          alignment: Alignment.bottomRight,
          widthFactor: 1,
          heightFactor: Curves.easeInOutCubic.transform(t),
          child: Padding(
            padding: const EdgeInsets.only(right: 26, bottom: 2),
            child: Opacity(
              opacity: t,
              child: Transform.scale(
                scale: 0.72 + 0.28 * Curves.easeOutBack.transform(t),
                // Đĩa thu nhỏ (40px), tách lớp để không vẽ lại cả màn hình.
                child: RepaintBoundary(
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: FittedBox(
                      child: VinylAudioDisc(
                        book: book,
                        playing: widget.playing,
                        onTap: () => widget.onTap(book.id),
                      ),
                    ),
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

  // Kiểu Lumia "turnstile": trang cũ lật nghiêng quanh mép trái rồi biến mất,
  // trang mới lật vào từ mép đó. Nửa đầu hiện trang cũ, nửa sau hiện trang mới.
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
    value: 1,
  );
  late int _from = widget.index;

  @override
  void didUpdateWidget(_AnimatedTabStack old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    // Đổi giữa chừng thì lật tiếp từ trang đang hiện.
    _from = _anim.isCompleted || _anim.value >= 0.5 ? old.index : _from;
    _visited.add(_from);
    _anim.forward(from: 0);
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.index);
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, child) {
        final t = _anim.value;
        // Xong thì bỏ hẳn phép biến đổi: ma trận phối cảnh còn sót sẽ làm méo
        // mọi hiệu ứng 3D bên trong (kệ sách 3D, thẻ bài).
        if (_anim.isCompleted) {
          return RepaintBoundary(
            child: IndexedStack(
              index: widget.index,
              children: [
                for (var i = 0; i < widget.children.length; i++)
                  _visited.contains(i)
                      ? widget.children[i]
                      : const SizedBox.shrink(),
              ],
            ),
          );
        }
        final outgoing = t < 0.5;
        final shown = outgoing ? _from : widget.index;
        // 0 → 1 trong mỗi nửa; trang cũ lật ra nhanh dần, trang mới chậm dần.
        final p = outgoing
            ? Curves.easeIn.transform(t * 2)
            : Curves.easeOut.transform((t - 0.5) * 2);
        final angle = outgoing ? p * 1.25 : (1 - p) * -1.25;
        final m = Matrix4.identity()
          ..setEntry(3, 2, 0.0011)
          ..rotateY(angle);
        return Opacity(
          opacity: (1 - (outgoing ? p : 1 - p) * 0.9).clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.centerLeft,
            transform: m,
            // Vẽ sẵn thành một lớp để chuyển tab chỉ việc lật lớp đó.
            child: RepaintBoundary(
              child: IndexedStack(
                index: shown,
                children: [
                  for (var i = 0; i < widget.children.length; i++)
                    _visited.contains(i)
                        ? widget.children[i]
                        : const SizedBox.shrink(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
