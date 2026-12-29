import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'downloads.dart';
import 'hub.dart';
import 'lang.dart';

const riwaveUrl = 'https://rp1409994-cyber.github.io/RiWave/';

void shareSongSheet(BuildContext context, Song s) {
  final saved = DownloadMgr.instance.isDownloaded(s.id);
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF10141D),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const CircleAvatar(backgroundColor: Color(0xFF182235), child: Icon(Icons.link_rounded, color: Color(0xFF38BDF8))),
              title: Text(langHi.value ? 'गाने का नाम + RiWave लिंक शेयर करें' : 'Share Song + RiWave Link'),
              subtitle: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () {
                Navigator.pop(ctx);
                Share.share('🎵 ${s.title} — ${s.artist}\n\nListen ad-free & download unlimited songs on RiWave:\n$riwaveUrl');
              },
            ),
            ListTile(
              leading: CircleAvatar(backgroundColor: const Color(0xFF182235), child: Icon(Icons.audio_file_rounded, color: saved ? const Color(0xFF22C55E) : Colors.white60)),
              title: Text(langHi.value ? 'ऑडियो फाइल शेयर करें (WhatsApp/Telegram)' : 'Share Audio File'),
              subtitle: Text(saved
                  ? (langHi.value ? 'ऑफ़लाइन सेव है — सीधे भेजें' : 'Saved offline — ready to send')
                  : (langHi.value ? 'टैप करें: पहले डाउनलोड होगा फिर शेयर कर सकेंगे' : 'Tap to download first so you can share the file')),
              onTap: () async {
                Navigator.pop(ctx);
                final path = await DownloadMgr.instance.filePath(s.id);
                if (path != null) {
                  await Share.shareXFiles([XFile(path)], text: '🎵 ${s.title} — ${s.artist}\n$riwaveUrl');
                } else {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(langHi.value ? 'फाइल शेयर करने के लिए डाउनलोड शुरू...' : 'Downloading song to share...')));
                  }
                  final ok = await DownloadMgr.instance.download(s);
                  final newPath = await DownloadMgr.instance.filePath(s.id);
                  if (ok && newPath != null) {
                    await Share.shareXFiles([XFile(newPath)], text: '🎵 ${s.title} — ${s.artist}\n$riwaveUrl');
                  }
                }
              },
            ),
          ],
        ),
      ),
    ),
  );
}
