import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'features/cleanbook/screens/cleanbook_home_screen.dart';
import 'features/cleanbook/state/cleanbook_controller.dart';
import 'features/library/models/library_models.dart';
import 'features/library/screens/book_library_screen.dart';
import 'features/library/state/library_controller.dart';
import 'features/reader/screens/book_reader_screen.dart';
import 'features/studio/screens/studio_screen.dart';
import 'features/studio/state/studio_controller.dart';
import 'features/sync/state/cloud_sync_controller.dart';
import 'features/wde/screens/wde_screen.dart';
import 'features/wde/state/wde_controller.dart';
import 'theme/app_theme.dart';
import 'ui/widgets/floating_bottom_nav_bar.dart';
import 'ui/widgets/vinyl_disc.dart';
import 'features/reader/state/reader_audio_session.dart';
import 'features/cleanbook/models/cleanbook_models.dart';
import 'features/wde/models/wde_models.dart';
import 'services/background_keeper.dart';
import 'services/media_bridge.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  // Nhạc nền, giọng VieNeu và TTS phát chồng được, không giành nhau.
  await AudioPlayer.global.setAudioContext(AudioContext(
    android: const AudioContextAndroid(audioFocus: AndroidAudioFocus.none),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playback,
      options: const {AVAudioSessionOptions.mixWithOthers},
    ),
  ));

  final libraryController = LibraryController();
  await libraryController.initialize();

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

  runApp(BooknewApp(
    libraryController: libraryController,
    cleanbookController: cleanbookController,
    studioController: studioController,
    wdeController: wdeController,
    cloudSyncController: cloudSyncController,
  ));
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
    return AnimatedBuilder(
      animation: libraryController,
      builder: (context, _) {
        return MaterialApp(
          title: 'Booknew',
          debugShowCheckedModeBanner: false,
          // Khóa cỡ chữ hệ thống ở 1.0 như bản cũ để chữ không tràn khung.
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler:
                  MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.0),
            ),
            child: child!,
          ),
          theme: BooknewTheme.light(),
          darkTheme: BooknewTheme.dark(),
          themeMode:
              libraryController.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          home: BooknewHomeShell(
            libraryController: libraryController,
            cleanbookController: cleanbookController,
            studioController: studioController,
            wdeController: wdeController,
            cloudSyncController: cloudSyncController,
          ),
        );
      },
    );
  }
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
        MaterialPageRoute<void>(
          builder: (_) => AdvancedBookReaderScreen(
            book: targetBook,
            libraryController: widget.libraryController,
            cleanbookController: widget.cleanbookController,
          ),
        ),
      );
    });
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
        if (MediaBridge.active) {
          MediaBridge.moveToBack();
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
      body: Stack(
        children: [
          IndexedStack(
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

              // Tab 2: Complete Book Library + Advanced Reader + Cloud Sync
              BookLibraryScreen(
                controller: lib,
                cleanbookController: cleanbook,
                cloudSyncController: widget.cloudSyncController,
              ),

              // Tab 3: Complete Voice Studio Module
              StudioScreen(controller: widget.studioController),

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
              animation: ReaderAudioSession.instance,
              builder: (context, _) {
                final session = ReaderAudioSession.instance;
                final book = session.active ? session.book : null;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: FloatingBottomNavBar(
                        selectedTab: _selectedTab,
                        onSelectTab: (tab) =>
                            setState(() => _selectedTab = tab),
                      ),
                    ),
                    if (book != null)
                      SafeArea(
                        top: false,
                        left: false,
                        child: Padding(
                          padding:
                              const EdgeInsets.only(right: 14, bottom: 13.5),
                          child: VinylAudioDisc(
                            book: book,
                            playing: session.controller!.isPlaying,
                            onTap: () => _openLibraryBookById(book.id),
                          ),
                        ),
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
