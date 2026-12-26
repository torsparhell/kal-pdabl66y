package no.sparhell.symptomer

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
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
import androidx.work.workDataOf
import no.sparhell.felles.visAngre
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.util.concurrent.TimeUnit

/** Alt hun gjør i appen. Ingen bekreftelsesbokser: handlingen gjøres med en gang, og angre-boblen kan sette den tilbake. */
object Handling {
    /** Episoder som står som «pågår» lenger enn dette, avsluttes av seg selv (uten sluttid). */
    val MAKS_PAGAAR: Duration = Duration.ofHours(24)

    /**
     * Angre det siste hun gjorde. Bare det handlingen endret, settes tilbake (med nytt tidsstempel, så sammenslåingen ikke henter det
     * fram igjen). Før ble alt satt tilbake til slik det var, så det som var hentet fra den andre telefonen imens, ble slettet (22.12.2026).
     */
    fun angreTil(ctx: Context, foer: Data): () -> Unit {
        val etter = Lager.last(ctx)
        return {
            val n = stempel()
            Lager.endre(ctx) { naa -> naa.copy(
                symptomer = tilbake(naa.symptomer, foer.symptomer, etter.symptomer, { it.id }, { it.copy(endret = n) }, { it.copy(slettet = true, endret = n) }),
                hendelser = tilbakeHendelser(naa.hendelser, foer.hendelser, etter.hendelser, n),
                fysio = tilbake(naa.fysio, foer.fysio, etter.fysio, { it.id }, { it.copy(endret = n) }, { it.copy(slettet = true, endret = n) }),
                mens = tilbake(naa.mens, foer.mens, etter.mens, { it.id }, { it.copy(endret = n) }, { it.copy(slettet = true, endret = n) }),
                godeDager = naa.godeDager + (foer.godeDager.keys + etter.godeDager.keys).filter { foer.godeDager[it] != etter.godeDager[it] }
                    .associateWith { foer.godeDager[it]?.copy(endret = n) ?: GodDag(false, n) },
                inn = if (foer.inn != etter.inn) foer.inn.copy(endret = n) else naa.inn,
            ) }
        }
    }

    /** For en logging settes bare feltene handlingen endret, tilbake: et notat hun skrev etterpå, blir stående. */
    private fun tilbakeHendelser(naa: List<Hendelse>, foer: List<Hendelse>, etter: List<Hendelse>, n: Long): List<Hendelse> {
        val f = foer.associateBy { it.id }; val e = etter.associateBy { it.id }
        return naa.map { x ->
            val a = f[x.id]; val b = e[x.id]
            if (a == b) x else if (a == null || b == null) x.copy(slettet = true, endret = n) else x.copy(
                start = if (a.start != b.start) a.start else x.start,
                styrke = if (a.styrke != b.styrke) a.styrke else x.styrke, topp = if (a.topp != b.topp) a.topp else x.topp,
                slutt = if (a.slutt != b.slutt) a.slutt else x.slutt, pagaar = if (a.pagaar != b.pagaar) a.pagaar else x.pagaar,
                slettet = if (a.slettet != b.slettet) a.slettet else x.slettet, endret = n,
            )
        }
    }

    private fun <T> tilbake(naa: List<T>, foer: List<T>, etter: List<T>, id: (T) -> String, gammel: (T) -> T, slett: (T) -> T): List<T> {
        val f = foer.associateBy(id); val e = etter.associateBy(id)
        return naa.map { x -> val k = id(x); if (f[k] == e[k]) x else f[k]?.let(gammel) ?: slett(x) }
    }

    /** Logger en ny plage med styrken hun trykket. Episoder står som «pågår» til hun trykker «Over». Gir id-en. */
    fun logg(ctx: Context, symptom: Symptom, styrke: Int, dato: LocalDate? = null): String {
        val foer = Lager.last(ctx)
        // En tidligere dag (fra Kalender, gk 21.12.2026): kl. 12 den dagen, og den pågår ikke nå.
        val tidligere = dato != null && dato != Klokke.idag()
        val start = if (tidligere) dato!!.atTime(12, 0).atZone(Klokke.sone).toInstant() else Klokke.naa()
        val h = Hendelse(nyId(), symptom.id, start, styrke, pagaar = !tidligere && symptom.type == Type.EPISODE, endret = stempel())
        Lager.endre(ctx) { d ->
            // Logger hun noe, er dagen ikke lenger «bra».
            val dag = h.start.dato()
            d.copy(hendelser = d.hendelser + h,
                godeDager = if (d.erBraDag(dag)) d.godeDager + (dag to GodDag(false, stempel())) else d.godeDager)
        }
        visAngre("${symptom.navn} $styrke lagret", angreTil(ctx, foer))
        return h.id
    }

    fun endre(ctx: Context, id: String, f: (Hendelse) -> Hendelse) {
        Lager.endre(ctx) { d -> d.copy(hendelser = d.hendelser.map { if (it.id == id) f(it).copy(endret = stempel()) else it }) }
    }

    /**
     * Retter start og/eller slutt i ettertid (hun glemte å logge at det var over). Gir null når det er lagret, ellers en kort forklaring på norsk
     * og ingenting er endret. Slutt kan ikke være før start, og ingen av dem kan ligge fram i tid. Settes slutt, er episoden ikke lenger «pågår».
     */
    fun settTid(ctx: Context, id: String, start: Instant, slutt: Instant?): String? {
        val foer = Lager.last(ctx)
        val h = foer.logget.firstOrNull { it.id == id } ?: return "Fant ikke loggingen."
        val naa = Klokke.naa()
        if (start.isAfter(naa)) return "Starten kan ikke være fram i tid."
        if (slutt != null && slutt.isAfter(naa)) return "Slutten kan ikke være fram i tid."
        if (slutt != null && slutt.isBefore(start)) return "Slutten kan ikke være før starten."
        if (start == h.start && slutt == h.slutt) return null
        endre(ctx, id) { it.copy(start = start, slutt = slutt, pagaar = if (slutt != null) false else it.pagaar) }
        visAngre("Tiden er endret", angreTil(ctx, foer))
        return null
    }

    /** Bedre/verre for en pågående episode: ny styrke, toppen beholdes. */
    fun nyStyrke(ctx: Context, id: String, styrke: Int) {
        val foer = Lager.last(ctx)
        endre(ctx, id) { it.copy(styrke = styrke, topp = maxOf(it.topp, styrke)) }
        visAngre("Endret til $styrke", angreTil(ctx, foer))
    }

    fun over(ctx: Context, id: String) {
        val foer = Lager.last(ctx)
        val h = foer.logget.firstOrNull { it.id == id } ?: return
        endre(ctx, id) { it.copy(pagaar = false, slutt = Klokke.naa()) }
        val navn = foer.symptom(h.symptomId)?.navn ?: "Plagen"
        visAngre("$navn er over", angreTil(ctx, foer))
    }

    fun slett(ctx: Context, id: String) {
        val foer = Lager.last(ctx)
        endre(ctx, id) { it.copy(slettet = true, pagaar = false) }
        visAngre("Loggingen er slettet", angreTil(ctx, foer))
    }

    /** Hun tok noe: lagres, og om to timer spør appen om det hjalp. */
    fun tok(ctx: Context, id: String, hva: String) {
        // Tidspunktet hun tok det, ikke da plagen startet: ellers spurte appen «Hjalp det?» med en gang når hodepinen hadde vart i to timer.
        val naa = Klokke.naa()
        val iDag = Lager.last(ctx).logget.firstOrNull { it.id == id }?.start?.dato() == naa.dato()
        endre(ctx, id) { it.copy(tatt = hva, virket = null, tattTid = if (hva.isNotBlank() && (iDag || it.pagaar)) naa else null) }
        if (hva.isNotBlank() && Lager.last(ctx).logget.firstOrNull { it.id == id }?.tattTid != null) Oppfolging.planlegg(ctx, id)
    }

    fun virket(ctx: Context, id: String, svar: Int) {
        endre(ctx, id) { it.copy(virket = svar) }
        NotificationManagerCompat.from(ctx).cancel(id.hashCode())
    }

    /** Avslutter episoder som har stått som «pågår» i over et døgn (hun har glemt å trykke «Over»). */
    fun ryddPagaar(ctx: Context) {
        val d = Lager.last(ctx)
        val gamle = d.pagaar().filter { Duration.between(it.start, Klokke.naa()) > MAKS_PAGAAR }
        if (gamle.isEmpty()) return
        Lager.endre(ctx) { x -> x.copy(hendelser = x.hendelser.map { h -> if (gamle.any { it.id == h.id }) h.copy(pagaar = false, endret = stempel()) else h }) }
    }

    fun fysioGjort(ctx: Context, s: Symptom) {
        val foer = Lager.last(ctx)
        Lager.endre(ctx) { it.copy(fysio = it.fysio + Fysio(nyId(), s.id, Klokke.naa(), stempel())) }
        val n = Lager.last(ctx).fysioDenneUka(s.id, Klokke.idag())
        visAngre("Fysioøvelser $n av ${s.fysioPerUke} denne uka", angreTil(ctx, foer))
    }

    fun braDag(ctx: Context, dato: LocalDate, bra: Boolean) {
        val foer = Lager.last(ctx)
        Lager.endre(ctx) { it.copy(godeDager = it.godeDager + (dato to GodDag(bra, stempel()))) }
        visAngre(if (bra) "Merket som bra dag" else "Ikke lenger merket som bra dag", angreTil(ctx, foer))
    }

    fun mensStartet(ctx: Context, dato: LocalDate) {
        val foer = Lager.last(ctx)
        Lager.endre(ctx) { it.copy(mens = it.mens + Mens(nyId(), dato, endret = stempel())) }
        visAngre("Mens startet", angreTil(ctx, foer))
    }

    fun mensFerdig(ctx: Context, dato: LocalDate) {
        val foer = Lager.last(ctx)
        val m = foer.aktiveMens().lastOrNull { !it.start.isAfter(dato) && it.slutt == null } ?: return
        Lager.endre(ctx) { d -> d.copy(mens = d.mens.map { if (it.id == m.id) it.copy(slutt = dato, endret = stempel()) else it }) }
        visAngre("Mens ferdig", angreTil(ctx, foer))
    }

    /** Siste dag en mensperiode dekker (uten sluttdato regnes den som i `mensDag`: sju dager). */
    private fun Mens.sisteDag(): LocalDate = slutt ?: start.plusDays(6)

    private fun mensFeil(d: Data, id: String?, start: LocalDate, slutt: LocalDate?): String? {
        val idag = Klokke.idag()
        if (start.isAfter(idag)) return "Starten kan ikke være fram i tid."
        if (slutt != null && slutt.isAfter(idag)) return "Slutten kan ikke være fram i tid."
        if (slutt != null && slutt.isBefore(start)) return "Slutten kan ikke være før starten."
        val nySlutt = slutt ?: start
        if (d.aktiveMens().any { it.id != id && !start.isAfter(it.sisteDag()) && !nySlutt.isBefore(it.start) })
            return "Det er allerede lagt inn en mens i denne perioden."
        return null
    }

    /** Legger inn en mensperiode på tidligere datoer. Gir null når den er lagret, ellers en kort forklaring og ingenting er endret. */
    fun leggInnMens(ctx: Context, start: LocalDate, slutt: LocalDate?): String? {
        val foer = Lager.last(ctx)
        mensFeil(foer, null, start, slutt)?.let { return it }
        Lager.endre(ctx) { it.copy(mens = it.mens + Mens(nyId(), start, slutt, endret = stempel())) }
        visAngre("Mens lagt inn", angreTil(ctx, foer))
        return null
    }

    /** Retter start og/eller slutt på en mens som er logget. Slutt kan fjernes (null). */
    fun settMens(ctx: Context, id: String, start: LocalDate, slutt: LocalDate?): String? {
        val foer = Lager.last(ctx)
        val m = foer.aktiveMens().firstOrNull { it.id == id } ?: return "Fant ikke mensen."
        mensFeil(foer, id, start, slutt)?.let { return it }
        if (m.start == start && m.slutt == slutt) return null
        Lager.endre(ctx) { d -> d.copy(mens = d.mens.map { if (it.id == id) it.copy(start = start, slutt = slutt, endret = stempel()) else it }) }
        visAngre("Mens er endret", angreTil(ctx, foer))
        return null
    }

    fun slettMens(ctx: Context, id: String) {
        val foer = Lager.last(ctx)
        if (foer.aktiveMens().none { it.id == id }) return
        Lager.endre(ctx) { d -> d.copy(mens = d.mens.map { if (it.id == id) it.copy(slettet = true, endret = stempel()) else it }) }
        visAngre("Mens er slettet", angreTil(ctx, foer))
    }

    fun nyttSymptom(ctx: Context, navn: String, type: Type): Symptom {
        val d = Lager.last(ctx)
        d.aktive.firstOrNull { it.navn.equals(navn.trim(), true) }?.let { return it }
        val s = Symptom(nyId(), navn.trim().replaceFirstChar { it.uppercase() }, type, rekkefolge = (d.symptomer.maxOfOrNull { it.rekkefolge } ?: 0) + 1, endret = stempel())
        Lager.endre(ctx) { it.copy(symptomer = it.symptomer + s) }
        return s
    }

    fun endreSymptom(ctx: Context, id: String, f: (Symptom) -> Symptom) {
        Lager.endre(ctx) { d -> d.copy(symptomer = d.symptomer.map { if (it.id == id) f(it).copy(endret = stempel()) else it }) }
    }

    fun skjulSymptom(ctx: Context, s: Symptom) {
        val foer = Lager.last(ctx)
        endreSymptom(ctx, s.id) { it.copy(slettet = true) }
        visAngre("${s.navn} er fjernet fra lista", angreTil(ctx, foer))
    }

    fun innstillinger(ctx: Context, f: (Innstillinger) -> Innstillinger) {
        Lager.endre(ctx) { it.copy(inn = f(it.inn).copy(endret = stempel())) }
    }

    /** Første oppstart: symptomene hun valgte, og hvilke som er faste plager. */
    fun fullforOppsett(ctx: Context, valgt: List<Pair<String, Type>>) {
        val n = stempel()
        Lager.endre(ctx) { d ->
            val nye = valgt.filter { (navn, _) -> d.aktive.none { it.navn.equals(navn, true) } }
                .mapIndexed { i, (navn, type) -> Symptom(nyId(), navn, type, rekkefolge = i, endret = n) }
            d.copy(symptomer = d.symptomer + nye, inn = d.inn.copy(oppsettFerdig = true, endret = n))
        }
    }
}

/** «Hjalp det?» to timer etter at hun tok noe. Varselet har knappene Ja, Litt og Nei. */
class Oppfolging(ctx: Context, p: WorkerParameters) : CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        val id = inputData.getString("id") ?: return Result.success()
        val d = Lager.last(ctx)
        val h = d.logget.firstOrNull { it.id == id } ?: return Result.success()
        if (h.virket != null || h.tatt.isBlank()) return Result.success()
        vis(ctx, h, d.symptom(h.symptomId)?.navn ?: "plagen")
        return Result.success()
    }

    companion object {
        private const val KANAL = "oppfolging"
        val ETTER: Duration = Duration.ofHours(2)

        fun planlegg(ctx: Context, id: String) {
            WorkManager.getInstance(ctx).enqueueUniqueWork(
                "oppfolging-$id", ExistingWorkPolicy.REPLACE,
                OneTimeWorkRequestBuilder<Oppfolging>().setInitialDelay(ETTER.toMinutes(), TimeUnit.MINUTES)
                    .setInputData(workDataOf("id" to id)).build(),
            )
        }

        fun vis(ctx: Context, h: Hendelse, navn: String) {
            if (Build.VERSION.SDK_INT >= 33 &&
                ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) return
            ctx.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(KANAL, "Hjalp det?", NotificationManager.IMPORTANCE_DEFAULT),
            )
            fun svar(verdi: Int, kode: Int) = PendingIntent.getBroadcast(
                ctx, h.id.hashCode() * 4 + kode,
                Intent(ctx, VirketSvar::class.java).putExtra("id", h.id).putExtra("svar", verdi),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val apne = PendingIntent.getActivity(ctx, 9, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE)
            val v = NotificationCompat.Builder(ctx, KANAL)
                .setSmallIcon(R.drawable.ic_varsel)
                .setContentTitle("Hjalp ${h.tatt}?")
                .setContentText("Mot ${navn.lowercase()} for to timer siden.")
                .setContentIntent(apne)
                .addAction(0, "Ja", svar(2, 0))
                .addAction(0, "Litt", svar(1, 1))
                .addAction(0, "Nei", svar(0, 2))
                .setAutoCancel(true)
                // Medisin og plage vises ikke på låst skjerm (gk 21.12.2026).
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setPublicVersion(
                    NotificationCompat.Builder(ctx, KANAL).setSmallIcon(R.drawable.ic_varsel)
                        .setContentTitle("Symptomer").setContentText("Hjalp det du tok?").build(),
                )
                .build()
            NotificationManagerCompat.from(ctx).notify(h.id.hashCode(), v)
        }
    }
}

/** Knappene i «Hjalp det?»-varselet. */
class VirketSvar : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val id = intent.getStringExtra("id") ?: return
        val svar = intent.getIntExtra("svar", -1).takeIf { it in 0..2 } ?: return
        no.sparhell.felles.Konto.init(ctx)
        Lager.last(ctx)
        Handling.virket(ctx, id, svar)
        Lager.skrivNaa(ctx) // appen kan stoppes rett etter et varseltrykk
    }
}

/** Kveldsspørsmålet (av som standard, slås på i Innstillinger): ett vennlig varsel kl. 20 hvis hun ikke har logget noe. */
class Kveld(ctx: Context, p: WorkerParameters) : CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        val d = Lager.last(ctx)
        if (!d.inn.kveldPa) return Result.success()
        val idag = Klokke.idag()
        if (d.paDag(idag).isEmpty() && !d.erBraDag(idag)) vis(ctx)
        planlegg(ctx)
        return Result.success()
    }

    companion object {
        /** Til neste kl. 20:00:01. */
        fun ventMs(naa: java.time.ZonedDateTime): Long {
            var neste = naa.toLocalDate().atTime(LocalTime.of(20, 0)).atZone(naa.zone)
            if (!neste.isAfter(naa)) neste = naa.toLocalDate().plusDays(1).atTime(LocalTime.of(20, 0)).atZone(naa.zone)
            return Duration.between(naa, neste).toMillis() + 1000
        }

        fun planlegg(ctx: Context) {
            // Med tidssone (sommertid) og i millisekunder: avrundet til hele minutter gikk varselet litt før kl. 20 og så én gang til.
            val vent = ventMs(java.time.ZonedDateTime.now())
            WorkManager.getInstance(ctx).enqueueUniqueWork(
                "kveld", ExistingWorkPolicy.REPLACE,
                OneTimeWorkRequestBuilder<Kveld>().setInitialDelay(vent, TimeUnit.MILLISECONDS).build(),
            )
        }

        fun stopp(ctx: Context) = WorkManager.getInstance(ctx).cancelUniqueWork("kveld")

        private fun vis(ctx: Context) {
            if (Build.VERSION.SDK_INT >= 33 &&
                ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) return
            ctx.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel("kveld", "Kveldsspørsmål", NotificationManager.IMPORTANCE_LOW),
            )
            val apne = PendingIntent.getActivity(ctx, 10, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE)
            val v = NotificationCompat.Builder(ctx, "kveld")
                .setSmallIcon(R.drawable.ic_varsel)
                .setContentTitle("Hvordan har dagen vært?")
                .setContentText("Logg det som har plaget deg, eller merk dagen som bra.")
                .setContentIntent(apne)
                .setAutoCancel(true)
                .build()
            NotificationManagerCompat.from(ctx).notify(4300, v)
        }
    }
}
