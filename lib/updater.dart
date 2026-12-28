import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'lang.dart';

const appVer = String.fromEnvironment('APP_VER', defaultValue: '1.2.0');
const _api = 'https://api.github.com/repos/rp1409994-cyber/RiWave/releases/latest';

Future<void> checkAppUpdate(BuildContext ctx, {bool manual = false}) async {
  final hc = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final rq = await hc.getUrl(Uri.parse(_api));
    rq.headers..set('User-Agent', 'RiWave')..set('Accept', 'application/vnd.github+json');
    final rs = await rq.close();
    final data = rs.statusCode == 200 ? jsonDecode(await rs.transform(utf8.decoder).join()) : null;
    final tag = (data is Map ? data['tag_name'] ?? '' : '').toString().replaceFirst(RegExp(r'^[vV]'), '').trim();
    if (tag.isEmpty || tag == appVer) {
      if (manual && ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('${tr('upd_ok')} (v$appVer)')));
      return;
    }
    var url = (data['html_url'] ?? '').toString();
    if (data['assets'] is List) {
      for (final a in data['assets'] as List) {
        if (a is Map && (a['name'] ?? '').toString().contains('arm64')) { url = (a['browser_download_url'] ?? url).toString(); break; }
      }
    }
    if (!ctx.mounted || url.isEmpty) return;
    showDialog(context: ctx, builder: (d) => AlertDialog(
      title: Text(tr('upd_title')), content: Text('${tr('upd_msg')} v$tag'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('upd_later'))),
        FilledButton(onPressed: () { Navigator.pop(d); launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication); }, child: Text(tr('upd_now'))),
      ],
    ));
  } catch (_) {} finally { hc.close(force: true); }
}
