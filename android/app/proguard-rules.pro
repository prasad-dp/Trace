# Keep Trace launcher entry points, services, and widgets intact under R8 minification.
-keep class com.trace.launcher.** { *; }
-dontwarn com.google.errorprone.annotations.**
