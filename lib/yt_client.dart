import 'dart:convert';
import 'dart:io';

typedef YtStream = ({Uri url, String ua});

const ytClients = [
  ('ANDROID_VR', '1.65.10', '28', 'com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip', <String, Object>{'deviceMake': 'Oculus', 'deviceModel': 'Quest 3', 'androidSdkVersion': 32, 'osName': 'Android', 'osVersion': '12L'}),
  ('IOS', '20.11.6', '5', 'com.google.ios.youtube/20.11.6 (iPhone10,4; U; CPU iOS 16_7_7 like Mac OS X)', <String, Object>{'deviceMake': 'Apple', 'deviceModel': 'iPhone10,4', 'osName': 'iPhone', 'osVersion': '16.7.7'}),
  ('ANDROID', '21.03.36', '3', 'com.google.android.youtube/21.03.36 (Linux; U; Android 16) gzip', <String, Object>{'androidSdkVersion': 36, 'osName': 'Android', 'osVersion': '16'}),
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
    final pickedUrl = (mp4.isNotEmpty ? mp4.first : pool.first)['url'] as String;
    final u = Uri.tryParse(pickedUrl);
    return u != null ? (url: u, ua: ua) : null;
  } catch (_) {
    return null;
  } finally {
    hc.close(force: true);
  }
}
