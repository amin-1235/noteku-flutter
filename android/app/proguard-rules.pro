# flutter_local_notifications menyimpan jadwal notifikasi sebagai JSON memakai
# Gson (`new TypeToken<ArrayList<NotificationDetails>>() {}`). Tanpa aturan
# keep berikut, R8 menghapus signature generik kelas anonim tersebut sehingga
# plugin gagal dengan `RuntimeException: Missing type parameter.` pada build
# release (jadwal pengingat tidak tersimpan dan BootReceiver crash).
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.google.gson.** { *; }
-keep class * extends com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.TypeAdapter { *; }
-dontwarn com.google.gson.**
