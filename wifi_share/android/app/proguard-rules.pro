# Proguard rules for wifi_share

# Flutter-specific rules are automatically handled by the Flutter Gradle Plugin.
# If you use specific reflection-based libraries (like sqflite or ffi), you can add custom keep rules here.

-keep class com.tekartik.sqflite.** { *; }
-dontwarn com.tekartik.sqflite.**
