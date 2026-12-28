import 'dart:io';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

const _ua = 'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36';

Future<String?> _check(String raw) async {
  final url = raw.replaceFirst('http://', 'https://');
  final hc = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final rq = await hc.getUrl(Uri.parse(url));
    rq.headers.set('User-Agent', _ua);
    rq.headers.set('Referer', 'https://www.jiosaavn.com/');
    rq.headers.set('Range', 'bytes=0-1023');
    final rs = await rq.close();
    final ct = (rs.headers.contentType?.mimeType ?? '').toLowerCase();
    if ((rs.statusCode == 200 || rs.statusCode == 206) && !ct.contains('html') && !ct.contains('xml')) {
      var cur = Uri.parse(url);
      for (final r in rs.redirects) { cur = cur.resolveUri(r.location); }
      return cur.toString().replaceFirst('http://', 'https://');
    }
    return null;
  } catch (_) { return null; } finally { hc.close(force: true); }
}

Future<String> _dl(String url, String id, bool Function() stop) async {
  final f = File('${Directory.systemTemp.path}/rw_$id.m4a');
  if (await f.exists() && await f.length() > 10000) return f.path;
  final hc = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final rq = await hc.getUrl(Uri.parse(url));
    rq.headers.set('User-Agent', _ua);
    rq.headers.set('Referer', 'https://www.jiosaavn.com/');
    final rs = await rq.close();
    if (rs.statusCode < 200 || rs.statusCode >= 400) throw Exception('HTTP ${rs.statusCode}');
    final sink = f.openWrite();
    await for (final ch in rs) {
      if (stop()) { await sink.close(); return ''; }
      sink.add(ch);
    }
    await sink.flush(); await sink.close();
    return f.path;
  } finally { hc.close(force: true); }
}

Future<void> playSaavnUrl(AudioPlayer player, String auth, String id, MediaItem tag, bool Function() stop) async {
  final p = Uri.tryParse(auth)?.path ?? '';
  final list = [auth, if (p.isNotEmpty) 'https://aac.saavncdn.com$p', if (p.isNotEmpty) 'https://aac.saavncdn.com${p.replaceAll('_96.', '_160.')}', if (p.isNotEmpty) 'https://h.saavncdn.com$p'];
  var picked = auth.replaceFirst('http://', 'https://');
  for (final t in list) {
    final ok = await _check(t);
    if (ok != null) { picked = ok; break; }
  }
  if (stop()) return;
  try {
    await player.setAudioSource(AudioSource.uri(Uri.parse(picked), headers: const {'User-Agent': _ua, 'Referer': 'https://www.jiosaavn.com/'}, tag: tag));
    return;
  } catch (_) {}
  final path = await _dl(picked, id, stop);
  if (!stop() && path.isNotEmpty) await player.setAudioSource(AudioSource.file(path, tag: tag));
}
