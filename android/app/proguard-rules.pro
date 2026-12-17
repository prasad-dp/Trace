# Keep only manifest-declared Android entry points intact while letting R8
# obfuscate and shrink internal helpers (billing vault, recognizer, action runner).
-keep public class com.trace.launcher.MainActivity { *; }
-keep public class com.trace.launcher.TraceTileService { *; }
-keep public class com.trace.launcher.TraceOverlayService { *; }
-keep public class com.trace.launcher.TraceFloatingBubbleService { *; }
-keep public class com.trace.launcher.TraceOverlayTrampolineActivity { *; }
-keep public class com.trace.launcher.TraceWidgetProvider { *; }
-keep public class com.trace.launcher.TraceCircularWidgetProvider { *; }
-keep public class com.trace.launcher.TraceRoundedWidgetProvider { *; }

-dontwarn com.google.errorprone.annotations.**
