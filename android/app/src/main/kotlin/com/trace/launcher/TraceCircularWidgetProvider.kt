package com.trace.launcher

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

/** Compact 1x1 circular home-screen widget that opens Trace into the Draw Pad. */
class TraceCircularWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        TraceWidgetHelper.updateWidgets(
            context,
            appWidgetManager,
            appWidgetIds,
            R.layout.trace_circular_widget
        )
    }
}
