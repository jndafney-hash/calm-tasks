# Build 269: R8 removed WorkManager's database constructor (Room creates it
# by reflection), so the app crashed on start (builds 263-267).
-keep class * extends androidx.room.RoomDatabase { <init>(...); }
-keep class androidx.work.impl.** { *; }
-keep class * extends androidx.work.ListenableWorker { <init>(...); }
