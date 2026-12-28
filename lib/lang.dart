import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

final langHi = ValueNotifier(false);
Future<void> initLang() async { langHi.value = (await SharedPreferences.getInstance()).getBool('rw_hi') ?? false; }
Future<void> toggleLang() async {
  langHi.value = !langHi.value;
  await (await SharedPreferences.getInstance()).setBool('rw_hi', langHi.value);
}

const _d = {
  'home': ['Home', 'होम'], 'search': ['Search', 'खोजें'], 'library': ['Library', 'लाइब्रेरी'],
  'search_hint': ['Search song or singer...', 'गाना या सिंगर खोजें...'], 'search_empty': ['Search any song above', 'ऊपर कोई भी गाना खोजें'],
  'load_err': ['Load failed. Check internet.', 'लोड नहीं हुआ, इंटरनेट चेक करें।'], 'search_err': ['Search failed. Try again.', 'खोज विफल हुई, फिर कोशिश करें।'],
  'retry': ['Retry', 'फिर कोशिश करें'], 'your_lib': ['Your Library', 'आपकी लाइब्रेरी'], 'liked': ['Liked Songs', 'पसंदीदा गाने'],
  'songs': ['songs', 'गाने'], 'new_pl': ['New Playlist', 'नई प्लेलिस्ट'], 'pl_name': ['Playlist name', 'प्लेलिस्ट का नाम'],
  'cancel': ['Cancel', 'रद्द करें'], 'create': ['Create', 'बनाएं'], 'empty_pl': ['No songs yet', 'अभी कोई गाना नहीं है'],
  'now_playing': ['NOW PLAYING', 'अब चल रहा है'], 'add_pl': ['Add to Playlist', 'प्लेलिस्ट में जोड़ें'],
  'no_pl': ['Create a playlist in Library first.', 'पहले लाइब्रेरी में प्लेलिस्ट बनाएं।'], 'added': ['Added to', 'जोड़ दिया गया:'],
  'loading': ['Loading...', 'लोड हो रहा है...'], 'no_song': ['No song selected', 'कोई गाना चुना नहीं गया'],
  'upd_title': ['Update Available', 'नया अपडेट उपलब्ध है'], 'upd_msg': ['New version ready:', 'नया वर्ज़न तैयार है:'],
  'upd_now': ['Update Now', 'अभी अपडेट करें'], 'upd_later': ['Later', 'बाद में'], 'upd_ok': ['App is up to date', 'ऐप अपडेटेड है'],
};
String tr(String k) => _d[k] == null ? k : (langHi.value ? _d[k]![1] : _d[k]![0]);
