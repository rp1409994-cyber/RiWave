from pathlib import Path

p = Path("android/app/src/main/AndroidManifest.xml")
x = p.read_text()
if "xmlns:tools=" not in x:
    x = x.replace("<manifest ", '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)

perms = (
    '<uses-permission android:name="android.permission.INTERNET"/>\n'
    '<uses-permission android:name="android.permission.WAKE_LOCK"/>\n'
    '<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>\n'
    '<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>\n'
    '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n'
    '<uses-permission android:name="android.permission.WRITE_SETTINGS" tools:ignore="ProtectedPermissions"/>\n'
)
x = x.replace("<application", perms + "<application", 1)
x = x.replace('android:label="riwave"', 'android:label="RiWave"')

svc = (
    '<service android:name="com.ryanheise.audioservice.AudioService" '
    'android:foregroundServiceType="mediaPlayback" android:exported="true" tools:ignore="Instantiatable">'
    '<intent-filter><action android:name="android.media.browse.MediaBrowserService"/></intent-filter>'
    '</service>'
    '<receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver" '
    'android:exported="true" tools:ignore="Instantiatable">'
    '<intent-filter><action android:name="android.intent.action.MEDIA_BUTTON"/></intent-filter>'
    '</receiver></application>'
)
p.write_text(x.replace("</application>", svc, 1))

kt_files = list(Path("android/app/src/main/kotlin").rglob("MainActivity.kt"))
assert kt_files, "MainActivity.kt not found!"
kt = kt_files[0]
first = kt.read_text().splitlines()[0].strip()
assert first.startswith("package "), f"Unexpected MainActivity.kt header: {first}"

code = r'''__PKG__

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.nio.ByteBuffer

class MainActivity : AudioServiceActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        val engine = super.provideFlutterEngine(context)
        if (engine != null) setupRingtoneChannel(engine)
        return engine
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        setupRingtoneChannel(flutterEngine)
    }

    private fun setupRingtoneChannel(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "riwave/ringtone").setMethodCallHandler { call, result ->
            if (call.method != "setRingtone") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val path = call.argument<String>("path")
            val startMs = (call.argument<Number>("startMs") ?: 0).toLong()
            val endMs = (call.argument<Number>("endMs") ?: 30000).toLong()
            val title = call.argument<String>("title") ?: "RiWave_Tone"
            val toneType = call.argument<String>("type") ?: "ringtone"

            if (path.isNullOrEmpty() || !File(path).exists()) {
                result.error("NO_FILE", "Audio file not found", null)
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.System.canWrite(this)) {
                val intent = Intent(Settings.ACTION_MANAGE_WRITE_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
                result.success("NEED_PERMISSION")
                return@setMethodCallHandler
            }

            Thread {
                val outFile = File(cacheDir, "rw_cut_${System.currentTimeMillis()}.m4a")
                try {
                    trimAudio(path, outFile.absolutePath, startMs, endMs)
                    val clean = title.replace(Regex("[^a-zA-Z0-9 _-]"), "").trim().ifEmpty { "RiWave_Tone" }.take(36)
                    val fileName = "${clean}_${System.currentTimeMillis() % 10000}.m4a"
                    val uri: Uri
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        val values = ContentValues().apply {
                            put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                            put(MediaStore.MediaColumns.TITLE, clean)
                            put(MediaStore.MediaColumns.MIME_TYPE, "audio/mp4")
                            put(MediaStore.Audio.Media.IS_RINGTONE, true)
                            put(MediaStore.Audio.Media.IS_NOTIFICATION, true)
                            put(MediaStore.Audio.Media.IS_ALARM, true)
                            put(MediaStore.Audio.Media.IS_MUSIC, false)
                            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_RINGTONES)
                            put(MediaStore.MediaColumns.IS_PENDING, 1)
                        }
                        uri = contentResolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values)
                            ?: throw Exception("MediaStore insert failed")
                        contentResolver.openOutputStream(uri)?.use { out ->
                            FileInputStream(outFile).use { inp -> inp.copyTo(out) }
                        } ?: throw Exception("Could not write ringtone")
                        values.clear()
                        values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                        contentResolver.update(uri, values, null, null)
                    } else {
                        @Suppress("DEPRECATION")
                        val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_RINGTONES)
                        dir.mkdirs()
                        val dest = File(dir, fileName)
                        outFile.copyTo(dest, overwrite = true)
                        val values = ContentValues().apply {
                            put(MediaStore.MediaColumns.DATA, dest.absolutePath)
                            put(MediaStore.MediaColumns.TITLE, clean)
                            put(MediaStore.MediaColumns.MIME_TYPE, "audio/mp4")
                            put(MediaStore.Audio.Media.IS_RINGTONE, true)
                            put(MediaStore.Audio.Media.IS_NOTIFICATION, true)
                            put(MediaStore.Audio.Media.IS_ALARM, true)
                            put(MediaStore.Audio.Media.IS_MUSIC, false)
                        }
                        uri = contentResolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values)
                            ?: Uri.fromFile(dest)
                    }
                    val rtType = when (toneType) {
                        "notification" -> RingtoneManager.TYPE_NOTIFICATION
                        "alarm" -> RingtoneManager.TYPE_ALARM
                        else -> RingtoneManager.TYPE_RINGTONE
                    }
                    RingtoneManager.setActualDefaultRingtoneUri(this, rtType, uri)
                    Handler(Looper.getMainLooper()).post { result.success("OK") }
                } catch (e: Exception) {
                    Handler(Looper.getMainLooper()).post {
                        result.error("RINGTONE_ERR", e.message ?: "Failed to set ringtone", null)
                    }
                } finally {
                    outFile.delete()
                }
            }.start()
        }
    }

    private fun trimAudio(srcPath: String, outPath: String, startMs: Long, endMs: Long) {
        val extractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        try {
            extractor.setDataSource(srcPath)
            var trackIndex = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    trackIndex = i
                    format = f
                    break
                }
            }
            if (trackIndex < 0 || format == null) throw Exception("No audio track found")
            extractor.selectTrack(trackIndex)
            muxer = MediaMuxer(outPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val dstTrack = muxer.addTrack(format)
            muxer.start()

            val maxSize = if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
            } else 512 * 1024
            val buf = ByteBuffer.allocate(maxOf(maxSize, 256 * 1024))
            val info = MediaCodec.BufferInfo()
            val startUs = maxOf(0L, startMs * 1000L)
            val endUs = endMs * 1000L
            extractor.seekTo(startUs, MediaExtractor.SEEK_TO_CLOSEST_SYNC)

            var baseUs = -1L
            var wrote = false
            while (true) {
                val size = extractor.readSampleData(buf, 0)
                if (size < 0) break
                val pts = extractor.sampleTime
                if (pts < 0) break
                if (endUs > startUs && pts > endUs) break
                if (baseUs < 0) baseUs = pts
                info.offset = 0
                info.size = size
                info.presentationTimeUs = maxOf(0L, pts - baseUs)
                info.flags = if ((extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                    MediaCodec.BUFFER_FLAG_KEY_FRAME
                } else 0
                muxer.writeSampleData(dstTrack, buf, info)
                wrote = true
                extractor.advance()
            }
            if (!wrote) throw Exception("Selected clip is empty")
        } finally {
            try { muxer?.stop() } catch (_: Exception) {}
            try { muxer?.release() } catch (_: Exception) {}
            extractor.release()
        }
    }
}
'''.replace("__PKG__", first)

kt.write_text(code)
print("Patched AndroidManifest.xml and MainActivity.kt successfully!")
