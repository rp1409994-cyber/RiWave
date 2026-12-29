import 'dart:io';
import 'downloads.dart';
import 'saavn_play.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'saavn.dart';

String fmtDur(Duration d) => '${d.inMinutes.remainder(60).toString().padLeft(2, '0')}:${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';

class Song {
  final String id, title, artist, thumb;
  final int dur;
  const Song({required this.id, required this.title, required this.artist, required this.thumb, this.dur = 0});
  Map<String, dynamic> toJson() => {'id': id, 't': title, 'a': artist, 'img': thumb, 'd': dur};
  factory Song.fromJson(Map j) => Song(
      id: (j['id'] ?? '').toString(),
      title: (j['t'] ?? 'Unknown').toString(),
      artist: (j['a'] ?? '').toString(),
      thumb: (j['img'] ?? '').toString(),
      dur: j['d'] is int ? j['d'] as int : int.tryParse('${j['d']}') ?? 0);
}

class MusicHub extends ChangeNotifier {
  final eq = AndroidEqualizer();
  final loudness = AndroidLoudnessEnhancer();
  late final AudioPlayer player = Platform.isAndroid ? AudioPlayer(audioPipeline: AudioPipeline(androidAudioEffects: [eq, loudness])) : AudioPlayer();
  List<Song> queue = [], liked = [];
  Map<String, List<Song>> playlists = {};
  int index = -1, _req = 0;
  bool loading = false, loopOne = false, shuffle = false;
  String? error;
  Song? get current => (index >= 0 && index < queue.length) ? queue[index] : null;

  MusicHub() {
    _load();
    player.playerStateStream.listen((s) { if (s.processingState == ProcessingState.completed && !loopOne) next(); notifyListeners(); });
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final l = p.getString('rw_liked');
    if (l != null) liked = (jsonDecode(l) as List).map((e) => Song.fromJson(e as Map)).toList();
    final pl = p.getString('rw_playlists');
    if (pl != null) playlists = (jsonDecode(pl) as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as List).map((e) => Song.fromJson(e as Map)).toList()));
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('rw_liked', jsonEncode(liked.map((e) => e.toJson()).toList()));
    await p.setString('rw_playlists', jsonEncode(playlists.map((k, v) => MapEntry(k, v.map((e) => e.toJson()).toList()))));
  }

  Future<List<Song>> search(String q) async {
    final res = await saavnSearch(q);
    return res.map((j) => Song.fromJson(j as Map)).toList();
  }

  Future<void> playQueue(List<Song> list, int i) async { queue = List<Song>.from(list); index = i; await _play(); }
  Future<void> retry() async => current != null ? _play() : null;

  Future<void> _play() async {
    final song = current;
    if (song == null) return;
    final req = ++_req;
    loading = true; error = null; notifyListeners();
    try {
      await player.stop();
      final tag = MediaItem(id: song.id, title: song.title, artist: song.artist, artUri: Uri.tryParse(song.thumb));
      final local = await DownloadMgr.instance.filePath(song.id);
      if (req != _req) return;
      if (local != null) {
        await player.setAudioSource(AudioSource.file(local, tag: tag));
      } else {
        final url = await saavnStreamUrl(song.id, song.title);
        if (req != _req) return;
        await playSaavnUrl(player, url, song.id, tag, () => req != _req);
      }
      if (req != _req) return;
      loading = false; notifyListeners();
      await player.play();
    } catch (e) {
      if (req != _req) return;
      loading = false; error = 'Play nahi hua: ${e.toString().replaceAll("Exception: ", "")}'; notifyListeners();
    }
  }

  Future<void> togglePlay() async {
    if (loading) return;
    if (player.playing) { await player.pause(); }
    else if (player.processingState == ProcessingState.idle && current != null) { await _play(); }
    else { await player.play(); }
  }

  Future<void> next() async { if (queue.isEmpty) return; index = (shuffle && queue.length > 1) ? (DateTime.now().microsecondsSinceEpoch % queue.length) : (index + 1) % queue.length; await _play(); }
  Future<void> prev() async { if (queue.isEmpty) return; if (player.position.inSeconds > 3) { await player.seek(Duration.zero); return; } index = (index - 1 + queue.length) % queue.length; await _play(); }
  Future<void> seekBy(int sec) async { final d = player.duration ?? Duration.zero; var t = player.position + Duration(seconds: sec); if (t < Duration.zero) t = Duration.zero; if (d > Duration.zero && t > d) t = d; await player.seek(t); }
  Future<void> toggleLoop() async { loopOne = !loopOne; await player.setLoopMode(loopOne ? LoopMode.one : LoopMode.off); notifyListeners(); }
  void toggleShuffle() { shuffle = !shuffle; notifyListeners(); }
  bool isLiked(String id) => liked.any((s) => s.id == id);
  Future<void> toggleLike(Song s) async { isLiked(s.id) ? liked.removeWhere((x) => x.id == s.id) : liked.insert(0, s); await _save(); notifyListeners(); }
  Future<void> createPlaylist(String n) async { final c = n.trim(); if (c.isEmpty || playlists.containsKey(c)) return; playlists[c] = []; await _save(); notifyListeners(); }
  Future<void> addToPlaylist(String n, Song s) async { final l = playlists[n]; if (l == null || l.any((x) => x.id == s.id)) return; l.add(s); await _save(); notifyListeners(); }
  Future<void> deletePlaylist(String n) async { playlists.remove(n); await _save(); notifyListeners(); }
}
