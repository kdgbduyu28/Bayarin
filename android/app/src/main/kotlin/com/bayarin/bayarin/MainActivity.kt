package com.bayarin.bayarin

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    /** The bill tapped on the home-screen widget, until Dart takes it. */
    private var openedBill: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // An activity that Android restores still has its old intent.
        if (savedInstanceState == null) openedBill = tappedBill(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openedBill = tappedBill(intent) ?: return
        channel?.invokeMethod("opened", null)
    }

    /** Reopening the app from the recents list repeats the intent; that is not a tap. */
    private fun tappedBill(intent: Intent?): String? =
        intent?.takeIf { it.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0 }
            ?.getStringExtra(DueWidget.EXTRA_BILL)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bayarin/widget").apply {
            setMethodCallHandler { call, result ->
                when {
                    call.method == "takeOpened" -> {
                        result.success(openedBill)
                        openedBill = null
                    }
                    // Lets the emulator test check the drawing without a launcher.
                    call.method == "render" && isDebuggable -> result.success(
                        DueWidget.renderedTexts(
                            applicationContext,
                            call.argument<Int>("width")!!,
                            call.argument<Int>("height")!!,
                        ),
                    )
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private val isDebuggable: Boolean
        get() = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
}
