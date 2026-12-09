package com.trace.launcher

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

/** Wide 4x1 banner home-screen widget that opens Trace into the Draw Pad. */
class TraceWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        TraceWidgetHelper.updateWidgets(
            context,
            appWidgetManager,
            appWidgetIds,
            R.layout.trace_widget
        )
    }
}
