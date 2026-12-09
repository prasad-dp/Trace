package com.trace.launcher

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

/** Pill-shaped 2x1 rounded home-screen widget that opens Trace into the Draw Pad. */
class TraceRoundedWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        TraceWidgetHelper.updateWidgets(
            context,
            appWidgetManager,
            appWidgetIds,
            R.layout.trace_rounded_widget
        )
    }
}
