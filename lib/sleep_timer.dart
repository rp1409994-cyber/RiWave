import 'dart:async';
import 'package:flutter/material.dart';
import 'hub.dart';
import 'lang.dart';

class SleepTimerMgr extends ChangeNotifier {
  static final instance = SleepTimerMgr._();
  SleepTimerMgr._();

  Duration? remaining;
  Timer? _timer;
  bool get active => remaining != null;

  void start(MusicHub hub, int minutes) {
    _timer?.cancel();
    remaining = Duration(minutes: minutes);
    notifyListeners();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (remaining == null) return;
      final next = remaining! - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        _timer?.cancel();
        _timer = null;
        remaining = null;
        notifyListeners();
        for (final v in [0.7, 0.4, 0.15]) {
          await hub.player.setVolume(v);
          await Future.delayed(const Duration(milliseconds: 300));
        }
        await hub.player.pause();
        await hub.player.setVolume(1.0);
      } else {
        remaining = next;
        notifyListeners();
      }
    });
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    remaining = null;
    notifyListeners();
  }
}

void openSleepTimer(BuildContext context, MusicHub hub) {
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF10141D),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => AnimatedBuilder(
      animation: SleepTimerMgr.instance,
      builder: (ctx, __) {
        final mgr = SleepTimerMgr.instance;
        const mins = [10, 15, 30, 45, 60, 90];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.bedtime_rounded, color: Color(0xFF38BDF8)),
                  const SizedBox(width: 8),
                  Text(langHi.value ? 'स्लीप टाइमर' : 'Sleep Timer', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  if (mgr.active)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xFF182235), borderRadius: BorderRadius.circular(14)),
                      child: Text(fmtDur(mgr.remaining!), style: const TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold)),
                    ),
                ]),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10, runSpacing: 10,
                  children: mins.map((m) => ActionChip(
                    backgroundColor: const Color(0xFF182235),
                    label: Text('$m min'),
                    onPressed: () {
                      mgr.start(hub, m);
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(langHi.value ? '$m मिनट बाद गाना अपने आप बंद हो जाएगा' : 'Music will stop in $m min')));
                    },
                  )).toList(),
                ),
                if (mgr.active) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
                      onPressed: () { mgr.cancel(); Navigator.pop(ctx); },
                      icon: const Icon(Icons.close_rounded),
                      label: Text(langHi.value ? 'टाइमर बंद करें' : 'Turn Off Timer'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}
