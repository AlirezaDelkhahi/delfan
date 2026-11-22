# Flutter wrapper
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keepclassmembers class io.flutter.embedding.engine.FlutterEngine {
    private io.flutter.embedding.engine.FlutterJNI flutterJNI;
}

# media_kit & libmpv native JNI bridges
-keep class com.alexmercerind.media_kit_video.** { *; }
-keep class com.alexmercerind.mediakitandroidhelper.** { *; }
-keepclassmembers class * {
    native <methods>;
}
