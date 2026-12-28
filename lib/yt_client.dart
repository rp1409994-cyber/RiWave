import 'dart:convert';
import 'dart:io';

typedef YtStream = ({Uri url, String ua});

const ytClients = [
  ('ANDROID_VR', '1.60.19', '28', 'com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip', {'deviceMake': 'Oculus', 'deviceModel': 'Quest 3', 'androidSdkVersion': 32, 'osName': 'Android', 'osVersion': '12L'}),
  ('IOS', '20.10.4', '5', 'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)', {'deviceMake': 'Apple', 'deviceModel': 'iPhone16,2', 'osName': 'iPhone', 'osVersion': '18.3.2.22D82'}),
  ('ANDROID', '19.44.38', '3', 'com.google.android.youtube/19.44.38 (Linux; U; Android 14) gzip', {'androidSdkVersion': 34, 'osName': 'Android', 'osVersion': '14'}),
];

Future<YtStream?> fetchYtClient(String id, String name, String ver, String idHdr, String ua, Map<String, Object> extra) async {
  final hc = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final rq = await hc.postUrl(Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'));
    rq.headers.set('Content-Type', 'application/json');
    rq.headers.set('User-Agent', ua);
    rq.headers.set('X-YouTube-Client-Name', idHdr);
    rq.headers.set('X-YouTube-Client-Version', ver);
    rq.write(jsonEncode({'videoId': id, 'contentCheckOk': true, 'racyCheckOk': true, 'context': {'client': {'clientName': name, 'clientVersion': ver, 'hl': 'en', 'gl': 'IN', ...extra}}}));
    final rs = await rq.close();
    if (rs.statusCode != 200) return null;
    final data = jsonDecode(await rs.transform(utf8.decoder).join());
    final sd = data is Map<String, dynamic> ? data['streamingData'] : null;
    if (sd is! Map<String, dynamic>) return null;
    final list = >[];
    for (final k in ['adaptiveFormats', 'formats']) {
      final raw = sd[k];
      if (raw is List) {
        for (final x in raw) {
          if (x is Map<String, dynamic> && x['url'] is String && (x['url'] as String).isNotEmpty) {
            final mime = (x['mimeType'] ?? '').toString().toLowerCase();
            if (mime.startsWith('audio/') || k == 'formats') list.add(x);
          }
        }
      }
    }
    if (list.isEmpty) {
      final hls = sd['hlsManifestUrl'];
      final u = hls is String && hls.isNotEmpty ? Uri.tryParse(hls) : null;
      return u != null ? (url: u, ua: ua) : null;
    }
    final ao = list.where((f) => (f['mimeType'] ?? '').toString().toLowerCase().startsWith('audio/')).toList();
    final base = ao.isNotEmpty ? ao : list;
    final orig = base.where((f) => f['audioTrack'] is! Map || f['audioTrack']['audioIsDefault'] != false).toList();
    final pool = (orig.isNotEmpty ? orig : base)..sort((a, b) => ((a['bitrate'] as num?) ?? 9999999).compareTo((b['bitrate'] as num?) ?? 9999999));
    final mp4 = pool.where((f) => (f['mimeType'] ?? '').toString().toLowerCase().contains('mp4')).toList();
    final u = Uri.tryParse((mp
cat << 'EOF' > lib/yt_audio.dart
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
