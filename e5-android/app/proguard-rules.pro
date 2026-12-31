# Arbeiderne er registrert i WorkManager og beholdes.
-keep class * extends androidx.work.ListenableWorker { <init>(...); }

