import 'package:flutter/material.dart';
import 'hub.dart';
import 'lang.dart';
import 'player.dart';
import 'updater.dart';

class HomeTab extends StatefulWidget {
  final MusicHub hub;
  const HomeTab({super.key, required this.hub});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final moods = const [['Hindi Top Hits', 'Hindi Hits', 'हिंदी हिट्स'], ['English Top Hits', 'English Hits', 'अंग्रेज़ी हिट्स'], ['Bollywood Romance', 'Bollywood', 'बॉलीवुड'], ['Punjabi Top Hits', 'Punjabi', 'पंजाबी'], ['Lo-Fi Hindi Chill', 'Lo-Fi Chill', 'लो-फाई चिल'], ['Workout Energy', 'Workout', 'वर्कआउट']];
  int sel = 0;
  List<Song> songs = [];
  bool loading = true, hasErr = false;
  @override
  void initState() { super.initState(); _load(); WidgetsBinding.instance.addPostFrameCallback((_) => checkAppUpdate(context)); }
  Future<void> _load() async {
    setState(() { loading = true; hasErr = false; });
    try { final list = await widget.hub.search(moods[sel][0]); if (mounted) setState(() => songs = list); }
    catch (_) { if (mounted) setState(() => hasErr = true); } finally { if (mounted) setState(() => loading = false); }
  }
  @override
  Widget build(BuildContext context) => SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Padding(padding: const EdgeInsets.fromLTRB(16, 10, 8, 6), child: Row(children: [
      const Text('RiWave', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
      const Spacer(),
      IconButton(icon: const Icon(Icons.system_update_rounded), onPressed: () => checkAppUpdate(context, manual: true)),
      TextButton.icon(style: TextButton.styleFrom(backgroundColor: const Color(0xFF182235)), onPressed: toggleLang, icon: const Icon(Icons.translate_rounded, size: 18), label: Text(langHi.value ? 'English' : 'हिन्दी')),
    ])),
    SizedBox(height: 44, child: ListView.separated(
      scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 14), itemCount: moods.length, separatorBuilder: (_, __) => const SizedBox(width: 8),
      itemBuilder: (_, i) => ChoiceChip(label: Text(langHi.value ? moods[i][2] : moods[i][1]), selected: i == sel, selectedColor: const Color(0xFF0284C7), onSelected: (_) { setState(() => sel = i); _load(); }),
    )),
    const SizedBox(height: 8),
    Expanded(child: loading ? const Center(child: CircularProgressIndicator())
      : hasErr ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(tr('load_err')), const SizedBox(height: 10), FilledButton(onPressed: _load, child: Text(tr('retry')))]))
      : RefreshIndicator(onRefresh: _load, child: ListView.builder(itemCount: songs.length, itemBuilder: (_, i) => SongTile(song: songs[i], hub: widget.hub, onTap: () { widget.hub.playQueue(songs, i); openPlayer(context, widget.hub); })))),
  ]));
}

class SearchTab extends StatefulWidget {
  final MusicHub hub;
  const SearchTab({super.key, required this.hub});
  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  final ctrl = TextEditingController();
  List<Song> res = [];
  bool loading = false, hasErr = false;
  Future<void> _go() async {
    final q = ctrl.text.trim(); if (q.isEmpty) return; FocusScope.of(context).unfocus();
    setState(() { loading = true; hasErr = false; });
    try { final list = await widget.hub.search(q); if (mounted) setState(() => res = list); }
    catch (_) { if (mounted) setState(() => hasErr = true); } finally { if (mounted) setState(() => loading = false); }
  }
  @override
  void dispose() { ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => SafeArea(child: Column(children: [
    Padding(padding: const EdgeInsets.all(14), child: TextField(controller: ctrl, textInputAction: TextInputAction.search, onSubmitted: (_) => _go(),
      decoration: InputDecoration(hintText: tr('search_hint'), filled: true, fillColor: const Color(0xFF171E2C), prefixIcon: const Icon(Icons.search_rounded), suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward_rounded), onPressed: _go), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)))),
    Expanded(child: loading ? const Center(child: CircularProgressIndicator()) : hasErr ? Center(child: Text(tr('search_err'))) : res.isEmpty ? Center(child: Text(tr('search_empty'), style: const TextStyle(color: Colors.white54))) : ListView.builder(itemCount: res.length, itemBuilder: (_, i) => SongTile(song: res[i], hub: widget.hub, onTap: () { widget.hub.playQueue(res, i); openPlayer(context, widget.hub); }))),
  ]));
}

class LibraryTab extends StatelessWidget {
  final MusicHub hub;
  const LibraryTab({super.key, required this.hub});
  void _newPl(BuildContext ctx) {
    final c = TextEditingController();
    showDialog(context: ctx, builder: (d) => AlertDialog(title: Text(tr('new_pl')), content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: tr('pl_name'))),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('cancel'))), FilledButton(onPressed: () { hub.createPlaylist(c.text); Navigator.pop(d); }, child: Text(tr('create')))]));
  }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: hub, builder: (_, __) => SafeArea(child: ListView(padding: const EdgeInsets.all(14), children: [
    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(tr('your_lib'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)), IconButton.filledTonal(icon: const Icon(Icons.add_rounded), onPressed: () => _newPl(context))]),
    const SizedBox(height: 12),
    ListTile(tileColor: const Color(0xFF141B29), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), leading: const CircleAvatar(backgroundColor: Color(0xFF0284C7), child: Icon(Icons.favorite_rounded, color: Colors.white)), title: Text(tr('liked')), subtitle: Text('${hub.liked.length} ${tr('songs')}'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlaylistPage(title: tr('liked'), songs: hub.liked, hub: hub)))),
    const SizedBox(height: 10),
    ...hub.playlists.entries.map((e) => Padding(padding: const EdgeInsets.only(bottom: 8), child: ListTile(tileColor: const Color(0xFF141B29), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), leading: const CircleAvatar(backgroundColor: Color(0xFF1E293B), child: Icon(Icons.queue_music_rounded)), title: Text(e.key), subtitle: Text('${e.value.length} ${tr('songs')}'), trailing: IconButton(icon: const Icon(Icons.delete_outline_rounded, color: Colors.white54), onPressed: () => hub.deletePlaylist(e.key)), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlaylistPage(title: e.key, songs: e.value, hub: hub)))))),
  ])));
}

class PlaylistPage extends StatelessWidget {
  final String title; final List<Song> songs; final MusicHub hub;
  const PlaylistPage({super.key, required this.title, required this.songs, required this.hub});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(title), backgroundColor: const Color(0xFF0B0E14)),
    body: songs.isEmpty ? Center(child: Text(tr('empty_pl'), style: const TextStyle(color: Colors.white54))) : ListView.builder(itemCount: songs.length, itemBuilder: (_, i) => SongTile(song: songs[i], hub: hub, onTap: () { hub.playQueue(songs, i); openPlayer(context, hub); })));
}

class SongTile extends StatelessWidget {
  final Song song; final MusicHub hub; final VoidCallback onTap;
  const SongTile({super.key, required this.song, required this.hub, required this.onTap});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: hub, builder: (_, __) {
    final active = hub.current?.id == song.id;
    return ListTile(onTap: onTap,
      leading: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(song.thumb, width: 52, height: 52, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 52, height: 52, color: const Color(0xFF1E293B), child: const Icon(Icons.music_note_rounded)))),
      title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: active ? FontWeight.bold : FontWeight.w500, color: active ? const Color(0xFF38BDF8) : Colors.white)),
      subtitle: Text('${song.artist}${song.dur > 0 ? " • ${fmtDur(Duration(seconds: song.dur))}" : ""}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12)),
      trailing: IconButton(icon: Icon(hub.isLiked(song.id) ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: hub.isLiked(song.id) ? const Color(0xFF38BDF8) : Colors.white54), onPressed: () => hub.toggleLike(song)));
  });
}
