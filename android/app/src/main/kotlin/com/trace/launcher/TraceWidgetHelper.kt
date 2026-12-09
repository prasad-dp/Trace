package com.trace.launcher

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import android.widget.RemoteViews

internal object TraceWidgetHelper {
    fun updateWidgets(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        layoutResId: Int
    ) {
        val cfg = TraceOverlayPrefs.loadConfig(context)
        val useOverlay = cfg.overlayOnWidgetTap && Settings.canDrawOverlays(context)
        for (appWidgetId in appWidgetIds) {
            val pendingIntent = if (useOverlay) {
                val overlayIntent = Intent(context, TraceOverlayService::class.java).apply {
                    action = TraceOverlayService.ACTION_SHOW
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    PendingIntent.getForegroundService(
                        context,
                        appWidgetId + 10000,
                        overlayIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                } else {
                    PendingIntent.getService(
                        context,
                        appWidgetId + 10000,
                        overlayIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                }
            } else {
                val intent = Intent(context, MainActivity::class.java).apply {
                    putExtra(MainActivity.EXTRA_ROUTE, "draw")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                }
                PendingIntent.getActivity(
                    context,
                    appWidgetId,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            }
            val views = RemoteViews(context.packageName, layoutResId)
            views.setOnClickPendingIntent(R.id.trace_widget_root, pendingIntent)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    fun refreshAllWidgets(context: Context) {
        val awm = AppWidgetManager.getInstance(context)
        val targets = listOf(
            TraceCircularWidgetProvider::class.java to R.layout.trace_circular_widget,
            TraceRoundedWidgetProvider::class.java to R.layout.trace_rounded_widget,
            TraceWidgetProvider::class.java to R.layout.trace_widget
        )
        for ((cls, layout) in targets) {
            val ids = awm.getAppWidgetIds(ComponentName(context, cls))
            if (ids.isNotEmpty()) {
                updateWidgets(context, awm, ids, layout)
            }
        }
    }
}
