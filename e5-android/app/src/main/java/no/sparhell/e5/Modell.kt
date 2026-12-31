package no.sparhell.e5

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import no.sparhell.felles.Feillogg
import no.sparhell.felles.Konto
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.UUID

/** «I dag» kan byttes ut i testene, så de ikke avhenger av når de kjøres. */
object Klokke {
    var naa: () -> Instant = { Instant.now() }
    fun idag(): LocalDate = naa().atZone(ZoneId.systemDefault()).toLocalDate()
}

fun nyId(): String = UUID.randomUUID().toString()
private var sistStempel = 0L
/** Går klokka på den andre telefonen foran, må neste endring her likevel bli nyere enn det som kom derfra. */
@Synchronized fun setSistStempel(sett: Long) { sistStempel = maxOf(sistStempel, sett) }
@Synchronized fun stempel(): Long { sistStempel = maxOf(Klokke.naa().toEpochMilli(), sistStempel + 1); return sistStempel }

data class Plante(
    val id: String,
    val navn: String = "",
    /** Hvor mange dager det skal gå mellom hver vanning (minst 1). */
    val dagerMellom: Int = 7,
    /** Dagen den sist ble vannet. Null = ikke vannet ennå. */
    val sistVannet: LocalDate? = null,
    val opprettet: Long = 0,
    val endret: Long = 0,
    val slettet: Boolean = false,
) {
    val visNavn: String get() = navn.trim().ifEmpty { "Uten navn" }
    /** Dagen den trenger vann. En plante som ikke er vannet ennå, trenger vann med en gang. */
    fun nesteVanning(idag: LocalDate): LocalDate = sistVannet?.plusDays(dagerMellom.toLong()) ?: idag
    /** Dager til neste vanning. Negativt = over tiden. */
    fun dagerTil(idag: LocalDate): Long = ChronoUnit.DAYS.between(idag, nesteVanning(idag))
    fun trengerVann(idag: LocalDate) = dagerTil(idag) <= 0
}

/** Teksten under navnet: «Trenger vann i dag», «Vannes om 3 dager» osv. */
fun vannTekst(p: Plante, idag: LocalDate): String {
    val d = p.dagerTil(idag)
    return when {
        p.sistVannet == null -> "Ikke vannet ennå"
        d < -1 -> "Skulle vært vannet for ${-d} dager siden"
        d == -1L -> "Skulle vært vannet i går"
        d == 0L -> "Trenger vann i dag"
        d == 1L -> "Vannes i morgen"
        else -> "Vannes om $d dager"
    }
}

data class Data(
    val planter: List<Plante> = emptyList(),
    /** Når hun sist slettet alt. Det som er eldre, skal ikke komme tilbake fra en annen telefon. */
    val slettetAlt: Long = 0,
) {
    fun nyesteStempel(): Long = maxOf(slettetAlt, planter.maxOfOrNull { it.endret } ?: 0L)
    val aktive: List<Plante> get() = planter.filter { !it.slettet }
    fun plante(id: String) = aktive.firstOrNull { it.id == id }
    /** Den som trenger vann først, øverst. Like dager: etter navn. */
    fun sortert(idag: LocalDate): List<Plante> = aktive.sortedWith(compareBy<Plante> { it.nesteVanning(idag) }.thenBy { it.visNavn.lowercase() }.thenBy { it.id })
    fun trengerVann(idag: LocalDate): List<Plante> = sortert(idag).filter { it.trengerVann(idag) }
}

object Json {
    fun tilJson(d: Data): JSONObject = JSONObject().apply {
        put("versjon", 1)
        if (d.slettetAlt > 0) put("slettetAlt", d.slettetAlt)
        put("planter", JSONArray(d.planter.map { p ->
            JSONObject().put("id", p.id).put("navn", p.navn).put("dagerMellom", p.dagerMellom)
                .put("sistVannet", p.sistVannet?.toString() ?: JSONObject.NULL)
                .put("opprettet", p.opprettet).put("endret", p.endret).put("slettet", p.slettet)
        }))
    }

    fun fraJson(o: JSONObject): Data {
        val a = o.optJSONArray("planter")
        val planter = if (a == null) emptyList() else (0 until a.length()).mapNotNull { i ->
            runCatching {
                val x = a.getJSONObject(i)
                Plante(
                    id = x.getString("id"), navn = x.optString("navn"), dagerMellom = x.optInt("dagerMellom", 7).coerceAtLeast(1),
                    sistVannet = if (x.isNull("sistVannet")) null else LocalDate.parse(x.getString("sistVannet")),
                    opprettet = x.optLong("opprettet"), endret = x.optLong("endret"), slettet = x.optBoolean("slettet"),
                )
            }.getOrNull()
        }
        return Data(planter, o.optLong("slettetAlt"))
    }
}

/** Sammenslåing mellom telefonen og kontoen: per plante vinner det som er endret sist. Slettede blir stående som «slettet». */
object Flett {
    fun flett(a: Data, b: Data): Data {
        val t = maxOf(a.slettetAlt, b.slettetAlt)
        fun Data.etter() = if (t <= 0) this else copy(planter = planter.filter { it.endret > t })
        val m = LinkedHashMap<String, Plante>()
        (a.etter().planter + b.etter().planter).forEach { x -> val f = m[x.id]; if (f == null || x.endret > f.endret) m[x.id] = x }
        return Data(m.values.sortedBy { it.id }, t).also { setSistStempel(it.nyesteStempel()) }
    }
}

/** Dataene på telefonen. Alt lagres med en gang (autolagring) og sendes til kontoen litt etter. */
object Lager {
    val data = MutableStateFlow<Data?>(null)
    private val laas = Any()
    private val skriveScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var skriveJobb: Job? = null

    private fun fil(ctx: Context, id: String? = Konto.id(ctx)) = File(ctx.filesDir, "testhage-${id ?: "lokal"}.json")

    fun last(ctx: Context): Data = synchronized(laas) {
        data.value ?: lesFil(ctx).also { data.value = it; setSistStempel(it.nyesteStempel()) }
    }

    /** Er fila ødelagt, tas en kopi (.bad) og feilen lagres. Kontoen slås uansett sammen med telefonen, så den skrives aldri over med tomt. */
    private fun lesFil(ctx: Context): Data {
        val f = fil(ctx)
        if (!f.exists()) return Data()
        return runCatching { Json.fraJson(JSONObject(f.readText())) }.getOrElse { e ->
            runCatching { f.copyTo(File(f.path + ".bad"), overwrite = true) }
            Feillogg.logg(ctx, "Lager.last", "Datafila kunne ikke leses: ${e.javaClass.simpleName}")
            Data()
        }
    }

    /** Skjermen oppdateres med en gang; fila skrives litt etter, ikke for hvert tastetrykk. */
    private fun skriv(ctx: Context, d: Data) {
        data.value = d
        skriveJobb?.cancel()
        skriveJobb = skriveScope.launch { delay(300); skrivNaa(ctx) }
    }

    fun skrivNaa(ctx: Context, konto: String? = Konto.id(ctx)) = synchronized(laas) {
        val d = data.value ?: return@synchronized
        val f = fil(ctx, konto); val tmp = File(f.path + ".tmp")
        runCatching {
            tmp.writeText(Json.tilJson(d).toString())
            if (!tmp.renameTo(f)) { f.delete(); check(tmp.renameTo(f)) { "rename" } }
        }.onFailure { e -> Feillogg.logg(ctx, "Lager.skriv", "Datafila ble ikke lagret: ${e.javaClass.simpleName}") }
    }

    fun endre(ctx: Context, f: (Data) -> Data) {
        val endret = synchronized(laas) { val g = last(ctx); val n = f(g); if (n == g) false else { skriv(ctx, n); true } }
        if (endret) Sky.planleggPush(ctx)
    }

    /** For synk: slår sammen med det som ligger på telefonen nå, uten å planlegge ny lagring. */
    fun flettInn(ctx: Context, f: (Data) -> Data): Data = synchronized(laas) { val g = last(ctx); val n = f(g); if (n == g) g else n.also { skriv(ctx, it) } }

    fun erstatt(ctx: Context, d: Data) = synchronized(laas) { skriv(ctx, d) }
    fun nullstill() = synchronized(laas) { skriveJobb?.cancel(); data.value = null }
    fun slettFil(ctx: Context, id: String) = synchronized(laas) {
        skriveJobb?.cancel()
        listOf("", ".bad", ".tmp").forEach { File(fil(ctx, id).path + it).delete() }
    }
}
