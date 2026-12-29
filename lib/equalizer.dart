import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'hub.dart';
import 'lang.dart';

class _EqPreset {
  final String name;
  final List<double> gains;
  final double boost;
  const _EqPreset(this.name, this.gains, this.boost);
}

const _presets = [
  _EqPreset('Flat', [0.0, 0.0, 0.0, 0.0, 0.0], 0.0),
  _EqPreset('Bass Boost', [1.0, 0.7, 0.0, 0.1, 0.2], 0.45),
  _EqPreset('Pop', [-0.1, 0.3, 0.6, 0.3, -0.1], 0.20),
  _EqPreset('Rock', [0.6, 0.3, -0.2, 0.4, 0.7], 0.30),
  _EqPreset('Vocal', [-0.3, -0.1, 0.6, 0.5, 0.1], 0.15),
  _EqPreset('Lo-Fi', [0.5, 0.3, -0.1, -0.3, -0.4], 0.10),
];

void openEqualizer(BuildContext context, MusicHub hub) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF10141D),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _EqSheet(hub: hub),
  );
}

class _EqSheet extends StatefulWidget {
  final MusicHub hub;
  const _EqSheet({required this.hub});
  @override
  State<_EqSheet> createState() => _EqSheetState();
}

class _EqSheetState extends State<_EqSheet> {
  String _sel = 'Flat';

  String _fmtHz(double hz) => hz >= 1000 ? '${(hz / 1000).toStringAsFixed(1)} kHz' : '${hz.round()} Hz';

  Future<void> _apply(_EqPreset p) async {
    setState(() => _sel = p.name);
    await widget.hub.eq.setEnabled(p.name != 'Flat');
    final params = await widget.hub.eq.parameters;
    final bands = params.bands;
    for (var i = 0; i < bands.length; i++) {
      final idx = (i * p.gains.length / bands.length).floor().clamp(0, p.gains.length - 1);
      final g = (p.gains[idx] * params.maxDecibels * 0.75).clamp(params.minDecibels, params.maxDecibels);
      await bands[i].setGain(g);
    }
    await widget.hub.loudness.setEnabled(p.boost > 0.01);
    await widget.hub.loudness.setTargetGain(p.boost);
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid) {
      return const Padding(padding: EdgeInsets.all(24), child: Text('Equalizer is supported on Android.'));
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.equalizer_rounded, color: Color(0xFF38BDF8)),
              const SizedBox(width: 8),
              Text(langHi.value ? 'इक्वलाइज़र और बास बूस्ट' : 'Equalizer & Bass Boost', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const Spacer(),
              StreamBuilder<bool>(
                stream: widget.hub.eq.enabledStream,
                initialData: false,
                builder: (_, snap) => Switch(value: snap.data ?? false, activeColor: const Color(0xFF38BDF8), onChanged: (v) => widget.hub.eq.setEnabled(v)),
              ),
            ]),
            const SizedBox(height: 8),
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _presets.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final p = _presets[i];
                  return ChoiceChip(label: Text(p.name), selected: _sel == p.name, selectedColor: const Color(0xFF0284C7), onSelected: (_) => _apply(p));
                },
              ),
            ),
            const SizedBox(height: 12),
            StreamBuilder<double>(
              stream: widget.hub.loudness.targetGainStream,
              initialData: 0.0,
              builder: (_, snap) {
                final v = (snap.data ?? 0.0).clamp(0.0, 1.0);
                return Row(children: [
                  const SizedBox(width: 78, child: Text('Bass Boost', style: TextStyle(fontSize: 13, color: Colors.white70))),
                  Expanded(child: Slider(min: 0.0, max: 1.0, value: v, activeColor: const Color(0xFF38BDF8), onChanged: (nv) { widget.hub.loudness.setEnabled(nv > 0.01); widget.hub.loudness.setTargetGain(nv); })),
                  SizedBox(width: 44, child: Text('${(v * 100).round()}%', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: Colors.white70))),
                ]);
              },
            ),
            const Divider(color: Colors.white12),
            FutureBuilder<AndroidEqualizerParameters>(
              future: widget.hub.eq.parameters,
              builder: (_, snap) {
                if (!snap.hasData) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: Text(langHi.value ? 'इक्वलाइज़र के लिए पहले कोई गाना चलाएं।' : 'Play a song first to adjust frequency bands.', style: const TextStyle(color: Colors.white60))),
                  );
                }
                final params = snap.data!;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: params.bands.map((band) => StreamBuilder<double>(
                    stream: band.gainStream,
                    initialData: 0.0,
                    builder: (_, gs) {
                      final g = (gs.data ?? 0.0).clamp(params.minDecibels, params.maxDecibels);
                      return Row(children: [
                        SizedBox(width: 64, child: Text(_fmtHz(band.centerFrequency), style: const TextStyle(fontSize: 12, color: Colors.white70))),
                        Expanded(child: Slider(min: params.minDecibels, max: params.maxDecibels, value: g, activeColor: const Color(0xFF38BDF8), onChanged: (nv) { widget.hub.eq.setEnabled(true); band.setGain(nv); })),
                        SizedBox(width: 46, child: Text('${g >= 0 ? "+" : ""}${g.toStringAsFixed(0)} dB', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: Colors.white60))),
                      ]);
                    },
                  )).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
