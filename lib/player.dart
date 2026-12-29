import 'ringtone.dart';
import 'downloads.dart';
import 'equalizer.dart';
import 'sleep_timer.dart';
import 'share_song.dart';
import 'package:flutter/material.dart';
import 'hub.dart';
import 'screens.dart';

void openPlayer(BuildContext ctx, MusicHub hub) {
  Navigator.of(ctx).push(PageRouteBuilder(
    pageBuilder: (_, __, ___) => NowPlayingPage(hub: hub),
    transitionsBuilder: (_, a, __, c) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: c,
    ),
  ));
}

class MiniPlayer extends StatelessWidget {
  final MusicHub hub;
  const MiniPlayer({super.key, required this.hub});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: hub,
      builder: (_, __) {
        final s = hub.current;
        if (s == null) return const SizedBox.shrink();
        return GestureDetector(
          onTap: () => openPlayer(context, hub),
          child: Container(
            margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            decoration: BoxDecoration(color: const Color(0xFF182235), borderRadius: BorderRadius.circular(14)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
                child: Row(children: [
                  ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(s.thumb, width: 44, height: 44, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.music_note_rounded))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      Text(hub.loading ? 'Loading...' : (hub.error ?? s.artist), maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: hub.error != null ? Colors.redAccent : Colors.white60, fontSize: 12)),
                    ]),
                  ),
                  IconButton(
                    icon: hub.loading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(hub.player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    onPressed: hub.togglePlay,
                  ),
                  IconButton(icon: const Icon(Icons.skip_next_rounded), onPressed: hub.next),
                ]),
              ),
              StreamBuilder<Duration>(
                stream: hub.player.positionStream,
                builder: (_, snap) {
                  final pos = snap.data ?? Duration.zero;
                  final dur = hub.player.duration ?? const Duration(seconds: 1);
                  final pct = dur.inMilliseconds > 0 ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0) : 0.0;
                  return ClipRRect(
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
                    child: LinearProgressIndicator(value: pct, minHeight: 2.5, backgroundColor: Colors.white12, color: const Color(0xFF38BDF8)),
                  );
                },
              ),
            ]),
          ),
        );
      },
    );
  }
}

class NowPlayingPage extends StatelessWidget {
  final MusicHub hub;
  const NowPlayingPage({super.key, required this.hub});

  void _addPl(BuildContext ctx, Song s) {
    showModalBottomSheet(
      context: ctx,
      backgroundColor: const Color(0xFF141923),
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('Add to Playlist', style: TextStyle(fontWeight: FontWeight.bold))),
          if (hub.playlists.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Library tab me pehle playlist banayein.')),
          ...hub.playlists.keys.map((n) => ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: Text(n),
            onTap: () { hub.addToPlaylist(n, s); Navigator.pop(ctx); ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$n me add ho gaya'))); },
          )),
        ]),
      ),
    );
  }

  void _queue(BuildContext ctx) {
    showModalBottomSheet(
      context: ctx,
      backgroundColor: const Color(0xFF141923),
      builder: (_) => SafeArea(
        child: ListView.builder(
          itemCount: hub.queue.length,
          itemBuilder: (_, i) => SongTile(song: hub.queue[i], hub: hub, onTap: () { hub.playQueue(hub.queue, i); Navigator.pop(ctx); }),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: hub,
      builder: (_, __) {
        final s = hub.current;
        if (s == null) return const Scaffold(body: Center(child: Text('Koi song select nahi hai')));
        return Scaffold(
          body: Container(
            decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF102542), Color(0xFF0B0E14)])),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                child: Column(children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    IconButton(icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32), onPressed: () => Navigator.pop(context)),
                    const Text('NOW PLAYING', style: TextStyle(letterSpacing: 1.4, fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w600)),
                    IconButton(icon: const Icon(Icons.playlist_add_rounded), onPressed: () => _addPl(context, s)),
                  ]),
                  const Spacer(),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: AspectRatio(aspectRatio: 1, child: Image.network(s.thumb, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: const Color(0xFF1E293B), child: const Icon(Icons.music_note_rounded, size: 80)))),
                  ),
                  const Spacer(),
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(s.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 14)),
                      ]),
                    ),
                    IconButton(
                      icon: Icon(hub.isLiked(s.id) ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: hub.isLiked(s.id) ? const Color(0xFF38BDF8) : Colors.white70),
                      onPressed: () => hub.toggleLike(s),
                    ),
                  ]),
                  if (hub.error != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: Colors.red.withAlpha(40), borderRadius: BorderRadius.circular(10)),
                      child: Row(children: [
                        Expanded(child: Text(hub.error!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.redAccent, fontSize: 12))),
                        TextButton(onPressed: hub.retry, child: const Text('Retry')),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 10),
                  StreamBuilder<Duration?>(
                    stream: hub.player.durationStream,
                    builder: (_, dSnap) {
                      final dur = dSnap.data ?? Duration.zero;
                      return StreamBuilder<Duration>(
                        stream: hub.player.positionStream,
                        builder: (_, pSnap) {
                          final pos = pSnap.data ?? Duration.zero;
                          final maxMs = dur.inMilliseconds > 0 ? dur.inMilliseconds.toDouble() : 1.0;
                          final valMs = pos.inMilliseconds.toDouble().clamp(0.0, maxMs);
                          return Column(children: [
                            Slider(value: valMs, max: maxMs, activeColor: const Color(0xFF38BDF8), inactiveColor: Colors.white24, onChanged: (v) => hub.player.seek(Duration(milliseconds: v.toInt()))),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                Text(fmtDur(pos), style: const TextStyle(color: Colors.white60, fontSize: 12)),
                                Text(fmtDur(dur), style: const TextStyle(color: Colors.white60, fontSize: 12)),
                              ]),
                            ),
                          ]);
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                    IconButton(icon: const Icon(Icons.skip_previous_rounded, size: 34), onPressed: hub.prev),
                    IconButton(icon: const Icon(Icons.replay_10_rounded, size: 28), onPressed: () => hub.seekBy(-10)),
                    Container(
                      width: 66, height: 66,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF38BDF8)),
                      child: IconButton(
                        icon: hub.loading ? const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 3)) : Icon(hub.player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 38, color: Colors.black),
                        onPressed: hub.togglePlay,
                      ),
                    ),
                    IconButton(icon: const Icon(Icons.forward_10_rounded, size: 28), onPressed: () => hub.seekBy(10)),
                    IconButton(icon: const Icon(Icons.skip_next_rounded, size: 34), onPressed: hub.next),
                  ]),
                  const SizedBox(height: 12),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    IconButton(icon: Icon(Icons.shuffle_rounded, color: hub.shuffle ? const Color(0xFF38BDF8) : Colors.white54), onPressed: hub.toggleShuffle),
                    IconButton(icon: const Icon(Icons.queue_music_rounded, color: Colors.white70), onPressed: () => _queue(context)),
                    IconButton(icon: Icon(hub.loopOne ? Icons.repeat_one_rounded : Icons.repeat_rounded, color: hub.loopOne ? const Color(0xFF38BDF8) : Colors.white54), onPressed: hub.toggleLoop),
                  ]),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              DownloadBtn(song: s),
              IconButton(icon: const Icon(Icons.equalizer_rounded, color: Colors.white70), onPressed: () => openEqualizer(context, hub)),
              AnimatedBuilder(
                animation: SleepTimerMgr.instance,
                builder: (_, __) => IconButton(
                  icon: Icon(Icons.bedtime_rounded, color: SleepTimerMgr.instance.active ? const Color(0xFF38BDF8) : Colors.white70),
                  onPressed: () => openSleepTimer(context, hub),
                ),
              ),
              IconButton(icon: const Icon(Icons.content_cut_rounded, color: Colors.white70), tooltip: 'Ringtone Cutter', onPressed: () => openRingtoneCutter(context, hub, s)),
              IconButton(icon: const Icon(Icons.share_rounded, color: Colors.white70), onPressed: () => shareSongSheet(context, s)),
            ]),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
