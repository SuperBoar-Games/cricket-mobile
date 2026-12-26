package com.example.cricket

import android.content.Context
import android.content.res.AssetManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Surface
import androidx.annotation.Keep
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry.SurfaceProducer
import kotlin.concurrent.thread

/** Holds how many times in a row this version of the app opened the view and never came to a first picture. */
private const val OPENING = "opening${BuildConfig.VERSION_CODE}"

/**
 * Hands the 3D view of lib/match3d.dart its surface and its orders. The view lives on a thread of its own in libmatch3d.so
 * (match3d/scene/app/android.cpp); nothing here waits for it.
 */
class Match3d(private val context: Context, engine: FlutterEngine) : MethodChannel.MethodCallHandler, SurfaceProducer.Callback {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "cricket/match3d").apply { setMethodCallHandler(this@Match3d) }
    private val textures = engine.renderer
    private val main = Handler(Looper.getMainLooper())
    private val notes = context.getSharedPreferences("match3d", Context.MODE_PRIVATE)

    private var producer: SurfaceProducer? = null
    private var view = 0L

    /** Counts the openings, so that what an older view still says is not taken for the new one's. */
    private var turn = 0

    /** What was wanted before the library was there. */
    private var waiting = ArrayList<() -> Unit>()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "open" -> return result.success(open(call.argument<Int>("width")!!, call.argument<Int>("height")!!, call.argument<Int>("level")!!))
            "size" -> producer?.let {
                it.setSize(call.argument("width")!!, call.argument("height")!!)
                surface()
            }
            "ball" -> {
                val numbers = call.argument<FloatArray>("numbers")!!
                val seconds = call.argument<Double>("seconds")!!
                val pace = call.argument<Double>("pace")!!.toFloat()
                val lasts = call.argument<Double>("lasts")!!
                val asked = System.nanoTime()
                order {
                    val passed = (System.nanoTime() - asked) / 1e9
                    ball(view, numbers, (seconds + passed / pace).toFloat(), pace, (lasts - passed).toFloat())
                }
            }
            "soon" -> {
                val numbers = call.arguments as FloatArray
                order { soon(view, numbers) }
            }
            "see" -> {
                val sees = call.arguments as Boolean
                order { see(view, sees) }
            }
            "close" -> close()
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    /** The texture to show, or null when the last try on this phone took the app down with it. */
    private fun open(width: Int, height: Int, level: Int): Long? {
        close()
        if (notes.getInt(OPENING, 0) >= 2) return null
        notes.edit().putInt(OPENING, notes.getInt(OPENING, 0) + 1).apply()
        val mine = ++turn
        val made = textures.createSurfaceProducer().also { producer = it }
        made.setSize(width, height)
        made.setCallback(this)
        thread(name = "match3d-load") {
            val loaded = try {
                System.loadLibrary("match3d")
                true
            } catch (e: UnsatisfiedLinkError) {
                Log.w("match3d", "This phone cannot load it", e)
                false
            }
            main.post {
                if (mine != turn) return@post
                if (!loaded) return@post said(mine, BROKEN, 0)
                view = open(context.assets, level, mine)
                surface()
                waiting.forEach { it() }
                waiting.clear()
            }
        }
        return made.id()
    }

    private fun order(what: () -> Unit) {
        if (view != 0L) what() else if (producer != null) waiting.add(what)
    }

    private fun surface() {
        val from = producer ?: return
        if (view != 0L) window(view, from.surface, from.width, from.height)
    }

    override fun onSurfaceAvailable() = surface()

    override fun onSurfaceCleanup() {
        if (view != 0L) window(view, null, 0, 0)
    }

    private fun close() {
        turn++
        waiting.clear()
        // Closed in good order before it could draw: no crash either
        if (producer != null) notes.edit().remove(OPENING).apply()
        if (view != 0L) close(view)
        view = 0
        producer?.setCallback(null)
        producer?.release()
        producer = null
    }

    /** From the thread of the view that was opened as `from`. */
    @Keep
    private fun said(from: Int, word: Int, number: Int) {
        main.post {
            if (from != turn) return@post
            // It drew, so what was noted before opening it was no crash
            if (word == SHOWN || word == BROKEN) notes.edit().remove(OPENING).apply()
            channel.invokeMethod("said", listOf(word, number))
        }
    }

    private external fun open(assets: AssetManager, level: Int, turn: Int): Long
    private external fun window(view: Long, surface: Surface?, width: Int, height: Int)
    private external fun ball(view: Long, numbers: FloatArray, seconds: Float, pace: Float, lasts: Float)
    private external fun soon(view: Long, numbers: FloatArray)
    private external fun see(view: Long, sees: Boolean)
    private external fun close(view: Long)

    private companion object {
        const val SHOWN = 0
        const val BROKEN = 2
    }
}
