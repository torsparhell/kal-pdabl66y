package no.sparhell.loft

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

/** Sjekker hvert kvarter om Claude har svart, og om en ny versjon er klar i Play, og gir varsel om det. */
/** Hva bakgrunnssjekken skal varsle om. */
sealed interface Varsel {
    /** Ny versjon er klar: samme varsel som Play-sjekken (åpner Play Butikk). */
    data object NyVersjon : Varsel
    data class Tekst(val tittel: String, val tekst: String) : Varsel
}

/**
 * Velger varselet for nye uleste Claude-meldinger (Tor 15.12.2026: ikke alltid «Claude har svart»).
 * 1) Har den nyeste meldingen med varseltekst en tekst: den, med tittelen «Løft».
 * 2) Ellers, er det en «Hent oppdateringen»-melding: «Ny versjon av Løft er klar» – men ikke hvis Play-varselet nettopp er vist.
 * 3) Ellers «Claude har svart». Ingen nye meldinger: ingen varsel.
 */
fun velgVarsel(nye: List<UlestMelding>, playVarsletNylig: Boolean): Varsel? {
    if (nye.isEmpty()) return null
    nye.sortedByDescending { it.opprettet }.firstOrNull { !it.varsel.isNullOrBlank() }?.let { return Varsel.Tekst("Løft", it.varsel!!) }
    if (nye.any { it.knapp == "oppdater" }) return if (playVarsletNylig) null else Varsel.NyVersjon
    return Varsel.Tekst("Claude har svart", "Trykk for å lese svaret i Løft.")
}

class SvarSjekk(ctx: Context, p: WorkerParameters) : CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        if (Konto.id(ctx) == null) return Result.success()
        // Ny versjon klar i Play (Tor 06.12.2026): ett varsel per versjon.
        // Ikke to «ny versjon»-varsler for samme versjon: er det vist et fra en melding det siste døgnet, hopper Play-sjekken over.
        val nylig = System.currentTimeMillis() - Oppdatering.sistVersjonsvarsel(ctx) < 24 * 3600_000L
        if (Oppdatering.skalVarsleNyVersjon(ctx, Oppdatering.klarIPlay(ctx)) && !nylig) visVersjonsvarsel(ctx)
        val uleste = Sky.uleste(ctx) ?: return Result.success()
        val prefs = ctx.getSharedPreferences("svar", Context.MODE_PRIVATE)
        val varslet = prefs.getStringSet("varslet", emptySet()) ?: emptySet()
        val nye = uleste.filterNot { it.id in varslet }
        val playVarsletNylig = System.currentTimeMillis() - Oppdatering.sistVersjonsvarsel(ctx) < 24 * 3600_000L
        when (val v = velgVarsel(nye, playVarsletNylig)) {
            null -> {}
            is Varsel.NyVersjon -> visVersjonsvarsel(ctx)
            is Varsel.Tekst -> visVarsel(ctx, v.tittel, v.tekst)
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
                "svar-sjekk-loft", ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<SvarSjekk>(15, TimeUnit.MINUTES).build(),
            )
        }

        fun stopp(ctx: Context) = WorkManager.getInstance(ctx).cancelUniqueWork("svar-sjekk-loft")

        /** «Ny versjon av Løft er klar» – trykk åpner Løft i Play Butikk. Sier ikke hva som er nytt. */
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
                .setContentTitle("Ny versjon av Løft er klar")
                .setContentText("Trykk for å hente oppdateringen.")
                .setContentIntent(apne)
                .setAutoCancel(true)
                .build()
            NotificationManagerCompat.from(ctx).notify(VARSEL_VERSJON, v)
            Oppdatering.merkVersjonsvarsel(ctx)
        }

        fun visVarsel(ctx: Context, tittel: String = "Claude har svart", tekst: String = "Trykk for å lese svaret i Løft.") {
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
