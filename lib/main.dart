import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.riwave.app.audio',
    androidNotificationChannelName: 'RiWave Audio',
    androidNotificationOngoing: true,
  );
  runApp(const RiWaveApp());
}

class Song {
  final String id, title, artist, thumb;
  Song(this.id, this.title, this.artist, this.thumb);
  Map<String, dynamic> toJson() => {'id': id, 't': title, 'a': artist, 'img': thumb};
  factory Song.fromJson(Map<String, dynamic> j) => Song(j['id'] ?? '', j['t'] ?? '', j['a'] ?? '', j['img'] ?? '');
}

class RiWaveApp extends StatelessWidget {
  const RiWaveApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'RiWave',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          colorScheme: const ColorScheme.dark(primary: Colors.greenAccent),
          scaffoldBackgroundColor: const Color(0xFF101214),
        ),
        home: const HomeScreen(),
      );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _player = AudioPlayer();
  final _yt = YoutubeExplode();
  final _searchCtrl = TextEditingController();
  final _chips = ['Trending Hindi Songs', 'Top Punjabi Songs', 'Bollywood Lo-Fi', 'Workout Phonk', 'Global Hits'];
  int _tab = 0, _qIdx = -1;
  String _chip = 'Trending Hindi Songs', _info = '';
  List<Song> _trending = [], _results = [], _queue = [];
  Map<String, List<Song>> _playlists = {'Favorites': []};
  Song? _now;
  bool _loadingList = false, _loadingAudio = false;

  @override
  void initState() {
    super.initState();
    _loadPl();
    _fetch(_chip, true);
    _player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed && !_loadingAudio) _skip(1);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    _yt.close();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPl() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('riwave_pl');
    if (raw == null) return;
    final dec = jsonDecode(raw) as Map<String, dynamic>;
    final m = {for (var e in dec.entries) e.key: (e.value as List).map((x) => Song.fromJson(x)).toList()};
    if (mounted && m.isNotEmpty) setState(() => _playlists = m);
  }

  Future<void> _savePl() async {
    final p = await SharedPreferences.getInstance();
    final d = _playlists.map((k, v) => MapEntry(k, v.map((s) => s.toJson()).toList()));
    await p.setString('riwave_pl', jsonEncode(d));
  }

  Future<void> _fetch(String q, bool isTrend) async {
    if (q.trim().isEmpty) return;
    setState(() => _loadingList = true);
    try {
      final res = await _yt.search.search('$q audio');
      final list = res.take(20).map((v) => Song(v.id.value, v.title, v.author, v.thumbnails.lowResUrl)).toList();
      if (mounted) setState(() => isTrend ? _trending = list : _results = list);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Network slow hai, retry karo')));
    } finally {
      if (mounted) setState(() => _loadingList = false);
    }
  }

  Future<void> _play(Song s, List<Song> list, int i) async {
    setState(() {
      _queue = List.from(list);
      _qIdx = i;
      _now = s;
      _loadingAudio = true;
      _info = 'Loading...';
    });
    try {
      final m = await _yt.videos.streams.getManifest(s.id, ytClients: [YoutubeApiClient.androidVr, YoutubeApiClient.safari]);
      final audios = m.audioOnly.toList()..sort((a, b) => a.bitrate.bitsPerSecond.compareTo(b.bitrate.bitsPerSecond));
      final low = audios.first;
      await _player.setAudioSource(AudioSource.uri(low.url, tag: MediaItem(id: s.id, title: s.title, artist: s.artist, artUri: Uri.tryParse(s.thumb))));
      _player.play();
      if (mounted) setState(() => _info = '${(low.bitrate.bitsPerSecond / 1000).round()} kbps • Low Data');
    } catch (_) {
      if (mounted) setState(() => _info = 'Retry karo');
    } finally {
      if (mounted) setState(() => _loadingAudio = false);
    }
  }

  void _skip(int step) {
    if (_queue.isEmpty) return;
    final i = (_qIdx + step + _queue.length) % _queue.length;
    _play(_queue[i], _queue, i);
  }
  void _addSheet(Song s) {
    showModalBottomSheet(
      context: context,
      builder: (_) => ListView(
        shrinkWrap: true,
        children: _playlists.keys.map((n) => ListTile(
          leading: const Icon(Icons.playlist_add),
          title: Text(n),
          onTap: () {
            if (!_playlists[n]!.any((x) => x.id == s.id)) {
              setState(() => _playlists[n]!.add(s));
              _savePl();
            }
            Navigator.pop(context);
          },
        )).toList(),
      ),
    );
  }

  void _newPlDialog() {
    final c = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Nayi Playlist'),
        content: TextField(controller: c, decoration: const InputDecoration(hintText: 'Naam likhein')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final n = c.text.trim();
              if (n.isNotEmpty && !_playlists.containsKey(n)) {
                setState(() => _playlists[n] = []);
                _savePl();
              }
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Widget _songList(List<Song> list, {String? pl}) {
    if (_loadingList) return const Center(child: CircularProgressIndicator());
    if (list.isEmpty) return const Center(child: Text('Koi gaana nahi mila'));
    return ListView.builder(
      itemCount: list.length,
      itemBuilder: (_, i) {
        final s = list[i];
        final active = _now?.id == s.id;
        return ListTile(
          leading: Image.network(s.thumb, width: 46, height: 46, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.music_note)),
          title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: active ? Colors.greenAccent : Colors.white)),
          subtitle: Text(s.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: pl == null
              ? IconButton(icon: const Icon(Icons.playlist_add), onPressed: () => _addSheet(s))
              : IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: () { setState(() => _playlists[pl]!.removeAt(i)); _savePl(); }),
          onTap: () => _play(s, list, i),
        );
      },
    );
  }

  Widget _body() {
    if (_tab == 0) {
      return Column(children: [
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: _chips.map((c) => Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(label: Text(c), selected: _chip == c, onSelected: (_) { setState(() => _chip = c); _fetch(c, true); }),
            )).toList(),
          ),
        ),
        Expanded(child: _songList(_trending)),
      ]);
    }
    if (_tab == 1) {
      return Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            controller: _searchCtrl,
            onSubmitted: (q) => _fetch(q, false),
            decoration: InputDecoration(
              hintText: 'Song search karein...',
              filled: true,
              suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: () => _fetch(_searchCtrl.text, false)),
            ),
          ),
        ),
        Expanded(child: _songList(_results)),
      ]);
    }
    final names = _playlists.keys.toList();
    return Column(children: [
      Padding(padding: const EdgeInsets.all(8), child: FilledButton.icon(onPressed: _newPlDialog, icon: const Icon(Icons.add), label: const Text('Nayi Playlist'))),
      Expanded(
        child: ListView.builder(
          itemCount: names.length,
          itemBuilder: (_, i) {
            final n = names[i], songs = _playlists[n]!;
            return ExpansionTile(
              title: Text('$n (${songs.length})'),
              children: [SizedBox(height: songs.isEmpty ? 60 : (songs.length * 70.0).clamp(70, 300), child: _songList(songs, pl: n))],
            );
          },
        ),
      ),
    ]);
  }

  Widget _mini() {
    if (_now == null) return const SizedBox.shrink();
    return Container(
      color: const Color(0xFF1C2024),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(_now!.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('${_now!.artist} • $_info', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        ])),
        IconButton(icon: const Icon(Icons.skip_previous), onPressed: () => _skip(-1)),
        StreamBuilder<bool>(
          stream: _player.playingStream,
          builder: (_, snap) {
            final p = snap.data ?? false;
            return IconButton(icon: Icon(p ? Icons.pause_circle : Icons.play_circle, size: 32, color: Colors.greenAccent), onPressed: () => p ? _player.pause() : _player.play());
          },
        ),
        IconButton(icon: const Icon(Icons.skip_next), onPressed: () => _skip(1)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('RiWave')),
        body: _body(),
        bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
          _mini(),
          NavigationBar(selectedIndex: _tab, onDestinationSelected: (i) => setState(() => _tab = i), destinations: const [
            NavigationDestination(icon: Icon(Icons.whatshot), label: 'Trending'),
            NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
            NavigationDestination(icon: Icon(Icons.library_music), label: 'Playlists'),
          ]),
        ]),
      );
}
