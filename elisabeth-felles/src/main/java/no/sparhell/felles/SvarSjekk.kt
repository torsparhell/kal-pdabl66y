package no.sparhell.felles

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

/** Hva varselet for nye svar fra Claude skal si (Tor 15.12.2026: ikke alltid «Claude har svart»). */
sealed interface Varsel {
    data class Tekst(val tittel: String, val tekst: String) : Varsel
    /** Ny versjon er klar: samme varsel som fra Play («Ny versjon av 75 Hard er klar»), åpner Play Butikk. */
    data object NyVersjon : Varsel
}

/**
 * Velger varselet for de nye, uleste svarene (nyeste først):
 * 1. Har det nyeste svaret med varseltekst en tekst: den, med tittelen «75 Hard».
 * 2. Ellers, er et av dem «ny versjon» (knapp = oppdater): varselet om ny versjon – men ikke når Play-varselet
 *    for samme versjon alt er vist ([playHarVarslet]), og aldri i tillegg et «Claude har svart».
 * 3. Ellers «Claude har svart». Ingen nye svar: null.
 */
fun velgVarsel(nye: List<Ulest>, playHarVarslet: Boolean): Varsel? {
    if (nye.isEmpty()) return null
    nye.firstOrNull { !it.varsel.isNullOrBlank() }?.let { return Varsel.Tekst(AppInfo.navn, it.varsel!!.trim()) }
    if (nye.any { it.knapp == "oppdater" }) return if (playHarVarslet) null else Varsel.NyVersjon
    return Varsel.Tekst("Claude har svart", "Trykk for å lese svaret i ${AppInfo.navn}.")
}

/** Sjekker hvert kvarter om Claude har svart, og om en ny versjon er klar i Play, og gir varsel om det. */
class SvarSjekk(ctx: Context, p: WorkerParameters) : CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        if (Konto.id(ctx) == null) return Result.success()
        // Ny versjon klar i Play (Tor 06.12.2026): ett varsel per versjon.
        // Den tomme appen kan også få en ny utgave uten innhold. Der er det bare meldingen i chatten som sier at appen er klar.
        val klar = if (AppInfo.tomApp) null else Oppdatering.klarIPlay(ctx)
        // Sendes utgaven i stillhet, regnes den som varslet, så det heller ikke kommer noe varsel om den senere.
        if (klar != null && Oppdatering.varsletVersjon(ctx) < klar) Chat.versjonsvarselPaa(ctx)?.let { paa ->
            if (Oppdatering.skalVarsleNyVersjon(ctx, klar) && paa) visVersjonsvarsel(ctx)
        }
        val uleste = Chat.uleste(ctx) ?: return Result.success()
        val prefs = ctx.getSharedPreferences("svar", Context.MODE_PRIVATE)
        val varslet = prefs.getStringSet("varslet", emptySet()) ?: emptySet()
        val nye = uleste.filterNot { it.id in varslet }
        val playHarVarslet = klar != null && Oppdatering.varsletVersjon(ctx) >= klar
        when (val v = velgVarsel(nye, playHarVarslet)) {
            is Varsel.Tekst -> visVarsel(ctx, v.tittel, v.tekst)
            Varsel.NyVersjon -> visVersjonsvarsel(ctx)
            null -> {}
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

        /**
         * Varselsjekken lå før i appen selv. Den planlagte jobben peker på den gamle klassen, så den fjernes én gang, rett før [planlegg]
         * legger inn denne (WorkManager tar dem i rekkefølge). Det som alt er varslet, huskes som før.
         */
        fun flytt(ctx: Context, gammeltNavn: String) {
            val p = ctx.getSharedPreferences("felles", Context.MODE_PRIVATE)
            if (p.getBoolean("svar-sjekk-flyttet", false)) return
            WorkManager.getInstance(ctx).cancelUniqueWork(gammeltNavn)
            p.edit().putBoolean("svar-sjekk-flyttet", true).apply()
        }

        fun stopp(ctx: Context) = WorkManager.getInstance(ctx).cancelUniqueWork("svar-sjekk")

        /** «Ny versjon av 75 Hard er klar» – trykk åpner 75 Hard i Play Butikk. Sier ikke hva som er nytt. */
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
                .setSmallIcon(AppInfo.varselIkon)
                .setContentTitle(if (AppInfo.tomApp) "Appen din er klar" else "Ny versjon av ${AppInfo.navn} er klar")
                .setContentText(if (AppInfo.tomApp) "Trykk for å hente den i Google Play." else "Trykk for å hente oppdateringen.")
                .setContentIntent(apne)
                .setAutoCancel(true)
                .build()
            NotificationManagerCompat.from(ctx).notify(VARSEL_VERSJON, v)
        }

        fun visVarsel(ctx: Context, tittel: String = "Claude har svart", tekst: String = "Trykk for å lese svaret i ${AppInfo.navn}.") {
            if (Build.VERSION.SDK_INT >= 33 &&
                ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) return
            ctx.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(KANAL, "Svar fra Claude", NotificationManager.IMPORTANCE_DEFAULT),
            )
            val apne = PendingIntent.getActivity(
                ctx, 7, Intent(ctx, AppInfo.hovedAktivitet ?: return).putExtra("apne_claude", true)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val v = NotificationCompat.Builder(ctx, KANAL)
                .setSmallIcon(AppInfo.varselIkon)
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
