package com.bayarin.bayarin

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle

/** The "due this week" home-screen widget. [DueWidget] does the drawing. */
class DueWidgetProvider : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            // Midnight, and whatever moves or drops the midnight alarm.
            DueWidget.ACTION_NEW_DAY,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> DueWidget.refresh(context)
        }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = DueWidget.refresh(context)

    /** Resized, or the screen layout changed. */
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        DueWidget.refresh(context)

    /** The last widget was removed. */
    override fun onDisabled(context: Context) = DueWidget.cancelNewDay(context)
}
