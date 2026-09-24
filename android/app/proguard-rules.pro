# R8 is enabled for release builds. Flutter's own engine classes and the
# plugins below use reflection/JNI, so keep them from being stripped or renamed.

# Flutter engine + embedding
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Firebase (Messaging registers services/receivers by name from the manifest)
-keep class com.google.firebase.** { *; }
-dontwarn com.google.firebase.**

# flutter_local_notifications keeps notification payload classes via Gson
-keep class com.dexterous.** { *; }
-keep class * extends com.dexterous.flutterlocalnotifications.models.** { *; }

# Strip Android log calls from the release binary so nothing this app or its
# plugins log can leak on a production device.
-assumenosideeffects class android.util.Log {
    public static *** d(...);
    public static *** v(...);
    public static *** i(...);
}
