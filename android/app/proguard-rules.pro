# Flutter-specific rules — keep all Flutter classes and their native method bindings.
-keep class io.flutter.** { *; }
-keep class io.flutter.embedding.** { *; }
-dontwarn io.flutter.**

# Keep the app's entry point and any @Keep-annotated classes.
-keep class com.shir0o.forma.** { *; }

# Preserve Kotlin metadata so reflection-based libraries work correctly.
-keepattributes *Annotation*
-keepattributes Signature
-keepattributes EnclosingMethod
-keepattributes InnerClasses

# Suppress notes about platform classes that R8 can't find on the compile classpath.
-dontnote android.**
-dontnote java.**
-dontnote javax.**
