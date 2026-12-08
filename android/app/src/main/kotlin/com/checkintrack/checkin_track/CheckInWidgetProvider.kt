package com.checkintrack.checkin_track

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import java.util.Locale
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

class CheckInWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val rawSnapshot = widgetData.getString(SNAPSHOT_KEY, null)
        val snapshot = parseSnapshot(rawSnapshot)

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.checkin_widget)
            bindSnapshot(context, views, snapshot)
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun bindSnapshot(
        context: Context,
        views: RemoteViews,
        snapshot: ParsedSnapshot?,
    ) {
        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

        if (snapshot == null) {
            views.setTextViewText(R.id.widget_title, "My Weekly Focus & Tasks")
            views.setTextViewText(R.id.widget_subtitle, "Tap to start this week's check-in")
            views.setTextViewText(R.id.widget_avg_badge, "0.0/10")
            views.setTextViewText(R.id.widget_focus_status, "0/10")
            views.setTextViewText(R.id.widget_focus_title, "No weekly focus set yet")
            views.setProgressBar(R.id.widget_focus_progress, 10, 0, false)
            views.setViewVisibility(R.id.widget_empty_tasks, View.VISIBLE)
            views.setViewVisibility(R.id.widget_more_tasks, View.GONE)
            for (slot in TASK_SLOTS) {
                views.setViewVisibility(slot.containerId, View.GONE)
            }
            return
        }

        views.setTextViewText(
            R.id.widget_title,
            "${snapshot.ownerName}'s Weekly Focus & Tasks",
        )
        views.setTextViewText(
            R.id.widget_subtitle,
            "${snapshot.weekLabel} • ${snapshot.completedTasks}/${snapshot.totalTasks} tasks done",
        )
        views.setTextViewText(
            R.id.widget_avg_badge,
            String.format(Locale.US, "%.1f/10", snapshot.averageRating),
        )

        val focusBadge = if (snapshot.focusCompleted) {
            "✓ Done • ${snapshot.focusRating}/10"
        } else {
            "Active • ${snapshot.focusRating}/10"
        }
        views.setTextViewText(R.id.widget_focus_status, focusBadge)
        views.setTextViewText(
            R.id.widget_focus_title,
            snapshot.focusTitle.ifBlank { "No weekly focus set yet" },
        )
        views.setProgressBar(
            R.id.widget_focus_progress,
            10,
            snapshot.focusRating.coerceIn(0, 10),
            false,
        )

        if (snapshot.tasks.isEmpty()) {
            views.setViewVisibility(R.id.widget_empty_tasks, View.VISIBLE)
        } else {
            views.setViewVisibility(R.id.widget_empty_tasks, View.GONE)
        }

        for ((index, slot) in TASK_SLOTS.withIndex()) {
            if (index < snapshot.tasks.size) {
                val task = snapshot.tasks[index]
                val prefix = if (task.isCompleted) "✓" else "○"
                views.setViewVisibility(slot.containerId, View.VISIBLE)
                views.setTextViewText(slot.titleId, "$prefix ${task.title}")
                views.setTextViewText(slot.ratingId, "${task.rating}/10")
                views.setProgressBar(
                    slot.progressId,
                    10,
                    task.rating.coerceIn(0, 10),
                    false,
                )
            } else {
                views.setViewVisibility(slot.containerId, View.GONE)
            }
        }

        val remaining = snapshot.tasks.size - TASK_SLOTS.size
        if (remaining > 0) {
            views.setViewVisibility(R.id.widget_more_tasks, View.VISIBLE)
            views.setTextViewText(R.id.widget_more_tasks, "+$remaining more in Check-In")
        } else {
            views.setViewVisibility(R.id.widget_more_tasks, View.GONE)
        }
    }

    private fun parseSnapshot(rawJson: String?): ParsedSnapshot? {
        if (rawJson.isNullOrBlank()) {
            return null
        }
        return try {
            val obj = JSONObject(rawJson)
            val tasksArray = obj.optJSONArray("tasks") ?: JSONArray()
            val parsedTasks = mutableListOf<ParsedTask>()
            for (i in 0 until tasksArray.length()) {
                val item = tasksArray.optJSONObject(i) ?: continue
                parsedTasks.add(
                    ParsedTask(
                        title = item.optString("title", ""),
                        rating = item.optInt("rating", 0).coerceIn(0, 10),
                        isCompleted = item.optBoolean("isCompleted", false),
                    ),
                )
            }
            ParsedSnapshot(
                weekLabel = obj.optString("weekLabel", ""),
                ownerName = obj.optString("ownerName", "My"),
                averageRating = obj.optDouble("averageRating", 0.0),
                focusTitle = obj.optString("focusTitle", ""),
                focusRating = obj.optInt("focusRating", 0).coerceIn(0, 10),
                focusCompleted = obj.optBoolean("focusCompleted", false),
                completedTasks = obj.optInt("completedTaskCount", 0),
                totalTasks = obj.optInt("totalTaskCount", parsedTasks.size),
                tasks = parsedTasks,
            )
        } catch (_: JSONException) {
            null
        }
    }

    private data class TaskSlot(
        val containerId: Int,
        val titleId: Int,
        val ratingId: Int,
        val progressId: Int,
    )

    private data class ParsedTask(
        val title: String,
        val rating: Int,
        val isCompleted: Boolean,
    )

    private data class ParsedSnapshot(
        val weekLabel: String,
        val ownerName: String,
        val averageRating: Double,
        val focusTitle: String,
        val focusRating: Int,
        val focusCompleted: Boolean,
        val completedTasks: Int,
        val totalTasks: Int,
        val tasks: List<ParsedTask>,
    )

    companion object {
        private const val SNAPSHOT_KEY = "checkin_widget_snapshot"

        private val TASK_SLOTS = listOf(
            TaskSlot(
                R.id.task_slot_1,
                R.id.task_slot_1_title,
                R.id.task_slot_1_rating,
                R.id.task_slot_1_progress,
            ),
            TaskSlot(
                R.id.task_slot_2,
                R.id.task_slot_2_title,
                R.id.task_slot_2_rating,
                R.id.task_slot_2_progress,
            ),
            TaskSlot(
                R.id.task_slot_3,
                R.id.task_slot_3_title,
                R.id.task_slot_3_rating,
                R.id.task_slot_3_progress,
            ),
        )
    }
}
