# Proguard rules for Vosk and JNA to prevent class/member stripping and renaming.

# Suppress warnings about missing AWT classes, which are not present on Android
-dontwarn java.awt.**

# Keep JNA core classes
-keep class com.sun.jna.** { *; }
-keepclassmembers class com.sun.jna.** { *; }

# Keep classes that extend JNA interfaces/classes
-keep class * extends com.sun.jna.** { *; }

# Keep public members of classes that extend JNA
-keepclassmembers class * extends com.sun.jna.** {
    public *;
}

# Keep Vosk classes
-keep class org.vosk.** { *; }
-keepclassmembers class org.vosk.** { *; }
