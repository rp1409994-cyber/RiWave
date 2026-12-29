import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'downloads.dart';
import 'hub.dart';
import 'lang.dart';

const _rtCh = MethodChannel('riwave/ringtone');

void openRingtoneCutter(BuildContext context, MusicHub hub, Song song) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF10141D),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _RingtoneSheet(hub: hub, song: song),
  );
}

class _RingtoneSheet extends StatefulWidget {
  final MusicHub hub;
  final Song song;
  const _RingtoneSheet({required this.hub, required this.song});
  @override
  State<_RingtoneSheet> createState() => _RingtoneSheetState();
}

class _RingtoneSheetState extends State<_RingtoneSheet> {
  late double _total;
  late RangeValues _range;
  String _type = 'ringtone';
  bool _busy = false;
  bool _previewing = false;
  String? _status;
  StreamSubscription<Duration>? _posSub;

  @override
  void initState() {
    super.initState();
    final d = widget.hub.player.duration?.inSeconds ?? 0;
    final s = d > 10 ? d : (widget.song.dur > 10 ? widget.song.dur : 180);
    _total = s.toDouble();
    _range = RangeValues(0, _total < 30 ? _total : 30);
  }

  @override
  void dispose() {
    _stopPreview();
    super.dispose();
  }

  void _stopPreview() {
    _posSub?.cancel();
    _posSub = null;
    if (_previewing) {
      widget.hub.player.pause();
      if (mounted) setState(() => _previewing = false);
    }
  }

  Future<void> _togglePreview() async {
    if (_previewing) {
      _stopPreview();
      return;
    }
    final start = Duration(seconds: _range.start.round());
    final end = Duration(seconds: _range.end.round());
    setState(() => _previewing = true);
    await widget.hub.player.seek(start);
    await widget.hub.player.play();
    _posSub?.cancel();
    _posSub = widget.hub.player.positionStream.listen((pos) {
      if (pos >= end) _stopPreview();
    });
  }

  Future<void> _applyRingtone() async {
    _stopPreview();
    await widget.hub.player.pause();
    setState(() {
      _busy = true;
      _status = langHi.value ? 'गाना तैयार हो रहा है...' : 'Preparing audio...';
    });
    try {
      var path = await DownloadMgr.instance.filePath(widget.song.id);
      if (path == null) {
        setState(() => _status = langHi.value ? 'क्लिप काटने के लिए गाना डाउनलोड हो रहा है...' : 'Downloading song to trim...');
        final ok = await DownloadMgr.instance.download(widget.song);
        if (!ok) throw Exception(DownloadMgr.instance.lastError ?? 'Download failed');
        path = await DownloadMgr.instance.filePath(widget.song.id);
      }
      if (path == null) throw Exception('Audio file not found');

      setState(() => _status = langHi.value ? 'क्लिप काटकर रिंगटोन सेट हो रही है...' : 'Trimming clip & setting ringtone...');
      final res = await _rtCh.invokeMethod<String>('setRingtone', {
        'path': path,
        'startMs': (_range.start * 1000).round(),
        'endMs': (_range.end * 1000).round(),
        'title': widget.song.title,
        'type': _type,
      });

      if (!mounted) return;
      if (res == 'NEED_PERMISSION') {
        setState(() {
          _busy = false;
          _status = langHi.value
              ? 'Settings में "Allow modify system settings" ON करें, फिर वापस आकर दोबारा बटन दबाएं।'
              : 'Enable "Allow modify system settings" in Settings, then come back and tap Set again.';
        });
        return;
      }
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(langHi.value ? 'डायरेक्ट सेट हो गया! 🎉' : 'Tone set directly! 🎉'),
          backgroundColor: const Color(0xFF16A34A),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'Error: ${e.toString().replaceAll("Exception: ", "")}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final startD = Duration(seconds: _range.start.round());
    final endD = Duration(seconds: _range.end.round());
    final clipSec = (_range.end - _range.start).round();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.content_cut_rounded, color: Color(0xFF38BDF8)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  langHi.value ? 'रिंगटोन कटर' : 'Ringtone Cutter',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFF182235), borderRadius: BorderRadius.circular(14)),
                child: Text('${clipSec}s clip', style: const TextStyle(fontSize: 12, color: Color(0xFF38BDF8))),
              ),
            ]),
            const SizedBox(height: 6),
            Text(widget.song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 14),
            RangeSlider(
              min: 0,
              max: _total,
              values: _range,
              activeColor: const Color(0xFF38BDF8),
              inactiveColor: Colors.white24,
              onChanged: _busy ? null : (v) {
                if (v.end - v.start < 5) return;
                setState(() => _range = v);
              },
            ),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Start: ${fmtDur(startD)}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
              Text('End: ${fmtDur(endD)}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
            ]),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ('ringtone', langHi.value ? 'रिंगटोन' : 'Ringtone'),
                ('notification', langHi.value ? 'नोटिफिकेशन' : 'Notification'),
                ('alarm', langHi.value ? 'अलार्म' : 'Alarm'),
              ].map((t) => ChoiceChip(
                label: Text(t.$2),
                selected: _type == t.$1,
                selectedColor: const Color(0xFF0284C7),
                onSelected: _busy ? null : (_) => setState(() => _type = t.$1),
              )).toList(),
            ),
            if (_status != null) ...[
              const SizedBox(height: 10),
              Text(_status!, style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 12)),
            ],
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _togglePreview,
                  icon: Icon(_previewing ? Icons.stop_rounded : Icons.play_arrow_rounded),
                  label: Text(_previewing ? 'Stop' : (langHi.value ? 'क्लिप सुनें' : 'Preview')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0284C7)),
                  onPressed: _busy ? null : _applyRingtone,
                  icon: _busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.ring_volume_rounded),
                  label: Text(langHi.value ? 'डायरेक्ट सेट करें' : 'Set Directly'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
