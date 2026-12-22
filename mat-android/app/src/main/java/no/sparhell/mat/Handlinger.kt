package no.sparhell.mat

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
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.util.concurrent.TimeUnit

/** Alt hun gjør i appen. Ingen bekreftelsesbokser: handlingen gjøres med en gang, og angre-boblen kan sette den tilbake. */
object Handling {
    /** Angre: bare måltidet det gjelder settes tilbake, med nytt tidsstempel så sammenslåingen ikke henter endringen fram igjen. */
    private fun angre(ctx: Context, id: String, foer: Maltid?): () -> Unit = {
        Lager.endre(ctx) { d -> d.copy(maltider = d.maltider.map { m ->
            if (m.id != id) m else foer?.copy(endret = stempel()) ?: m.somSlettet()
        }) }
    }

    /** Merket som står igjen etter en sletting: uten innhold. */
    private fun Maltid.somSlettet() = Maltid(id, tid, "", emptyList(), slettet = true, endret = stempel())

    /** Tidspunktet for noe hun logger på en dag: nå, eller kl. 12 på en tidligere dag (kan rettes i måltidet). */
    fun tidFor(dato: LocalDate?): Instant = if (dato == null || dato == Klokke.idag()) Klokke.naa() else dato.atTime(12, 0).atZone(Klokke.sone).toInstant()

    fun nytt(ctx: Context, tittel: String, varer: List<Vare>, sporsmal: Sporsmal? = null, dato: LocalDate? = null, id: String = nyId(), faktor: Double = 1.0, svar: String? = null): String {
        val m = Maltid(id, tidFor(dato), tittel, varer, faktor, sporsmal, svar, stempel())
        Lager.endre(ctx) { it.copy(maltider = it.maltider + m) }
        visAngre("Lagret", angre(ctx, id, null))
        return id
    }

    /** «Spiser du ofte»: samme måltid én gang til, med ett trykk. */
    fun igjen(ctx: Context, m: Maltid) = nytt(ctx, m.tittel, m.varer, m.sporsmal, faktor = m.faktor, svar = m.svar)

    /** Endrer et måltid. Med [boble] kan endringen angres fra boblen. */
    fun endre(ctx: Context, id: String, boble: String? = null, f: (Maltid) -> Maltid) {
        val foer = Lager.last(ctx).maltid(id) ?: return
        val ny = f(foer)
        if (ny == foer) return
        Lager.endre(ctx) { d -> d.copy(maltider = d.maltider.map { if (it.id == id) ny.copy(endret = stempel()) else it }) }
        if (boble != null) visAngre(boble, angre(ctx, id, foer))
    }

    fun fjernVare(ctx: Context, id: String, nr: Int) {
        val v = Lager.last(ctx).maltid(id)?.varer?.getOrNull(nr) ?: return
        endre(ctx, id, "${v.navn} er fjernet") { m -> m.copy(varer = m.varer.filterIndexed { i, _ -> i != nr }) }
    }

    /** Null når tiden er lagret, ellers en kort forklaring og ingenting er endret. */
    fun settTid(ctx: Context, id: String, tid: Instant): String? {
        if (tid.isAfter(Klokke.naa())) return "Tiden kan ikke være fram i tid."
        endre(ctx, id, "Tiden er endret") { it.copy(tid = tid) }
        return null
    }

    fun slett(ctx: Context, id: String) {
        val foer = Lager.last(ctx).maltid(id) ?: return
        Lager.endre(ctx) { d -> d.copy(maltider = d.maltider.map { if (it.id == id) it.somSlettet() else it }) }
        visAngre("Måltidet er slettet", angre(ctx, id, foer))
    }

    fun innstillinger(ctx: Context, f: (Innstillinger) -> Innstillinger) = Lager.endre(ctx) { d -> f(d.inn).let { if (it == d.inn) d else d.copy(inn = it.copy(endret = stempel())) } }

    /** Ett trykk på + eller −. Fra ingenting begynner + på ett steg, og − fra ett steg tar målet bort igjen. */
    fun justerMal(ctx: Context, n: Naering, opp: Boolean) = settMal(ctx, n) { t ->
        val ny = (t ?: 0.0) + if (opp) n.steg else -n.steg
        if (ny <= 0) null else ny.coerceAtMost(9999.0)
    }
    fun settMal(ctx: Context, n: Naering, f: (Double?) -> Double?) =
        innstillinger(ctx) { i -> i.copy(mal = i.mal.map { if (it.naering == n) it.copy(tall = f(it.tall)) else it }) }
    fun leggTilMal(ctx: Context, n: Naering) = innstillinger(ctx) { i -> if (i.mal.any { it.naering == n }) i else i.copy(mal = i.mal + Mal(n)) }
    fun fjernMal(ctx: Context, n: Naering) {
        val foer = Lager.last(ctx).inn.mal
        innstillinger(ctx) { i -> i.copy(mal = i.mal.filter { it.naering != n }) }
        visAngre("${n.tekst} vises ikke lenger") { innstillinger(ctx) { it.copy(mal = foer) } }
    }
}

/** Påminnelsen (av som standard): ett vennlig varsel på klokkeslettet hun har valgt, bare hvis hun ikke har logget noe den dagen. */
class Paminnelse(ctx: Context, p: WorkerParameters) : CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        val d = Lager.last(ctx)
        val kl = d.inn.paminnelse ?: return Result.success()
        if (d.paDag(Klokke.idag()).isEmpty()) vis(ctx)
        planlegg(ctx, kl)
        return Result.success()
    }

    companion object {
        fun ventMs(naa: java.time.ZonedDateTime, minutter: Int): Long {
            val kl = LocalTime.of(minutter / 60, minutter % 60)
            var neste = naa.toLocalDate().atTime(kl).atZone(naa.zone)
            if (!neste.isAfter(naa)) neste = naa.toLocalDate().plusDays(1).atTime(kl).atZone(naa.zone)
            return Duration.between(naa, neste).toMillis() + 1000
        }

        fun planlegg(ctx: Context, minutter: Int) {
            WorkManager.getInstance(ctx).enqueueUniqueWork("paminnelse", ExistingWorkPolicy.REPLACE,
                OneTimeWorkRequestBuilder<Paminnelse>().setInitialDelay(ventMs(java.time.ZonedDateTime.now(), minutter), TimeUnit.MILLISECONDS).build())
        }
        fun stopp(ctx: Context) { WorkManager.getInstance(ctx).cancelUniqueWork("paminnelse") }

        private fun vis(ctx: Context) {
            if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
            ctx.getSystemService(NotificationManager::class.java)
                .createNotificationChannel(NotificationChannel("paminnelse", "Påminnelse", NotificationManager.IMPORTANCE_LOW))
            val apne = PendingIntent.getActivity(ctx, 10, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE)
            NotificationManagerCompat.from(ctx).notify(4400, NotificationCompat.Builder(ctx, "paminnelse").setSmallIcon(R.drawable.ic_varsel)
                .setContentTitle("Mat").setContentText("Vil du logge noe fra i dag?").setContentIntent(apne).setAutoCancel(true).build())
        }
    }
}
