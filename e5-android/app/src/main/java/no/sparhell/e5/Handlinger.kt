package no.sparhell.e5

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
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import no.sparhell.felles.visAngre
import java.time.Duration
import java.time.LocalDate
import java.time.LocalTime
import java.util.concurrent.TimeUnit

/** Det hun gjør med plantene. Alt lagres med en gang og sendes til kontoen litt etter. */
object Handling {
    fun lagre(ctx: Context, id: String, navn: String, dager: Int) = Lager.endre(ctx) { d ->
        val n = navn.trim(); val dg = dager.coerceIn(1, 365)
        val gammel = d.planter.firstOrNull { it.id == id }
        val ny = gammel?.copy(navn = n, dagerMellom = dg, slettet = false, endret = stempel())
            ?: Plante(id = id, navn = n, dagerMellom = dg, opprettet = stempel(), endret = stempel())
        d.copy(planter = d.planter.filter { it.id != id } + ny)
    }

    private fun sett(ctx: Context, id: String, f: (Plante) -> Plante) = Lager.endre(ctx) { d ->
        d.copy(planter = d.planter.map { if (it.id == id) f(it).copy(endret = stempel()) else it })
    }

    /** «Vannet nå»: dagen i dag. Angre-boblen setter tilbake det som var. */
    fun vannet(ctx: Context, id: String, idag: LocalDate) {
        val gammel = Lager.last(ctx).plante(id) ?: return
        sett(ctx, id) { it.copy(sistVannet = idag) }
        visAngre("${gammel.visNavn} er vannet") { sett(ctx, id) { it.copy(sistVannet = gammel.sistVannet) } }
    }

    fun slett(ctx: Context, id: String) {
        val gammel = Lager.last(ctx).plante(id) ?: return
        sett(ctx, id) { it.copy(slettet = true) }
        visAngre("${gammel.visNavn} er slettet") { sett(ctx, id) { it.copy(slettet = false) } }
    }
}

/** Varselet på klokkeslettet hun velger, de dagene noe trenger vann. Valget ligger på telefonen. */
object VarselValg {
    private fun p(ctx: Context) = ctx.getSharedPreferences("varsel", Context.MODE_PRIVATE)
    fun paa(ctx: Context) = p(ctx).getBoolean("paa", true)
    /** Minutter etter midnatt. Før hun har valgt: 08:00. */
    fun minutt(ctx: Context) = p(ctx).getInt("minutt", 8 * 60)
    fun settPaa(ctx: Context, v: Boolean) { p(ctx).edit().putBoolean("paa", v).commit(); if (v) VarselJobb.planlegg(ctx) else VarselJobb.stopp(ctx) }
    fun settMinutt(ctx: Context, m: Int) { p(ctx).edit().putInt("minutt", m).commit(); if (paa(ctx)) VarselJobb.planlegg(ctx) }
    fun tekst(m: Int) = "%02d:%02d".format(m / 60, m % 60)
}

class VarselJobb(ctx: Context, p: WorkerParameters) : CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        if (!VarselValg.paa(ctx)) return Result.success()
        val trenger = Lager.last(ctx).trengerVann(Klokke.idag())
        if (trenger.isNotEmpty()) vis(ctx, trenger.map { it.visNavn })
        planlegg(ctx)
        return Result.success()
    }

    companion object {
        const val KANAL = "vanning"

        /** Til neste gang klokka er valgt tid (sekundet etter, så varselet ikke kommer et øyeblikk for tidlig). */
        fun ventMs(naa: java.time.ZonedDateTime, minutt: Int): Long {
            val t = LocalTime.of(minutt / 60, minutt % 60)
            var neste = naa.toLocalDate().atTime(t).atZone(naa.zone)
            if (!neste.isAfter(naa)) neste = naa.toLocalDate().plusDays(1).atTime(t).atZone(naa.zone)
            return Duration.between(naa, neste).toMillis() + 1000
        }

        fun planlegg(ctx: Context) {
            val vent = ventMs(java.time.ZonedDateTime.now(), VarselValg.minutt(ctx))
            WorkManager.getInstance(ctx.applicationContext).enqueueUniqueWork(
                "vanning", ExistingWorkPolicy.REPLACE,
                OneTimeWorkRequestBuilder<VarselJobb>().setInitialDelay(vent, TimeUnit.MILLISECONDS).build(),
            )
        }

        fun stopp(ctx: Context) { WorkManager.getInstance(ctx.applicationContext).cancelUniqueWork("vanning") }

        private fun vis(ctx: Context, navn: List<String>) {
            if (Build.VERSION.SDK_INT >= 33 &&
                ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) return
            ctx.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(KANAL, "Vanning", NotificationManager.IMPORTANCE_DEFAULT),
            )
            val apne = PendingIntent.getActivity(ctx, 11, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE)
            val tekst = navn.joinToString(", ")
            val v = NotificationCompat.Builder(ctx, KANAL)
                .setSmallIcon(R.drawable.ic_varsel)
                .setContentTitle(if (navn.size == 1) "En plante trenger vann" else "${navn.size} planter trenger vann")
                .setContentText(tekst)
                .setStyle(NotificationCompat.BigTextStyle().bigText(tekst))
                .setContentIntent(apne)
                .setAutoCancel(true)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .build()
            NotificationManagerCompat.from(ctx).notify(4500, v)
        }
    }
}
