package no.sparhell.vaner

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import java.util.concurrent.TimeUnit

/** Et ulest svar fra Claude: [knapp] «oppdater» = ny versjon, [varsel] = egen tekst til varselet. */
data class UlestMelding(val id: String, val knapp: String? = null, val varsel: String? = null)

/** Hva slags varsel det nyeste uleste svaret skal gi (Tor 15.12.2026): ikke alltid «Claude har svart». */
sealed interface Varseltype {
    data class Egen(val tekst: String) : Varseltype
    data object NyVersjon : Varseltype
    data object Svar : Varseltype
}

fun varseltype(nyeste: UlestMelding): Varseltype = when {
    !nyeste.varsel.isNullOrBlank() -> Varseltype.Egen(nyeste.varsel)
    nyeste.knapp == "oppdater" -> Varseltype.NyVersjon
    else -> Varseltype.Svar
}

/** Sjekker hvert kvarter om Claude har svart, og om en ny versjon er klar i Play, og gir varsel om det. */
class SvarSjekk(ctx: Context, p: WorkerParameters) : CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        if (Konto.id(ctx) == null) return Result.success()
        // Ny versjon klar i Play (Tor 06.12.2026): ett varsel per versjon.
        if (Oppdatering.skalVarsleNyVersjon(ctx, Oppdatering.klarIPlay(ctx))) visVersjonsvarsel(ctx)
        val uleste = Sky.ulesteMeldinger(ctx) ?: return Result.success()
        val prefs = ctx.getSharedPreferences("svar", Context.MODE_PRIVATE)
        val varslet = prefs.getStringSet("varslet", emptySet()) ?: emptySet()
        val nye = uleste.filterNot { it.id in varslet }
        if (nye.isNotEmpty()) when (val t = varseltype(nye.first())) {
            is Varseltype.Egen -> visVarsel(ctx, "Vaner", t.tekst)
            // Samme varsel-id som Play-varselet, så det blir aldri to «ny versjon»-varsler.
            Varseltype.NyVersjon -> visVersjonsvarsel(ctx)
            Varseltype.Svar -> visVarsel(ctx)
        }
        prefs.edit().putStringSet("varslet", uleste.map { it.id }.toSet()).apply()
        return Result.success()
    }

    companion object {
        private const val KANAL = "claude"
        private const val KANAL_VERSJON = "ny_versjon"
        const val VARSEL_VERSJON = 4243

        fun planlegg(ctx: Context) {
            WorkManager.getInstance(ctx).enqueueUniquePeriodicWork(
                "svar-sjekk", ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<SvarSjekk>(15, TimeUnit.MINUTES).build(),
            )
        }

        fun stopp(ctx: Context) = WorkManager.getInstance(ctx).cancelUniqueWork("svar-sjekk")

        /** «Ny versjon av Vaner er klar» – trykk åpner Vaner i Play Butikk. Sier ikke hva som er nytt. */
        fun visVersjonsvarsel(ctx: Context) {
            if (Build.VERSION.SDK_INT >= 33 &&
                ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) return
            ctx.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(KANAL_VERSJON, "Ny versjon", NotificationManager.IMPORTANCE_DEFAULT),
            )
            val play = Intent(Intent.ACTION_VIEW, android.net.Uri.parse("market://details?id=${ctx.packageName}"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            val apne = PendingIntent.getActivity(ctx, 8, play, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val v = NotificationCompat.Builder(ctx, KANAL_VERSJON)
                .setSmallIcon(R.drawable.ic_varsel)
                .setContentTitle("Ny versjon av Vaner er klar")
                .setContentText("Trykk for å hente oppdateringen.")
                .setContentIntent(apne)
                .setAutoCancel(true)
                .build()
            NotificationManagerCompat.from(ctx).notify(VARSEL_VERSJON, v)
        }

        fun visVarsel(ctx: Context, tittel: String = "Claude har svart", tekst: String = "Trykk for å lese svaret i Vaner.") {
            if (Build.VERSION.SDK_INT >= 33 &&
                ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) return
            ctx.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(KANAL, "Svar fra Claude", NotificationManager.IMPORTANCE_DEFAULT),
            )
            val apne = PendingIntent.getActivity(
                ctx, 7, Intent(ctx, MainActivity::class.java).putExtra("apne_claude", true)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val v = NotificationCompat.Builder(ctx, KANAL)
                .setSmallIcon(R.drawable.ic_varsel)
                .setContentTitle(tittel)
                .setContentText(tekst)
                .setStyle(NotificationCompat.BigTextStyle().bigText(tekst))
                .setContentIntent(apne)
                .setAutoCancel(true)
                .build()
            NotificationManagerCompat.from(ctx).notify(4242, v)
        }
    }
}
