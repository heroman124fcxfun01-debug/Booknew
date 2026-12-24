import 'features/extensions/state/ext_audio_player.dart';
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
import 'features/library/screens/library_hub_screen.dart';
import 'features/settings/screens/settings_hub_screen.dart';

import 'features/library/state/library_controller.dart';
import 'features/library/widgets/library_book_cover.dart';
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
import 'core/widgets/liquid_glass.dart';
import 'core/widgets/floating_bottom_nav_bar.dart';
import 'core/widgets/hanging_sign.dart';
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
        navigatorObservers: [_UnfocusObserver()],
        builder: (context, child) {
          // Chạm ra ngoài ô nhập thì hạ bàn phím xuống.
          final scaled = GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: BookIntro(child: AppScale(child: child!)),
          );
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

/// Mở hoặc đóng bảng/hộp thoại/trang thì hạ bàn phím: Flutter hay trả con trỏ về
/// ô tìm kiếm cũ sau khi đóng, làm bàn phím tự bật lại.
class _UnfocusObserver extends NavigatorObserver {
  void _drop() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  // Có trang/hộp thoại mới mở sau đó (ví dụ hộp nhập tên sau khi đóng menu)
  // thì không được giật con trỏ của nó.
  int _pushes = 0;

  void _dropAfterTransition() {
    _drop();
    final mark = _pushes;
    for (final ms in const [60, 400]) {
      Future<void>.delayed(const Duration(milliseconds: 1) * ms, () {
        if (mark == _pushes) _drop();
      });
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _pushes++;
    _drop();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _dropAfterTransition();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _dropAfterTransition();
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
              // Cleanbook (hiện trước) và Cộng đồng.
              CleanbookHomeScreen(
                modeSwitch: const SizedBox.shrink(),
                controller: cleanbook,
                isDarkMode: lib.isDarkMode,
                onToggleDarkMode: () => lib.setDarkMode(!lib.isDarkMode),
                onOpenLibraryTab: () =>
                    setState(() => _selectedTab = AppMainTab.bookLibrary),
                onOpenLibraryBook: _openLibraryBookById,
                communitySection: WdeScreen(
                  controller: widget.wdeController,
                  onOpenLibraryBook: _openLibraryBookById,
                  embedded: true,
                ),
              ),

              // Thư viện: chính + mở rộng, chuyển bằng viên thuốc phía trên.
              LibraryHubScreen(
                main: (modeSwitch) => BookLibraryScreen(
                  controller: lib,
                  cleanbookController: cleanbook,
                  cloudSyncController: widget.cloudSyncController,
                  modeSwitch: modeSwitch,
                ),
                extended: (modeSwitch) => ExtHubScreen(
                    library: lib, embedded: true, modeSwitch: modeSwitch),
              ),

              // Studio: mục lớn riêng.
              SafeArea(
                bottom: false,
                child: ListView(
                  padding: const EdgeInsets.only(top: 10, bottom: 120),
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Align(
                          alignment: Alignment.centerLeft,
                          child: HangingSign(text: 'Studio')),
                    ),
                    StudioScreen(
                        controller: widget.studioController, embedded: true),
                  ],
                ),
              ),

              // Cài đặt chung.
              SettingsHubScreen(
                library: lib,
                cleanbook: cleanbook,
                cloudSync: widget.cloudSyncController,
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
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // Dock nằm giữa; có sách thì co sang trái nhường chỗ
                        // cho hình tròn bìa sách ở bên phải.
                        Expanded(
                          child: FloatingBottomNavBar(
                            selectedTab: _selectedTab,
                            onSelectTab: (tab) {
                              widget.studioController.stopAmbientPreview();
                              setState(() => _selectedTab = tab);
                            },
                          ),
                        ),
                        ListenableBuilder(
                          listenable: ExtAudioPlayer.instance,
                          builder: (context, disc) => Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              // Chỉ hiện lúc sách nói Kho mở rộng đang phát;
                              // bấm là dừng hẳn và ẩn đi.
                              if (ExtAudioPlayer.instance.playing)
                                SafeArea(
                                  top: false,
                                  left: false,
                                  bottom: false,
                                  // Cùng lề phải với đĩa nhạc để nằm thẳng cột.
                                  child: Padding(
                                  padding: const EdgeInsets.only(
                                      bottom: 3, right: 16),
                                  child: GestureDetector(
                                    onTap: ExtAudioPlayer.instance.stop,
                                    child: Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .surface,
                                        border: Border.all(
                                            color: const Color(0xFF111118),
                                            width: 2),
                                      ),
                                      child: const Icon(
                                          Icons.play_arrow_rounded,
                                          size: 24),
                                    ),
                                  ),
                                  ),
                                ),
                              disc!,
                            ],
                          ),
                          child: AnimatedSize(
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.centerRight,
                          child: book == null
                              ? const SizedBox(width: 0, height: 0)
                              : _BookDisc(
                                  book: book,
                                  playing: session.active &&
                                      session.controller!.isPlaying,
                                  onOpen: () => _openLibraryBookById(book.id),
                                ),
                        ),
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

/// Hình tròn bìa sách bên phải dock, cao bằng dock. Đang nghe thì bìa quay
/// chậm; bấm vào để mở giao diện đọc sách (bật/tắt nghe ở đó).
class _BookDisc extends StatefulWidget {
  const _BookDisc({
    required this.book,
    required this.playing,
    required this.onOpen,
  });

  final LibraryBook book;
  final bool playing;
  final VoidCallback onOpen;

  @override
  State<_BookDisc> createState() => _BookDiscState();
}

class _BookDiscState extends State<_BookDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
      vsync: this, duration: const Duration(seconds: 14));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _spin.repeat();
  }

  @override
  void didUpdateWidget(_BookDisc old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!widget.playing && _spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final onOpen = widget.onOpen;
    // Cùng khung đệm với dock để hai bên thẳng hàng.
    return SafeArea(
      top: false,
      left: false,
      child: Padding(
        padding: const EdgeInsets.only(right: 16, bottom: 11.5),
        child: SizedBox(
          width: 50,
          height: 50,
          child: Stack(
            children: [
              GestureDetector(
                onTap: onOpen,
                behavior: HitTestBehavior.opaque,
                child: GlassSurface(
                  circle: true,
                  width: 50,
                  height: 50,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Bìa nằm trong lòng giọt kính, chừa viền dày như thấu kính.
                      Padding(
                        padding: const EdgeInsets.all(3.5),
                        child: RotationTransition(
                          turns: _spin,
                          child: ClipOval(
                          child: LibraryBookCoverThumbnail(
                            title: book.title,
                            author: book.author,
                            coverPath: book.coverPath,
                            coverTemplateKey: book.coverTemplateKey,
                            coverAccentArgb: book.coverAccentArgb,
                            width: 43,
                            height: 43,
                            cornerRadius: 0,
                          ),
                        ),
                        ),
                      ),
                      // Mặt kính cong: vệt sáng phía trên, bóng nhẹ dưới, viền sáng hai tông.
                      const IgnorePointer(
                        child: CustomPaint(painter: _DropGlassPainter()),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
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

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.index);
    final cur = widget.index;
    // Luôn cùng một cấu trúc cây (Stack + KeyedSubtree + Offstage + Opacity +
    // FractionalTranslation) kể cả khi đứng yên: đổi cấu trúc sẽ dựng lại các
    // màn hình, hủy trạng thái của chúng (và cắt giọng đang nghe ở nền).
    final slide = CurvedAnimation(parent: _anim, curve: const _CurtainCurve());
    final fadeOld = CurvedAnimation(
        parent: _anim, curve: const Interval(0, 0.6, curve: Curves.easeIn));
    // Trang mới nằm trên cùng.
    final order = [
      for (var i = 0; i < widget.children.length; i++)
        if (i != cur) i,
      cur,
    ];
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        final done = _anim.isCompleted;
        return Stack(
        fit: StackFit.expand,
        children: [
          for (final i in order)
            KeyedSubtree(
              key: ValueKey('tab$i'),
              child: Offstage(
                offstage: i != cur && (done || i != _from),
                child: !_visited.contains(i)
                    ? const SizedBox.shrink()
                    : Opacity(
                        opacity: i == cur || done ? 1 : 1 - fadeOld.value,
                        child: FractionalTranslation(
                          translation: i == cur && !done
                              ? Offset(0, -_dir * (1 - slide.value))
                              : Offset.zero,
                          child: widget.children[i],
                        ),
                      ),
              ),
            ),
        ],
      );
      },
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


/// Lớp kính cong phủ lên hình tròn bìa để trông như một giọt nước.
class _DropGlassPainter extends CustomPainter {
  const _DropGlassPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: r);
    // Bóng trong: tối dần về mép dưới-phải, cho giọt có độ dày.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.05,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: 0.28),
          ],
          stops: const [0.62, 1.0],
        ).createShader(rect),
    );
    // Vệt sáng cong phía trên.
    final glint = Rect.fromLTWH(
        c.dx - r * 0.62, c.dy - r * 0.9, r * 1.24, r * 0.7);
    canvas.drawOval(
      glint,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.7),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(glint),
    );
    // Điểm sáng nhỏ ở dưới như ánh sáng xuyên qua giọt.
    canvas.drawCircle(
      Offset(c.dx + r * 0.38, c.dy + r * 0.55),
      r * 0.1,
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );
    // Viền sáng hai tông.
    canvas.drawCircle(
      c,
      r - 0.8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.95),
            Colors.white.withValues(alpha: 0.15),
            Colors.white.withValues(alpha: 0.7),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _DropGlassPainter old) => false;
}
