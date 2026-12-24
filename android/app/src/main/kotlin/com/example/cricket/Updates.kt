package com.example.cricket

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.app.PendingIntent.FLAG_MUTABLE
import android.app.PendingIntent.FLAG_UPDATE_CURRENT
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.content.pm.PackageInstaller.SessionParams
import android.net.ConnectivityManager
import android.os.Build.VERSION.SDK_INT
import android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
import androidx.lifecycle.Lifecycle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import kotlin.concurrent.thread

/** Installs a newer version of this app from a file. Only in builds that know where its releases are. */
class Updates(private val activity: FlutterActivity, messenger: BinaryMessenger) {
    private val app = activity.applicationContext
    private val installer = app.packageManager.packageInstaller
    private val channel = MethodChannel(messenger, "cricket/updates")

    /** The session whose answers count, and whether Android may ask the person about it. */
    private var current = -1
    private var ask = false

    private val answers = object : BroadcastReceiver() {
        @Suppress("DEPRECATION")
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1) != current) return
            val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
            val question = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
            if (status == PackageInstaller.STATUS_PENDING_USER_ACTION && ask && question != null) {
                activity.startActivity(question)
            } else {
                drop()
                channel.invokeMethod("status", mapOf("status" to status, "why" to intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)))
            }
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "here" -> result.success(here())
                "sha256" -> thread {
                    val sum = runCatching { sha256(File(call.arguments as String)) }.getOrNull()
                    activity.runOnUiThread { result.success(sum) }
                }
                "install" -> {
                    ask = call.argument<Boolean>("ask")!!
                    install(File(call.argument<String>("file")!!), result)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun here(): Map<String, Any?> {
        val info = app.packageManager.getPackageInfo(app.packageName, 0)
        val net = app.getSystemService(ConnectivityManager::class.java)
        return mapOf(
            "name" to info.versionName,
            "code" to if (SDK_INT >= 28) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong(),
            "online" to (net.activeNetwork != null),
            "metered" to net.isActiveNetworkMetered,
            "busy" to busy(),
        )
    }

    /** An auction and a match keep the screen on, also while the app is in the background. */
    private fun busy() = activity.window.attributes.flags and FLAG_KEEP_SCREEN_ON != 0

    private fun sha256(file: File): String {
        val sum = MessageDigest.getInstance("SHA-256")
        val part = ByteArray(1 shl 16)
        file.inputStream().use { while (true) { val n = it.read(part); if (n < 0) break; sum.update(part, 0, n) } }
        return sum.digest().joinToString("") { "%02x".format(it) }
    }

    private fun install(file: File, result: MethodChannel.Result) {
        drop()
        thread {
            val done = runCatching {
                installer.mySessions.forEach { installer.abandonSession(it.sessionId) }
                val params = SessionParams(SessionParams.MODE_FULL_INSTALL).apply {
                    setAppPackageName(app.packageName)
                    setSize(file.length())
                    if (SDK_INT >= 31) setRequireUserAction(SessionParams.USER_ACTION_NOT_REQUIRED)
                }
                val id = installer.createSession(params)
                installer.openSession(id).use { session ->
                    session.openWrite("app", 0, file.length()).use { out ->
                        file.inputStream().use { it.copyTo(out, 1 shl 16) }
                        session.fsync(out)
                    }
                }
                id
            }
            activity.runOnUiThread {
                done.onSuccess {
                    // Without the person's word, only while they are away: Android closes the app to replace it.
                    val away = !activity.lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)
                    if (ask || away && !busy()) commit(it) else installer.abandonSession(it)
                    result.success(null)
                }.onFailure { result.error("install", it.message, null) }
            }
        }
    }

    @SuppressLint("UnspecifiedRegisterReceiverFlag")
    private fun commit(id: Int) {
        val action = "${app.packageName}.UPDATE"
        if (SDK_INT >= 33) app.registerReceiver(answers, IntentFilter(action), Context.RECEIVER_NOT_EXPORTED)
        else app.registerReceiver(answers, IntentFilter(action))
        current = id
        val flags = FLAG_UPDATE_CURRENT or if (SDK_INT >= 31) FLAG_MUTABLE else 0
        val answer = PendingIntent.getBroadcast(app, 0, Intent(action).setPackage(app.packageName), flags)
        installer.openSession(id).use { it.commit(answer.intentSender) }
    }

    private fun drop() {
        if (current < 0) return
        app.unregisterReceiver(answers)
        runCatching { installer.abandonSession(current) }
        current = -1
    }
}
