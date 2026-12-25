package com.bayarin.bayarin

import android.app.Application
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper

/**
 * Redraws the home-screen widget whenever Dart saves a new snapshot, from the app or from
 * the background engine that runs a reminder's button. Both are in this process.
 */
class BayarinApplication : Application() {
    // SharedPreferences only holds listeners weakly, so this has to be a field.
    private val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
        if (key == null || key == DueWidget.SNAPSHOT_KEY) DueWidget.refresh(this)
    }

    override fun onCreate() {
        super.onCreate()
        DueWidget.preferences(this).registerOnSharedPreferenceChangeListener(listener)
        // Catches a snapshot saved just before the process was last killed.
        Handler(Looper.getMainLooper()).post { DueWidget.refresh(this) }
    }
}
