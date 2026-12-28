import 'dart:io';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'yt_client.dart';

Future<bool> loadSongAudio(AudioPlayer player, String id, MediaItem tag, bool Function() cancelled) async {
  YtStream? backup;
  for (final c in ytClients) {
    final s = await fetchYtClient(id, c.$1, c.$2, c.$3, c.$4, c.$5);
    if (cancelled()) return false;
    if (s != null) {
      backup ??= s;
      try {
        await player.setAudioSource(AudioSource.uri(s.url, headers: {'User-Agent': s.ua}, tag: tag));
        return true;
      } catch (_) {}
    }
  }
  if (backup == null) return false;
  final f = File('${Directory.systemTemp.path}/rw_$id.m4a');
  if (!await f.exists() || await f.length() == 0) {
    final hc = HttpClient();
    try {
      final rq = await hc.getUrl(backup.url);
      rq.headers.set('User-Agent', backup.ua);
      final rs = await rq.close();
      if (rs.statusCode >= 200 && rs.statusCode < 400) {
        final sink = f.openWrite();
        await for (final ch in rs) {
          if (cancelled()) { await sink.close(); return false; }
          sink.add(ch);
        }
        await sink.flush();
        await sink.close();
      }
    } finally {
      hc.close(force: true);
    }
  }
  if (cancelled()) return false;
  if (await f.exists() && await f.length() > 0) {
    await player.setAudioSource(AudioSource.file(f.path, tag: tag));
    return true;
  }
  return false;
}
