package com.example.cricket

import android.animation.ValueAnimator
import android.content.ActivityNotFoundException
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.SoundPool
import android.net.Uri
import android.os.Build
import android.os.Build.VERSION.SDK_INT
import android.os.Bundle
import android.os.SystemClock
import android.provider.MediaStore
import android.speech.tts.TextToSpeech
import android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.io.File
import kotlin.concurrent.thread

private const val PICTURE = 71
private const val SEA = "home"

/** Milliseconds after which a sound no longer fits what is on the screen. */
private const val LATE = 200

/** Plays the short sounds without delay, keeps the screen on during an auction, and lets the player choose a picture. */
class MainActivity : FlutterActivity() {
    private var pool: SoundPool? = null
    private var commentary: MediaPlayer? = null
    private val voiceDirectory get() = File(filesDir, "voices")
    private var auctionSpeech: TextToSpeech? = null
    private var auctionVoiceReady = false
    private var pendingAuctionCall: String? = null
    private val sounds = HashMap<String, Int>()
    private val ready = HashSet<Int>()

    /** When a sound was wanted that is not read yet. */
    private val asked = HashMap<Int, Long>()

    private var sea = 0
    private var seaWanted = false
    private var seaLoud = 0f
    private var seaFade: ValueAnimator? = null
    private var picked: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The app's first picture is the same as Android's. Fading that out would hide the ball, which comes right away.
        if (SDK_INT >= 31) splashScreen.setOnExitAnimationListener { it.remove() }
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
                "voiceDirectory" -> {
                    val folder = voiceDirectory
                    result.success(if (folder.isDirectory || folder.mkdirs()) folder.absolutePath else null)
                    return@setMethodCallHandler
                }
                "playCommentary" -> {
                    result.success(playCommentary(call.arguments as String))
                    return@setMethodCallHandler
                }
                "stopCommentary" -> stopCommentary()
                "commentaryLevels" -> {
                    commentaryLevel = (call.argument<Number>("voice")?.toFloat() ?: 1f).coerceIn(0f, 1f)
                    ambienceLevel = (call.argument<Number>("ambience")?.toFloat() ?: 1f).coerceIn(0f, 1f)
                    commentary?.setVolume(commentaryLevel, commentaryLevel)
                }
                "auctionSpeech" -> auctionSay(call.argument<String>("text").orEmpty(), call.argument<Boolean>("after") == true)
                "stopAuctionSpeech" -> stopAuctionSpeech()
                "auctionVoiceBusy" -> {
                    result.success(pendingAuctionCall != null || auctionSpeech?.isSpeaking == true)
                    return@setMethodCallHandler
                }
                "auctionReaction" -> {
                    val text = call.argument<String>("text").orEmpty()
                    val free = auctionVoiceReady && pendingAuctionCall == null && auctionSpeech?.isSpeaking == false
                    result.success(free && text.isNotBlank() &&
                        auctionSpeech?.speak(text, TextToSpeech.QUEUE_ADD, null, "auction-reaction") == TextToSpeech.SUCCESS)
                    return@setMethodCallHandler
                }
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
                "timezone" -> {
                    result.success(java.util.TimeZone.getDefault().id)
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

    private var commentaryLevel = 1f
    private var ambienceLevel = 1f
    private val matchSounds = setOf("toss", "pitch", "bat1", "bat2", "bat3", "gloves", "four", "six", "wicket", "wicketAgainst", "win", "loss")
    private fun loud(name: String): Float = if (name in matchSounds) ambienceLevel * (if (commentary != null) 0.3f else 1f) else 1f

    private fun playCommentary(name: String): Int? {
        stopCommentary()
        if (!name.matches(Regex("([a-z]+-[a-zA-Z]+-[a-f0-9]{16}\\.m4a|Gullyverse_[A-Za-z0-9_]+\\.mp3|A(?:00[1-9]|0[1-9][0-9]|100)\\.wav)"))) return null
        val file = File(voiceDirectory, name)
        if (!file.isFile) return null
        val player = MediaPlayer()
        return try {
            player.setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
            player.setDataSource(file.absolutePath)
            player.prepare()
            commentary = player
            player.setOnCompletionListener { if (commentary == it) stopCommentary() }
            player.setVolume(commentaryLevel, commentaryLevel)
            player.start()
            player.duration
        } catch (_: IOException) {
            player.release()
            commentary = null
            null
        } catch (_: IllegalStateException) {
            player.release()
            commentary = null
            null
        }
    }

    private fun stopCommentary() {
        val player = commentary
        commentary = null
        player?.release()
    }

    private fun auctionSay(text: String, after: Boolean = false) {
        if (text.isBlank()) return
        if (auctionSpeech == null) {
            pendingAuctionCall = text
            auctionSpeech = TextToSpeech(applicationContext) { status ->
                runOnUiThread {
                    val speech = auctionSpeech ?: return@runOnUiThread
                    if (status != TextToSpeech.SUCCESS) return@runOnUiThread
                    val voice = speech.voices.orEmpty()
                        .filter { !it.isNetworkConnectionRequired && it.locale.language == "en" }
                        .sortedWith(compareByDescending<android.speech.tts.Voice> { it.locale.country == "IN" }.thenByDescending { it.quality })
                        .firstOrNull()
                    if (voice != null) {
                        speech.voice = voice
                        speech.setSpeechRate(1.03f)
                        auctionVoiceReady = true
                        pendingAuctionCall?.let { auctionSay(it) }
                    }
                    pendingAuctionCall = null
                }
            }
        } else if (auctionVoiceReady) {
            auctionSpeech?.speak(text, if (after) TextToSpeech.QUEUE_ADD else TextToSpeech.QUEUE_FLUSH, null, "auction")
        } else {
            pendingAuctionCall = text
        }
    }

    private fun stopAuctionSpeech() {
        pendingAuctionCall = null
        auctionSpeech?.stop()
    }

    override fun onPause() {
        stopCommentary()
        stopAuctionSpeech()
        super.onPause()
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
        if (id in ready) pool().play(id, loud(name), loud(name), 0, 0, 1f) else asked[id] = SystemClock.uptimeMillis()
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
        pool?.autoPause()
    }

    override fun onStart() {
        super.onStart()
        pool?.autoResume()
    }

    override fun onDestroy() {
        stopAuctionSpeech()
        auctionSpeech?.shutdown()
        auctionSpeech = null
        seaFade?.cancel()
        pool?.release()
        super.onDestroy()
    }
}
