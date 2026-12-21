# Symptomer bruker ingen refleksjon. Kringkastingsmottakerne og arbeiderne er registrert i manifestet/WorkManager og beholdes automatisk.
-keep class * extends androidx.work.ListenableWorker { <init>(...); }
