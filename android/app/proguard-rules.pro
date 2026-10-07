# Rely on Flutter's rules, manifest components and dependency consumer rules
# (including @Keep) for JNI, reflection and notification model retention.
# Package-wide keeps here would prevent shrinking and optimization.

# Move classes eligible for obfuscation into the root package.
-repackageclasses

# Remove debug, verbose and info Android log calls from release builds.
-assumenosideeffects class android.util.Log {
    public static *** d(...);
    public static *** v(...);
    public static *** i(...);
}
