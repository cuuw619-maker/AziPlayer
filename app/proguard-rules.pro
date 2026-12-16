# Keep JNI bridge methods for Rust libazi_core.so
-keep class com.example.rust.AziNativeCore {
    *;
}

# Keep Firestore models
-keep class com.example.model.** {
    *;
}

# Keep Flutter embedding classes
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
