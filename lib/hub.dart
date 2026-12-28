import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

String fmtDur(Duration d) {
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$m:$s';
}

class Song {
  final String id, title, artist, thumb;
  final int dur;
  const Song({required this.id, required this.title, required this.artist, required this.thumb, this.dur = 0});
  Map<String, dynamic> toJson() => {'id': id, 't': title, 'a': artist, 'img': thumb, 'd': dur};
  factory Song.fromJson(Map<String, dynamic> j) => Song(
      id: j['id'] ?? '', title: j['t'] ?? 'Unknown', artist: j['a'] ?? '', thumb: j['img'] ?? '', dur: j['d'] ?? 0);
}

class MusicHub extends ChangeNotifier {
  final player = AudioPlayer();
  final yt = YoutubeExplode();
  List<Song> queue = [], liked = [];
  Map<String, List<Song>> playlists = {};
  int index = -1, _req = 0;
  bool loading = false, loopOne = false, shuffle = false;
  String? error;

  Song? get current => (index >= 0 && index < queue.length) ? queue[index] : null;

  MusicHub() {
    _load();
    player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed && !loopOne) next();
      notifyListeners();
    });
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final l = p.getString('rw_liked');
    if (l != null) liked = (jsonDecode(l) as List).map((e) => Song.fromJson(e)).toList();
    final pl = p.getString('rw_playlists');
    if (pl != null) {
      playlists = (jsonDecode(pl) as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, (v as List).map((e) => Song.fromJson(e)).toList()));
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('rw_liked', jsonEncode(liked.map((e) => e.toJson()).toList()));
    await p.setString('rw_playlists', jsonEncode(playlists.map((k, v) => MapEntry(k, v.map((e) => e.toJson()).toList()))));
  }

  Future<List<Song>> search(String q) async {
    final res = await yt.search.search(q);
    return res.take(20).map((v) => Song(
        id: v.id.value, title: v.title, artist: v.author,
        thumb: v.thumbnails.highResUrl, dur: v.duration?.inSeconds ?? 0)).toList();
  }

  Future<void> playQueue(List<Song> list, int i) async {
    queue = List<Song>.from(list);
    index = i;
    await _play();
  }

  Future<void> retry() async => current != null ? _play() : null;

  Future<void> _play() async {
    final song = current;
    if (song == null) return;
    final req = ++_req;
    loading = true;
    error = null;
    notifyListeners();
    try {
      await player.stop();
      final m = await yt.videos.streamsClient.getManifest(song.id);
      if (req != _req) return;
      final audios = m.audioOnly.toList()..sort((a, b) => a.bitrate.bitsPerSecond.compareTo(b.bitrate.bitsPerSecond));
      final mp4 = audios.where((s) => s.container.name.toLowerCase() == 'mp4').toList();
      final StreamInfo? pick = mp4.isNotEmpty ? mp4.first : (audios.isNotEmpty ? audios.first : (m.muxed.isNotEmpty ? m.muxed.first : null));
      if (pick == null) throw Exception('Audio stream nahi mila');
      final tag = MediaItem(id: song.id, title: song.title, artist: song.artist, artUri: Uri.tryParse(song.thumb));
      try {
        await player.setAudioSource(AudioSource.uri(pick.url, headers: const {'User-Agent': 'Mozilla/5.0 (Linux; Android 13)'}, tag: tag));
      } catch (_) {
        if (req != _req) return;
        final f = File('${Directory.systemTemp.path}/rw_${song.id}.m4a');
        if (!await f.exists() || await f.length() == 0) {
          final sink = f.openWrite();
          await for (final c in yt.videos.streamsClient.get(pick)) {
            if (req != _req) { await sink.close(); return; }
            sink.add(c);
          }
          await sink.flush();
          await sink.close();
        }
        if (req != _req) return;
        await player.setAudioSource(AudioSource.file(f.path, tag: tag));
      }
      if (req != _req) return;
      loading = false;
      notifyListeners();
      await player.play();
    } catch (e) {
      if (req != _req) return;
      loading = false;
      error = 'Play nahi hua: ${e.toString().replaceAll("Exception: ", "")}';
      notifyListeners();
    }
  }

  Future<void> togglePlay() async {
    if (loading) return;
    if (player.playing) { await player.pause(); }
    else if (player.processingState == ProcessingState.idle && current != null) { await _play(); }
    else { await player.play(); }
  }

  Future<void> next() async {
    if (queue.isEmpty) return;
    index = (shuffle && queue.length > 1) ? (DateTime.now().microsecondsSinceEpoch % queue.length) : (index + 1) % queue.length;
    await _play();
  }

  Future<void> prev() async {
    if (queue.isEmpty) return;
    if (player.position.inSeconds > 3) { await player.seek(Duration.zero); return; }
    index = (index - 1 + queue.length) % queue.length;
    await _play();
  }

  Future<void> seekBy(int sec) async {
    final d = player.duration ?? Duration.zero;
    var t = player.position + Duration(seconds: sec);
    if (t < Duration.zero) t = Duration.zero;
    if (d > Duration.zero && t > d) t = d;
    await player.seek(t);
  }

  Future<void> toggleLoop() async { loopOne = !loopOne; await player.setLoopMode(loopOne ? LoopMode.one : LoopMode.off); notifyListeners(); }
  void toggleShuffle() { shuffle = !shuffle; notifyListeners(); }
  bool isLiked(String id) => liked.any((s) => s.id == id);
  Future<void> toggleLike(Song s) async { isLiked(s.id) ? liked.removeWhere((x) => x.id == s.id) : liked.insert(0, s); await _save(); notifyListeners(); }
  Future<void> createPlaylist(String n) async { final c = n.trim(); if (c.isEmpty || playlists.containsKey(c)) return; playlists[c] = []; await _save(); notifyListeners(); }
  Future<void> addToPlaylist(String n, Song s) async { final l = playlists[n]; if (l == null || l.any((x) => x.id == s.id)) return; l.add(s); await _save(); notifyListeners(); }
  Future<void> deletePlaylist(String n) async { playlists.remove(n); await _save(); notifyListeners(); }
}
