import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'hub.dart';
import 'lang.dart';
import 'player.dart';
import 'saavn.dart';
import 'share_song.dart';

const _dlUa = 'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36';

class DownloadMgr extends ChangeNotifier {
  static final instance = DownloadMgr._();
  DownloadMgr._();

  List<Song> songs = [];
  final Map<String, double> progress = {};
  final Map<String, int> sizes = {};
  Directory? _dir;
  String? lastError;

  String _safe(String id) => id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  Future<Directory> _getDir() async {
    if (_dir != null) return _dir!;
    final base = await getApplicationDocumentsDirectory();
    final d = Directory('${base.path}/riwave_dl');
    if (!await d.exists()) await d.create(recursive: true);
    _dir = d;
    return d;
  }

  Future<String?> filePath(String id) async {
    final d = await _getDir();
    final f = File('${d.path}/rw_${_safe(id)}.m4a');
    if (await f.exists() && await f.length() > 10000) return f.path;
    return null;
  }

  bool isDownloaded(String id) => songs.any((s) => s.id == id);
  bool isDownloading(String id) => progress.containsKey(id);

  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('rw_downloads');
    final d = await _getDir();
    if (raw != null) {
      final list = (jsonDecode(raw) as List).map((e) => Song.fromJson(e as Map)).toList();
      final valid = <Song>[];
      for (final s in list) {
        final f = File('${d.path}/rw_${_safe(s.id)}.m4a');
        if (await f.exists() && await f.length() > 10000) {
          valid.add(s);
          sizes[s.id] = await f.length();
        }
      }
      songs = valid;
      await _save();
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('rw_downloads', jsonEncode(songs.map((e) => e.toJson()).toList()));
  }

  Future<String?> _pickUrl(String auth) async {
    final p = Uri.tryParse(auth)?.path ?? '';
    final list = [
      auth,
      if (p.isNotEmpty) 'https://aac.saavncdn.com$p',
      if (p.isNotEmpty) 'https://aac.saavncdn.com${p.replaceAll('_96.', '_160.')}',
      if (p.isNotEmpty) 'https://h.saavncdn.com$p',
    ];
    for (final raw in list) {
      final u = raw.replaceFirst('http://', 'https://');
      final hc = HttpClient()..connectionTimeout = const Duration(seconds: 8);
      try {
        final rq = await hc.getUrl(Uri.parse(u));
        rq.headers.set('User-Agent', _dlUa);
        rq.headers.set('Referer', 'https://www.jiosaavn.com/');
        rq.headers.set('Range', 'bytes=0-1023');
        final rs = await rq.close();
        final ct = (rs.headers.contentType?.mimeType ?? '').toLowerCase();
        if ((rs.statusCode == 200 || rs.statusCode == 206) && !ct.contains('html') && !ct.contains('xml')) {
          var cur = Uri.parse(u);
          for (final r in rs.redirects) { cur = cur.resolveUri(r.location); }
          return cur.toString().replaceFirst('http://', 'https://');
        }
      } catch (_) {} finally { hc.close(force: true); }
    }
    return auth.replaceFirst('http://', 'https://');
  }

  Future<bool> download(Song s) async {
    if (isDownloading(s.id)) return false;
    final existing = await filePath(s.id);
    if (existing != null) {
      if (!isDownloaded(s.id)) {
        songs.insert(0, s);
        sizes[s.id] = await File(existing).length();
        await _save();
        notifyListeners();
      }
      return true;
    }
    lastError = null;
    progress[s.id] = -1;
    notifyListeners();
    final d = await _getDir();
    final part = File('${d.path}/rw_${_safe(s.id)}.part');
    final dest = File('${d.path}/rw_${_safe(s.id)}.m4a');
    final hc = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final auth = await saavnStreamUrl(s.id, s.title);
      final url = await _pickUrl(auth);
      if (url == null) throw Exception('Link nahi mila');
      final rq = await hc.getUrl(Uri.parse(url));
      rq.headers.set('User-Agent', _dlUa);
      rq.headers.set('Referer', 'https://www.jiosaavn.com/');
      final rs = await rq.close();
      if (rs.statusCode < 200 || rs.statusCode >= 400) throw Exception('HTTP ${rs.statusCode}');
      final total = rs.contentLength;
      var got = 0;
      var lastTick = 0;
      final sink = part.openWrite();
      await for (final ch in rs) {
        sink.add(ch);
        got += ch.length;
        if (total > 0 && got - lastTick > 32768) {
          lastTick = got;
          progress[s.id] = (got / total).clamp(0.0, 0.99);
          notifyListeners();
        }
      }
      await sink.flush();
      await sink.close();
      final len = await part.length();
      if (len <= 10000) throw Exception('File adhuri rahi');
      if (await dest.exists()) await dest.delete();
      await part.rename(dest.path);
      songs.removeWhere((x) => x.id == s.id);
      songs.insert(0, s);
      sizes[s.id] = len;
      await _save();
      progress.remove(s.id);
      notifyListeners();
      return true;
    } catch (e) {
      if (await part.exists()) await part.delete();
      lastError = e.toString().replaceAll('Exception: ', '');
      progress.remove(s.id);
      notifyListeners();
      return false;
    } finally {
      hc.close(force: true);
    }
  }

  Future<void> remove(String id) async {
    final d = await _getDir();
    final f = File('${d.path}/rw_${_safe(id)}.m4a');
    if (await f.exists()) await f.delete();
    songs.removeWhere((s) => s.id == id);
    sizes.remove(id);
    await _save();
    notifyListeners();
  }

  static String fmtSize(int bytes) {
    if (bytes >= 1048576) return '${(bytes / 1048576).toStringAsFixed(1)} MB';
    return '${(bytes / 1024).round()} KB';
  }
}

class DownloadBtn extends StatelessWidget {
  final Song song;
  const DownloadBtn({super.key, required this.song});

  @override
  Widget build(BuildContext context) {
    final mgr = DownloadMgr.instance;
    return AnimatedBuilder(
      animation: mgr,
      builder: (_, __) {
        final p = mgr.progress[song.id];
        if (p != null) {
          return IconButton(
            onPressed: null,
            icon: SizedBox(
              width: 22, height: 22,
              child: CircularProgressIndicator(value: p >= 0 ? p : null, strokeWidth: 2.5, color: const Color(0xFF38BDF8)),
            ),
          );
        }
        final saved = mgr.isDownloaded(song.id);
        return IconButton(
          tooltip: saved ? 'Offline Saved' : 'Download Offline',
          icon: Icon(saved ? Icons.download_done_rounded : Icons.download_rounded, color: saved ? const Color(0xFF22C55E) : Colors.white70),
          onPressed: () async {
            if (saved) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(langHi.value ? 'Offline saved hai!' : 'Already saved offline!')));
              return;
            }
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(langHi.value ? 'Download shuru...' : 'Downloading offline...'), duration: const Duration(seconds: 1)));
            final ok = await mgr.download(song);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(ok ? (langHi.value ? 'Offline save ho gaya!' : 'Saved for offline play!') : 'Download failed: ${mgr.lastError ?? "Check internet"}'),
            ));
          },
        );
      },
    );
  }
}

class DownloadsTab extends StatelessWidget {
  final MusicHub hub;
  const DownloadsTab({super.key, required this.hub});

  @override
  Widget build(BuildContext context) {
    final mgr = DownloadMgr.instance;
    return SafeArea(
      child: AnimatedBuilder(
        animation: mgr,
        builder: (_, __) {
          final totalBytes = mgr.sizes.values.fold<int>(0, (a, b) => a + b);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(children: [
                  Text(langHi.value ? 'ऑफ़लाइन डाउनलोड्स' : 'Offline Downloads', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  if (mgr.songs.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xFF182235), borderRadius: BorderRadius.circular(20)),
                      child: Text('${mgr.songs.length} • ${DownloadMgr.fmtSize(totalBytes)}', style: const TextStyle(fontSize: 12, color: Color(0xFF38BDF8))),
                    ),
                ]),
              ),
              if (mgr.songs.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0284C7)),
                    onPressed: () { hub.playQueue(mgr.songs, 0); openPlayer(context, hub); },
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(langHi.value ? 'सभी ऑफ़लाइन चलाएं' : 'Play All Offline'),
                  ),
                ),
              Expanded(
                child: mgr.songs.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.offline_pin_outlined, size: 58, color: Colors.white24),
                            const SizedBox(height: 12),
                            Text(
                              langHi.value ? 'अभी कोई ऑफ़लाइन गाना नहीं है।\nप्लेयर में Download आइकन दबाकर अनलिमिटेड गाने सेव करें।' : 'No offline songs yet.\nTap the Download icon in the player to save unlimited songs.',
                              textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60, fontSize: 14),
                            ),
                          ]),
                        ),
                      )
                    : ListView.builder(
                        itemCount: mgr.songs.length,
                        itemBuilder: (_, i) {
                          final s = mgr.songs[i];
                          final sz = mgr.sizes[s.id] ?? 0;
                          return ListTile(
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(s.thumb, width: 48, height: 48, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(width: 48, height: 48, color: const Color(0xFF182235), child: const Icon(Icons.music_note_rounded, color: Color(0xFF38BDF8)))),
                            ),
                            title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text('${s.artist} • ${DownloadMgr.fmtSize(sz)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                            onTap: () { hub.playQueue(mgr.songs, i); openPlayer(context, hub); },
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              IconButton(icon: const Icon(Icons.share_rounded, size: 20, color: Colors.white70), onPressed: () => shareSongSheet(context, s)),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Colors.redAccent),
                                onPressed: () async {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (c) => AlertDialog(
                                      backgroundColor: const Color(0xFF141923),
                                      title: Text(langHi.value ? 'गाना हटाएं?' : 'Delete download?'),
                                      content: Text(s.title),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                                        FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.redAccent), onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
                                      ],
                                    ),
                                  );
                                  if (ok == true) await mgr.remove(s.id);
                                },
                              ),
                            ]),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
