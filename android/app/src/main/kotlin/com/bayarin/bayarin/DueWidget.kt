package com.bayarin.bayarin

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.RemoteViews
import android.widget.TextView
import org.json.JSONException
import org.json.JSONObject
import java.time.LocalDate
import java.time.ZoneId

/**
 * Draws the snapshot that lib/logic/widget_snapshot.dart saves. All the wording and the
 * choice of bills is done there, one entry per day; this picks today's and makes it fit.
 */
internal object DueWidget {
    /** Where the shared_preferences plugin keeps HomeWidget.snapshotKey. */
    const val SNAPSHOT_KEY = "flutter.bayarin.widget.v1"
    private const val PREFERENCES = "FlutterSharedPreferences"

    const val ACTION_NEW_DAY = "com.bayarin.bayarin.WIDGET_NEW_DAY"
    const val EXTRA_BILL = "com.bayarin.bayarin.BILL"

    private const val ALARM_WINDOW_MS = 10 * 60 * 1000L
    private val MANILA: ZoneId = ZoneId.of("Asia/Manila")

    /** Matches padding and minHeight in the layouts. */
    private const val PADDING_DP = 12f
    private const val ROW_PADDING_DP = 8f
    private const val MIN_ROW_DP = 48f

    /** A line of text is about this much taller than its text size. */
    private const val LINE_HEIGHT = 1.35f

    fun preferences(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    /** Redraws every placed widget and sets the alarm for the next midnight. */
    fun refresh(context: Context) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        val ids = manager.getAppWidgetIds(ComponentName(context, DueWidgetProvider::class.java))
        if (ids.isEmpty()) return
        val day = today(context)
        for (id in ids) manager.updateAppWidget(id, render(context, day, manager.getAppWidgetOptions(id)))
        scheduleNewDay(context)
    }

    // --- What to show ---

    private class Row(val bill: String, val name: String, val due: String, val amount: String?, val late: Boolean, val say: String)

    private class Day(
        val title: String,
        val headline: String,
        val detail: String,
        val say: String,
        val count: Int,
        val rows: List<Row>,
        val more: String,
    )

    private fun today(context: Context): Day {
        var stale = context.getString(R.string.widget_open_app)
        try {
            val saved = preferences(context).getString(SNAPSHOT_KEY, null)
            if (saved != null) {
                val snapshot = JSONObject(saved)
                stale = snapshot.getString("stale")
                // Missing once the app has not been opened for a month.
                val day = snapshot.getJSONObject("days").optJSONObject(LocalDate.now(MANILA).toString())
                if (day != null) return parse(day, snapshot.getString("more"))
            }
        } catch (e: JSONException) {
            // Falls through to asking for the app, which saves a fresh one.
        }
        return Day("Bayarin", "", stale, "Bayarin. $stale", 0, emptyList(), "")
    }

    private fun parse(day: JSONObject, more: String): Day {
        val rows = day.getJSONArray("rows")
        return Day(
            title = day.getString("title"),
            headline = day.getString("headline"),
            detail = day.getString("detail"),
            say = day.getString("say"),
            count = day.getInt("count"),
            rows = List(rows.length()) { i ->
                val r = rows.getJSONObject(i)
                Row(
                    bill = r.getString("bill"),
                    name = r.getString("name"),
                    due = r.getString("due"),
                    amount = if (r.has("amount")) r.getString("amount") else null,
                    late = r.getBoolean("late"),
                    say = r.getString("say"),
                )
            },
            more = more,
        )
    }

    // --- Drawing ---

    private fun render(context: Context, day: Day, options: Bundle): RemoteViews {
        fun size(key: String, fallback: Int) = options.getInt(key).takeIf { it > 0 } ?: fallback
        val narrow = size(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
        val wide = size(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, narrow)
        val short = size(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
        val tall = size(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, short)
        // Launchers report landscape as the widest and shortest, portrait the other way round.
        return RemoteViews(render(context, day, wide, short), render(context, day, narrow, tall))
    }

    private fun render(context: Context, day: Day, widthDp: Int, heightDp: Int): RemoteViews {
        // Text sizes in dp at the phone's font size setting.
        val small = spToDp(context, 12f) * LINE_HEIGHT
        val name = spToDp(context, 14f) * LINE_HEIGHT
        val headline = spToDp(context, 20f) * LINE_HEIGHT

        // Too little room beside the name for an amount: put it under the name instead.
        val stacked = widthDp < 230 * spToDp(context, 14f) / 14f
        val lines = if (stacked) 2 else 1
        val rowHeight = maxOf(MIN_ROW_DP, name + small * lines + ROW_PADDING_DP)
        val free = heightDp - 2 * PADDING_DP - small - headline - (if (day.detail.isEmpty()) 0f else small * lines)
        val shown = rowsThatFit(day, free, rowHeight, small)

        val views = RemoteViews(context.packageName, R.layout.widget_due)
        views.setTextViewText(R.id.widget_title, day.title)
        showText(views, R.id.widget_headline, day.headline)
        showText(views, R.id.widget_detail, day.detail)
        views.setContentDescription(R.id.widget_header, day.say)
        views.setOnClickPendingIntent(android.R.id.background, openApp(context, 0, null))

        views.removeAllViews(R.id.widget_rows)
        day.rows.take(shown).forEachIndexed { i, row ->
            views.addView(R.id.widget_rows, renderRow(context, row, i, stacked))
        }
        val left = day.count - shown
        // With no rows at all, the header already says how many there are.
        showText(views, R.id.widget_more, if (shown > 0 && left > 0) day.more.replace("{n}", "$left") else "")
        return views
    }

    private fun renderRow(context: Context, row: Row, index: Int, stacked: Boolean): RemoteViews {
        // Two layouts, so the colors come from resources and follow light and dark.
        val views = RemoteViews(context.packageName, if (row.late) R.layout.widget_row_late else R.layout.widget_row)
        views.setTextViewText(R.id.widget_row_name, row.name)
        val due = if (stacked && row.amount != null) "${row.amount} · ${row.due}" else row.due
        views.setTextViewText(R.id.widget_row_due, due)
        showText(views, R.id.widget_row_amount, if (stacked) "" else row.amount.orEmpty())
        views.setContentDescription(R.id.widget_row, row.say)
        views.setOnClickPendingIntent(R.id.widget_row, openApp(context, index + 1, row.bill))
        return views
    }

    private fun rowsThatFit(day: Day, free: Float, row: Float, more: Float): Int {
        val fit = maxOf(0, (free / row).toInt())
        if (day.count <= fit) return day.rows.size
        return minOf(day.rows.size, maxOf(0, ((free - more) / row).toInt()))
    }

    private fun showText(views: RemoteViews, id: Int, text: String) {
        views.setTextViewText(id, text)
        views.setViewVisibility(id, if (text.isEmpty()) View.GONE else View.VISIBLE)
    }

    private fun spToDp(context: Context, sp: Float): Float {
        val metrics = context.resources.displayMetrics
        return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, sp, metrics) / metrics.density
    }

    /** [slot] keeps the intents apart: Android ignores extras when it compares them. */
    private fun openApp(context: Context, slot: Int, bill: String?): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        if (bill != null) intent.putExtra(EXTRA_BILL, bill)
        return PendingIntent.getActivity(
            context, slot, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /** Inflates the widget the way a launcher does and lists what can be read on it. */
    fun renderedTexts(context: Context, widthDp: Int, heightDp: Int): List<String> {
        val root = render(context, today(context), widthDp, heightDp).apply(context, FrameLayout(context))
        val texts = mutableListOf<String>()
        fun collect(view: View) {
            if (view.visibility != View.VISIBLE) return
            if (view is TextView) texts += view.text.toString()
            if (view is ViewGroup) for (i in 0 until view.childCount) collect(view.getChildAt(i))
        }
        collect(root)
        return texts
    }

    // --- Midnight ---

    /**
     * An inexact alarm that does not wake the phone: if it is asleep at midnight, the widget
     * turns over when it next wakes. Needs no permission.
     */
    private fun scheduleNewDay(context: Context) {
        val midnight = LocalDate.now(MANILA).plusDays(1).atStartOfDay(MANILA).toInstant().toEpochMilli()
        context.getSystemService(AlarmManager::class.java)
            ?.setWindow(AlarmManager.RTC, midnight, ALARM_WINDOW_MS, newDay(context))
    }

    fun cancelNewDay(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(newDay(context))
    }

    private fun newDay(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, DueWidgetProvider::class.java).setAction(ACTION_NEW_DAY),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}
