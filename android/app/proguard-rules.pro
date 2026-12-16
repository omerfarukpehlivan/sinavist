# ==============================================================================
# Sınavist KPSS Genel Kültür — Android ProGuard & R8 Küçültme ve Obfuskasyon Kuralları
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. Flutter Framework & Platform Kanalları
# ------------------------------------------------------------------------------
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# JNI ve C/C++ yerel metodların korunması
-keepclasseswithmembernames class * {
    native <methods>;
}

# ------------------------------------------------------------------------------
# 2. Supabase & Ağ Katmanı (OkHttp, WebSockets, Serializer)
# ------------------------------------------------------------------------------
-keepattributes *Annotation*,EnclosingMethod,Signature,InnerClasses,SourceFile,LineNumberTable
-dontwarn okio.**
-dontwarn java.lang.invoke.**
-dontwarn org.codehaus.mojo.animal_sniffer.IgnoreJRERequirement

# Supabase Auth & JWT modelleri
-keep class io.supabase.** { *; }
-keep class io.github.jan.** { *; }

# ------------------------------------------------------------------------------
# 3. Desugaring (Java 8+ API Backport Desteği)
# ------------------------------------------------------------------------------
-keep class j$.** { *; }

# ------------------------------------------------------------------------------
# 4. Genel Serileştirilebilir Veri Modelleri
# ------------------------------------------------------------------------------
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    !static !transient <fields>;
    !private <fields>;
    !private <methods>;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}

# ------------------------------------------------------------------------------
# 5. Flutter Play Store Deferred Components (R8 dontwarn)
# ------------------------------------------------------------------------------
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**

# ------------------------------------------------------------------------------
# 6. AndroidX Startup, WorkManager & Room (AGP 9 / R8 Full Mode Crash Fix)
# ------------------------------------------------------------------------------
-keep class androidx.startup.** { *; }
-keep class * implements androidx.startup.Initializer { *; }
-keep class androidx.work.** { *; }
-keep class * extends androidx.work.ListenableWorker { public <init>(android.content.Context, androidx.work.WorkerParameters); }
-keep class androidx.room.** { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class * extends androidx.room.RoomDatabase$Callback { *; }
-keepclassmembers class * extends androidx.room.RoomDatabase {
    <init>(...);
}
-keep class androidx.work.impl.WorkDatabase_Impl { *; }

# ------------------------------------------------------------------------------
# 7. Bildirimler, RevenueCat, Billing, AdMob & Google Sign-In (Credential Manager)
# ------------------------------------------------------------------------------
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.revenuecat.** { *; }
-keep class com.android.billingclient.** { *; }
-keep class com.google.android.gms.ads.** { *; }
-keep class com.google.android.ump.** { *; }
-keep class androidx.credentials.** { *; }
-keep class androidx.credentials.playservices.** { *; }
-keep class * implements androidx.credentials.CredentialProvider { *; }
-keep class com.google.android.libraries.identity.googleid.** { *; }
-keep class com.google.android.gms.auth.** { *; }
-keep class io.flutter.plugins.googlesignin.** { *; }

# ------------------------------------------------------------------------------
# 8. Gson (flutter_local_notifications zamanlanmış bildirimleri Gson + TypeToken
#    ile SharedPreferences'a yazar/okur; R8 full mode'da generic imza ve
#    TypeToken alt sınıfları korunmazsa ScheduledNotificationReceiver /
#    yeniden başlatma sonrası planlama çöker.)
# ------------------------------------------------------------------------------
-keep class com.google.gson.reflect.TypeToken { *; }
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}
-dontwarn com.google.gson.**
