# Flutter
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.app.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-dontwarn io.flutter.**

# Kotlin / coroutines
-keep class kotlinx.coroutines.** { *; }
-dontwarn kotlinx.coroutines.**

# OkHttp / Okio (used by Supabase HTTP client)
-dontwarn okhttp3.**
-dontwarn okio.**
-keep class okhttp3.** { *; }
-keep class okio.** { *; }

# flutter_secure_storage — keystore + cipher access
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}
-keep class androidx.security.crypto.** { *; }
-dontwarn androidx.security.crypto.**

# Supabase / GoTrue (defensive — keep public API + reflective ctors)
-keep class io.supabase.** { *; }
-keep class com.supabase.** { *; }
-dontwarn io.supabase.**
-dontwarn com.supabase.**

# Annotations + reflection
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod
-keepattributes SourceFile, LineNumberTable

# Keep generic signature of class members in reflection (needed by
# Gson / Kotlinx serialization shapes used by various Flutter plugins)
-keepattributes Signature

# Strip Log.d/v/i in release to reduce data leakage via logcat.
-assumenosideeffects class android.util.Log {
    public static *** d(...);
    public static *** v(...);
    public static *** i(...);
}
