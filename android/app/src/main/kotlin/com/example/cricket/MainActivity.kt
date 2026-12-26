package com.example.cricket

import android.animation.ValueAnimator
import android.content.ActivityNotFoundException
import android.content.Intent
import android.media.AudioAttributes
import android.media.SoundPool
import android.net.Uri
import android.os.Build
import android.os.Build.VERSION.SDK_INT
import android.os.Bundle
import android.os.SystemClock
import android.provider.MediaStore
import android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlin.concurrent.thread

private const val PICTURE = 71
private const val SEA = "home"

/** Milliseconds after which a sound no longer fits what is on the screen. */
private const val LATE = 200

/** Plays the short sounds without delay, keeps the screen on during an auction, and lets the player choose a picture. */
class MainActivity : FlutterActivity() {
    private var pool: SoundPool? = null
    private val sounds = HashMap<String, Int>()
    private val ready = HashSet<Int>()

    /** When a sound was wanted that is not read yet. */
    private val asked = HashMap<Int, Long>()

    private var voiceStream = 0
    private var voiceLevel = 0.9f
    private var voiceRate = 1f
    private var pendingVoice: Pair<Int, Long>? = null
    private var sea = 0
    private var seaWanted = false
    private var seaLoud = 0f
    private var seaFade: ValueAnimator? = null
    private var picked: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Many phones hold an app at 60 Hz until it asks for more.
        val screen = if (SDK_INT >= 30) display else @Suppress("DEPRECATION") windowManager.defaultDisplay
        val now = screen?.mode ?: return
        val fastest = screen.supportedModes
            .filter { it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight }
            .maxByOrNull { it.refreshRate } ?: return
        window.attributes = window.attributes.apply { preferredDisplayModeId = fastest.modeId }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (BuildConfig.UPDATES) Updates(this, flutterEngine.dartExecutor.binaryMessenger)
        Match3d(applicationContext, flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cricket/phone").setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> play(call.arguments as String)
                "commentary" -> playCommentary(call.arguments as String)
                "stopCommentary" -> stopCommentary()
                "load" -> (call.arguments as List<*>).forEach { load(it as String) }
                "sea" -> {
                    seaWanted = call.arguments as Boolean
                    moveSea()
                }
                "awake" -> if (call.arguments as Boolean) window.addFlags(FLAG_KEEP_SCREEN_ON) else window.clearFlags(FLAG_KEEP_SCREEN_ON)
                "browse" -> try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String)))
                } catch (_: ActivityNotFoundException) {
                }
                "share" -> {
                    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, call.arguments as String)
                    startActivity(Intent.createChooser(send, null))
                    result.success(true)
                    return@setMethodCallHandler
                }
                "picture" -> {
                    pick(result)
                    return@setMethodCallHandler
                }
                "about" -> {
                    val phone = if (Build.MODEL.startsWith(Build.MANUFACTURER, true)) Build.MODEL else "${Build.MANUFACTURER} ${Build.MODEL}"
                    result.success(listOf("${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", "$phone, Android ${Build.VERSION.RELEASE}"))
                    return@setMethodCallHandler
                }
            }
            result.success(null)
        }
    }

    private fun pick(result: MethodChannel.Result) {
        picked?.success(null)
        picked = result
        val chooser = if (SDK_INT >= 33) Intent(MediaStore.ACTION_PICK_IMAGES) else Intent(Intent.ACTION_GET_CONTENT)
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(chooser.setType("image/*"), PICTURE)
        } catch (_: ActivityNotFoundException) {
            picked = null
            result.success(null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICTURE) return
        val result = picked ?: return
        picked = null
        val uri = data?.data ?: return result.success(null)
        thread {
            val bytes = try {
                contentResolver.openInputStream(uri)?.use { it.readBytes() }
            } catch (_: IOException) {
                null
            }
            runOnUiThread { result.success(bytes) }
        }
    }

    private fun pool() = pool ?: SoundPool.Builder()
        .setMaxStreams(6)
        .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).build())
        .build()
        .also {
            it.setOnLoadCompleteListener { _, id, _ ->
                ready.add(id)
                pendingVoice?.let { (sample, at) ->
                    if (sample == id) {
                        pendingVoice = null
                        if (SystemClock.uptimeMillis() - at < 750) voiceStream = it.play(id, voiceLevel, voiceLevel, 2, 0, voiceRate)
                    }
                }
                if (id == sounds[SEA]) moveSea()
                if (SystemClock.uptimeMillis() - (asked.remove(id) ?: 0L) < LATE) it.play(id, 1f, 1f, 0, 0, 1f)
            }
            pool = it
        }

    private fun load(name: String): Int = sounds.getOrPut(name) {
        val loader = FlutterInjector.instance().flutterLoader()
        val file = try {
            assets.openFd(loader.getLookupKeyForAsset("assets/sounds/$name.m4a"))
        } catch (_: IOException) {
            assets.openFd(loader.getLookupKeyForAsset("assets/sounds/$name.wav"))
        }
        file.use { pool().load(it, 1) }
    }

    private fun play(name: String) {
        val id = load(name)
        if (id in ready) pool().play(id, 1f, 1f, 0, 0, 1f) else asked[id] = SystemClock.uptimeMillis()
    }

    private fun playCommentary(name: String) {
        stopCommentary()
        val id = load(name)
        val cue = name.substringAfterLast('-')
        val reaction = listOf("six", "four", "wicket", "bowled", "caught").any { cue.startsWith(it) }
        val quiet = listOf("single", "dot", "defended", "left").any { cue.startsWith(it) }
        voiceLevel = if (reaction) 1f else if (quiet) 0.78f else 0.9f
        voiceRate = if (reaction) 1.025f else if (quiet) 0.985f else 1f
        if (id in ready) voiceStream = pool().play(id, voiceLevel, voiceLevel, 2, 0, voiceRate)
        else pendingVoice = Pair(id, SystemClock.uptimeMillis())
    }

    private fun stopCommentary() {
        pendingVoice = null
        if (voiceStream != 0) pool?.stop(voiceStream)
        voiceStream = 0
    }

    /** Brings the waves in or takes them away, softly. They keep their place meanwhile. */
    private fun moveSea() {
        val id = load(SEA)
        if (id !in ready || !seaWanted && sea == 0) return
        val pool = pool()
        if (sea == 0) sea = pool.play(id, 0f, 0f, 1, -1, 1f) else if (seaWanted) pool.resume(sea)
        seaFade?.cancel()
        seaFade = ValueAnimator.ofFloat(seaLoud, if (seaWanted) 1f else 0f).apply {
            duration = if (seaWanted) 1500 else 250
            addUpdateListener {
                seaLoud = it.animatedValue as Float
                pool.setVolume(sea, seaLoud, seaLoud)
                if (seaLoud == 0f && !seaWanted) pool.pause(sea)
            }
            start()
        }
    }

    override fun onStop() {
        super.onStop()
        stopCommentary()
        pool?.autoPause()
    }

    override fun onStart() {
        super.onStart()
        pool?.autoResume()
    }

    override fun onDestroy() {
        seaFade?.cancel()
        pool?.release()
        super.onDestroy()
    }
}
