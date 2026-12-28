package no.sparhell.e1

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import no.sparhell.felles.FeilBanner
import no.sparhell.felles.Feillogg
import no.sparhell.felles.Konto
import no.sparhell.felles.Svar
import no.sparhell.felles.nettKall
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Én endring som skal til databasen. Alle kan sendes to ganger uten å bli dobbelt (upsert og sletting på id). */
private data class Endring(val metode: String, val sti: String, val body: String?)

/**
 * Husarbeidet, delt mellom de to. Telefonen har en kopi, så alt virker uten nett. Hver endring vises med en gang, legges i en kø på
 * telefonen og sendes så snart det er nett. Kopien byttes bare ut med det som ligger i databasen når køen er tom.
 */
object Lager {
    val data = MutableStateFlow<Data?>(null)
    /** Sann når første henting er ferdig eller feilet. */
    val hentet = MutableStateFlow(false)
    private val laas = Any()
    private val nett = Mutex()
    private val ko = ArrayList<Endring>()
    private var koLastFor: String? = null

    private fun fil(ctx: Context, id: String) = File(ctx.filesDir, "gjory-$id.json")
    private fun koFil(ctx: Context, id: String) = File(ctx.filesDir, "gjory-ko-$id.json")

    fun last(ctx: Context): Data = synchronized(laas) {
        val id = Konto.id(ctx) ?: return@synchronized Data()
        lesKo(ctx, id)
        data.value ?: les(ctx, id).also { data.value = it }
    }

    private fun les(ctx: Context, id: String): Data {
        val f = fil(ctx, id)
        if (!f.exists()) return Data()
        return runCatching { Json.fraFil(JSONObject(f.readText())) }.getOrElse { Feillogg.logg(ctx, "Lager.les", "Kopien på telefonen kunne ikke leses"); Data() }
    }

    private fun lesKo(ctx: Context, id: String) {
        if (koLastFor == id) return
        ko.clear(); koLastFor = id
        val f = koFil(ctx, id)
        if (f.exists()) runCatching {
            val a = JSONArray(f.readText())
            for (i in 0 until a.length()) a.getJSONObject(i).let { ko += Endring(it.getString("m"), it.getString("s"), if (it.isNull("b")) null else it.getString("b")) }
        }.onFailure { Feillogg.logg(ctx, "Lager.lesKo", "Ventende endringer kunne ikke leses") }
    }

    private fun skrivTrygt(ctx: Context, f: File, tekst: String) {
        val tmp = File(f.path + ".tmp")
        runCatching { tmp.writeText(tekst); if (!tmp.renameTo(f)) { f.delete(); check(tmp.renameTo(f)) } }
            .onFailure { Feillogg.logg(ctx, "Lager.skriv", "Fikk ikke lagret på telefonen: ${it.javaClass.simpleName}") }
    }
    private val filLaas = Any()
    /** Skrives utenfor [laas], så neste trykk aldri venter på fila. */
    private fun skriv(ctx: Context, id: String) = synchronized(filLaas) { val d = data.value; if (d != null && Konto.id(ctx) == id) skrivTrygt(ctx, fil(ctx, id), Json.fil(d).toString()) }
    private fun skrivKo(ctx: Context, id: String) = skrivTrygt(ctx, koFil(ctx, id),
        JSONArray(ko.map { JSONObject().put("m", it.metode).put("s", it.sti).put("b", it.body ?: JSONObject.NULL) }).toString())

    fun antallVenter(ctx: Context, id: String): Int = synchronized(laas) { lesKo(ctx, id); ko.size }

    private fun endre(ctx: Context, ny: (Data) -> Data, vararg e: Endring) {
        val id = Konto.id(ctx) ?: return
        synchronized(laas) {
            data.value = ny(last(ctx)); ko += e.filter { !(it.metode == "PATCH" && it.body == "{}") }
            skrivKo(ctx, id)
        }
        Konto.scope.launch { if (Konto.id(ctx) == id) skriv(ctx, id); Widget.oppdater(ctx); send(ctx) }
        Synk.planlegg(ctx)
    }

    private fun lagreRad(tabell: String, o: JSONObject) = Endring("POST", "/rest/v1/$tabell?on_conflict=id", o.toString())
    /** Bare feltene som er endret, sendes. Ellers ville en telefon med gammel kopi skrevet over det den andre nettopp har endret. */
    private fun rad(tabell: String, foer: JSONObject?, ny: JSONObject): Endring {
        if (foer == null) return lagreRad(tabell, ny)
        val ulikt = JSONObject(); ny.keys().forEach { k -> if (ny.get(k).toString() != foer.opt(k)?.toString()) ulikt.put(k, ny.get(k)) }
        return Endring("PATCH", "/rest/v1/$tabell?id=eq.${ny.get("id")}", ulikt.toString())
    }
    private fun rad(d: Data, o: Oppgave) = rad("gjory_oppgaver", d.oppgave(o.id)?.let { Json.til(it) }, Json.til(o))
    private fun slettRad(tabell: String, id: String) = Endring("DELETE", "/rest/v1/$tabell?id=eq.$id", null)

    fun lagre(ctx: Context, o: Oppgave) = endre(ctx, { d -> d.copy(oppgaver = d.oppgaver.filter { it.id != o.id } + o) }, rad(last(ctx), o))
    fun lagre(ctx: Context, r: Rom) = endre(ctx, { d -> d.copy(rom = d.rom.filter { it.id != r.id } + r) }, rad("gjory_rom", last(ctx).rom.firstOrNull { it.id == r.id }?.let { Json.til(it) }, Json.til(r)))
    fun slett(ctx: Context, r: Rom) = endre(ctx, { d -> d.copy(rom = d.rom.filter { it.id != r.id }) }, slettRad("gjory_rom", r.id))
    fun lagre(ctx: Context, p: Person) = endre(ctx, { d -> d.copy(personer = (d.personer.filter { it.id != p.id } + p).sortedBy { it.rekkefolge }) }, rad("gjory_personer", last(ctx).person(p.id)?.let { Json.til(it) }, Json.til(p)))
    fun lagre(ctx: Context, o: Oppsett) = endre(ctx, { it.copy(oppsett = o) }, rad("gjory_oppsett", Json.til(last(ctx).oppsett), Json.til(o)))
    fun lagre(ctx: Context, g: Gjort, o: Oppgave) = endre(ctx, { d -> d.copy(historikk = d.historikk.filter { it.id != g.id } + g, oppgaver = d.oppgaver.filter { it.id != o.id } + o) },
        lagreRad("gjory_historikk", Json.til(g)), rad(last(ctx), o))
    fun slett(ctx: Context, g: Gjort, o: Oppgave) = endre(ctx, { d -> d.copy(historikk = d.historikk.filter { it.id != g.id }, oppgaver = d.oppgaver.filter { it.id != o.id } + o) },
        slettRad("gjory_historikk", g.id), rad(last(ctx), o))
    fun slett(ctx: Context, o: Oppgave) = endre(ctx, { d -> d.copy(oppgaver = d.oppgaver.filter { it.id != o.id }, historikk = d.historikk.filter { it.oppgaveId != o.id }) }, slettRad("gjory_oppgaver", o.id))
    /** Setter tilbake en slettet oppgave med hele historikken. */
    fun gjenopprett(ctx: Context, o: Oppgave, h: List<Gjort>) = endre(ctx, { d -> d.copy(oppgaver = d.oppgaver.filter { it.id != o.id } + o, historikk = d.historikk.filter { it.oppgaveId != o.id } + h) },
        *(listOf(lagreRad("gjory_oppgaver", Json.til(o))) + if (h.isEmpty()) emptyList() else listOf(Endring("POST", "/rest/v1/gjory_historikk?on_conflict=id", JSONArray(h.map { Json.til(it) }).toString()))).toTypedArray())

    /** Sender køen i rekkefølge. Sann når alt er lagret i databasen. */
    suspend fun send(ctx: Context): Boolean = nett.withLock { sendKo(ctx) }

    private suspend fun sendKo(ctx: Context): Boolean {
        val id = Konto.id(ctx) ?: return false
        while (true) {
            val e = synchronized(laas) { lesKo(ctx, id); ko.firstOrNull() } ?: return true
            val s = nettKall(ctx, e.metode, e.sti, e.body, mapOf("Prefer" to "resolution=merge-duplicates,return=minimal")) ?: return false
            if (Konto.id(ctx) != id) return false
            // Tjeneren sier nei til selve endringen: den ville stoppet resten for alltid. Meld fra, og hent det som gjelder.
            val avvist = s.kode in listOf(400, 403, 404, 409, 422)
            if (!s.ok && !avvist) { feil(ctx, s); return false }
            if (avvist) FeilBanner.vis(ctx, "Husarbeidet", "HTTP ${s.kode}", "Én endring ble ikke godtatt og er tatt bort.", "Lager.send") { Konto.scope.launch { hent(ctx) } }
            if (avvist) Konto.scope.launch { hent(ctx) }   // vis det som faktisk gjelder
            synchronized(laas) { if (ko.firstOrNull() == e) { ko.removeAt(0); skrivKo(ctx, id) } }
        }
    }

    private fun feil(ctx: Context, s: Svar) {
        if (s.kode > 0 && s.kode != 401) FeilBanner.vis(ctx, "Husarbeidet", "HTTP ${s.kode}", "Endringene ligger på telefonen og sendes senere.", "Lager.nett") { Konto.scope.launch { hent(ctx) } }
    }

    private suspend fun <T> tabell(ctx: Context, navn: String, orden: String, f: (JSONObject) -> T): List<T>? {
        val ut = ArrayList<T>(); var fra = 0
        while (true) {   // databasen gir høyst 1000 rader om gangen
            val s = nettKall(ctx, "GET", "/rest/v1/$navn?select=*&order=$orden&limit=1000&offset=$fra") ?: return null
            if (!s.ok) { feil(ctx, s); return null }
            val antall = runCatching { JSONArray(s.tekst).length() }.getOrElse { return null }
            ut += Json.rader(s.tekst, f)
            if (antall < 1000) return ut
            fra += 1000
        }
    }

    suspend fun hent(ctx: Context) { try { nett.withLock { hentInn(ctx) } } finally { hentet.value = true } }

    private suspend fun hentInn(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        last(ctx)
        if (!sendKo(ctx)) return
        val meg = tabell(ctx, "gjory_medlemmer", "person") { it.getString("person") } ?: return
        val personer = tabell(ctx, "gjory_personer", "rekkefolge", Json::person) ?: return
        val rom = tabell(ctx, "gjory_rom", "rekkefolge,id", Json::rom) ?: return
        val oppgaver = tabell(ctx, "gjory_oppgaver", "id", Json::oppgave) ?: return
        val historikk = tabell(ctx, "gjory_historikk", "tid.desc,id", Json::gjort)?.distinctBy { it.id } ?: return
        val oppsett = tabell(ctx, "gjory_oppsett", "id", Json::oppsett) ?: return
        synchronized(laas) {
            if (Konto.id(ctx) != id || ko.isNotEmpty()) return   // endret mens vi hentet: telefonen har det nyeste
            data.value = Data(personer, rom, oppgaver, historikk, oppsett.firstOrNull() ?: Oppsett(), meg.firstOrNull())
        }
        skriv(ctx, id); Widget.oppdater(ctx)
    }

    fun nullstill() = synchronized(laas) { data.value = null; ko.clear(); koLastFor = null; hentet.value = false }
    fun glem(ctx: Context, id: String) = synchronized(laas) { fil(ctx, id).delete(); koFil(ctx, id).delete() }
    /** For testene. */
    fun erstatt(ctx: Context, d: Data) = synchronized(laas) { last(ctx); data.value = d; hentet.value = true }
}

/** Sender det som venter når det er nett, også når appen er lukket. */
class Synk(ctx: Context, p: androidx.work.WorkerParameters) : androidx.work.CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result = if (Konto.id(applicationContext) == null || Lager.send(applicationContext)) Result.success() else Result.retry()

    companion object {
        fun planlegg(ctx: Context) {
            val krav = androidx.work.Constraints.Builder().setRequiredNetworkType(androidx.work.NetworkType.CONNECTED).build()
            androidx.work.WorkManager.getInstance(ctx.applicationContext).enqueueUniqueWork("gjory-synk", androidx.work.ExistingWorkPolicy.KEEP,
                androidx.work.OneTimeWorkRequestBuilder<Synk>().setConstraints(krav).setInitialDelay(5, java.util.concurrent.TimeUnit.SECONDS)
                    .setBackoffCriteria(androidx.work.BackoffPolicy.EXPONENTIAL, 30, java.util.concurrent.TimeUnit.SECONDS).build())
        }
    }
}
