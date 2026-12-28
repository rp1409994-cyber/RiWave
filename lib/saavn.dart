import 'dart:convert';
import 'dart:io';

final _encCache = {};

String _clean(dynamic s) => (s ?? '')
    .toString()
    .replaceAll('&quot;', '"')
    .replaceAll('&#039;', "'")
    .replaceAll('&amp;', '&');

Future<dynamic> _getJson(String url) async {
  final hc = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final rq = await hc.getUrl(Uri.parse(url));
    rq.headers.set('User-Agent', 'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 Chrome/124.0.0.0 Mobile Safari/537.36');
    rq.headers.set('Accept', 'application/json');
    final rs = await rq.close();
    if (rs.statusCode != 200) throw Exception('HTTP ${rs.statusCode}');
    final txt = await rs.transform(utf8.decoder).join();
    final start = txt.indexOf('{');
    if (start < 0) throw Exception('Bad response');
    return jsonDecode(txt.substring(start));
  } finally {
    hc.close(force: true);
  }
}

Future<List> saavnSearch(String q) async {
  final cleanQ = q.replaceAll('Trending ', '').replaceAll(' Songs', '').trim();
  final encQ = Uri.encodeQueryComponent(cleanQ.isEmpty ? q : cleanQ);
  final url = 'https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&api_version=4&ctx=web6dot0&n=20&p=1&q=$encQ';
  final data = await _getJson(url);
  final raw = data is Map ? data['results'] : null;
  if (raw is! List) return [];
  final out = [];
  for (final x in raw) {
    if (x is! Map) continue;
    final id = (x['id'] ?? '').toString();
    final mi = x['more_info'] is Map ? x['more_info'] as Map : const {};
    final enc = (mi['encrypted_media_url'] ?? x['encrypted_media_url'] ?? '').toString();
    if (id.isEmpty || enc.isEmpty) continue;
    _encCache[id] = enc;
    final img = (x['image'] ?? '').toString().replaceAll('150x150', '500x500').replaceAll('50x50', '500x500');
    final dur = int.tryParse('${mi['duration'] ?? x['duration'] ?? 0}') ?? 0;
    final sub = _clean(x['subtitle']);
    out.add({'id': id, 't': _clean(x['title'] ?? x['song']), 'a': sub.isNotEmpty ? sub : _clean(mi['music']), 'img': img, 'd': dur});
  }
  return out;
}

Future<String> saavnStreamUrl(String id, String title) async {
  var enc = (_encCache[id] ?? '').toString();
  if (enc.isEmpty) {
    final d = await _getJson('https://www.jiosaavn.com/api.php?__call=song.getDetails&_format=json&_marker=0&api_version=4&ctx=web6dot0&pids=${Uri.encodeQueryComponent(id)}');
    if (d is Map) {
      final songs = d['songs'];
      if (songs is List && songs.isNotEmpty && songs.first is Map) {
        final s = songs.first as Map;
        final mi = s['more_info'] is Map ? s['more_info'] as Map : const {};
        enc = (mi['encrypted_media_url'] ?? s['encrypted_media_url'] ?? '').toString();
      } else if (d[id] is Map) {
        enc = (d[id]['encrypted_media_url'] ?? '').toString();
      }
    }
  }
  if (enc.isEmpty && title.isNotEmpty) {
    final found = await saavnSearch(title);
    if (found.isNotEmpty) enc = (_encCache[found.first['id']] ?? '').toString();
  }
  if (enc.isEmpty) throw Exception('Song link nahi mila');
  _encCache[id] = enc;
  for (final br in ['96', '160', '320']) {
    final res = await _getJson('https://www.jiosaavn.com/api.php?__call=song.generateAuthToken&url=${Uri.encodeQueryComponent(enc)}&bitrate=$br&api_version=4&_format=json&ctx=web6dot0&_marker=0');
    if (res is Map) {
      final auth = (res['auth_url'] ?? '').toString();
      if (auth.startsWith('http')) return auth;
    }
  }
  throw Exception('Audio URL nahi mila');
}
