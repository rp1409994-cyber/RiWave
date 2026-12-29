import 'package:flutter/material.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'downloads.dart';
import 'hub.dart';
import 'lang.dart';
import 'player.dart';
import 'screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initLang();
  await DownloadMgr.instance.init();
  await JustAudioBackground.init(androidNotificationChannelId: 'com.riwave.app.audio', androidNotificationChannelName: 'RiWave Audio', androidNotificationOngoing: true);
  runApp(const RiWaveApp());
}

class RiWaveApp extends StatefulWidget {
  const RiWaveApp({super.key});
  @override
  State<RiWaveApp> createState() => _RiWaveAppState();
}

class _RiWaveAppState extends State<RiWaveApp> {
  final hub = MusicHub();
  int tab = 0;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: langHi,
    builder: (_, __, ___) => MaterialApp(
      title: 'RiWave', debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(scaffoldBackgroundColor: const Color(0xFF0B0E14), colorScheme: const ColorScheme.dark(primary: Color(0xFF38BDF8), surface: Color(0xFF141923))),
      home: Scaffold(
        body: IndexedStack(index: tab, children: [HomeTab(hub: hub), SearchTab(hub: hub), DownloadsTab(hub: hub), LibraryTab(hub: hub)]),
        bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
          MiniPlayer(hub: hub),
          NavigationBar(backgroundColor: const Color(0xFF10141D), indicatorColor: const Color(0xFF1E293B), selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i),
            destinations: [NavigationDestination(icon: const Icon(Icons.home_rounded), label: tr('home')), NavigationDestination(icon: const Icon(Icons.search_rounded), label: tr('search')), NavigationDestination(icon: const Icon(Icons.download_done_rounded), label: langHi.value ? 'डाउनलोड्स' : 'Downloads'), NavigationDestination(icon: const Icon(Icons.library_music_rounded), label: tr('library'))]),
        ]),
      ),
    ),
  );
}
