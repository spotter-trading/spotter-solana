# Keep Flutter wrapper & generated plugin registrant classes
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep flutter_local_notifications scheduled notification receivers & models
-keep class com.dexterous.flutterlocalnotifications.** { *; }

# Keep sqlite3 / Drift native bindings
-keep class eu.simonbinder.sqlite3_flutter_libs.** { *; }

# Keep Firebase AI Logic, Auth, and serialization classes invoked via reflection
-keep class com.google.firebase.** { *; }
-keep class com.google.ai.** { *; }
-dontwarn com.google.errorprone.annotations.**

# Flutter's PlayStoreDeferredComponentManager references optional Play Core classes
-dontwarn com.google.android.play.core.**
