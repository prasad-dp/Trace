package com.trace.launcher

import android.app.Activity
import android.os.Bundle
import android.provider.Settings

/**
 * 1ms translucent trampoline launched from Quick Settings Tile (on Android 12+)
 * so the notification shade collapses cleanly and immediately opens TraceOverlayService.
 */
class TraceOverlayTrampolineActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Settings.canDrawOverlays(this)) {
            TraceOverlayService.start(this)
        }
        finish()
        overridePendingTransition(0, 0)
    }
}
