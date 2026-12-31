package no.sparhell.e3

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

/** Lista som alltid finnes. Fast id, så to telefoner ikke får hver sin første liste. */
const val FORSTE_LISTE = "standard"
const val FORSTE_LISTE_NAVN = "Ønskelista mi"

data class Liste(val id: String, val navn: String, val rekkefolge: Int = 0, val endret: Long = 0, val slettet: Boolean = false)

data class Onske(
    val id: String,
    val listeId: String = FORSTE_LISTE,
    val navn: String = "",
    val kategori: String = "",
    /** Prisen i øre. Null = ikke oppgitt. */
    val pris: Long? = null,
    val lenke: String = "",
    /** Id-en til bildet (se Bilder). Tom = ikke noe bilde. */
    val bilde: String = "",
    /** Belønning: hvor mange langtidspoeng fra Vaner det koster. Null = koster ikke poeng. */
    val poeng: Int? = null,
    /** Belønning: hvor mange dager på rad i 75 Hard som skal til. Null = ikke et krav. */
    val dager: Int? = null,
    /** Dagen kravet om dager på rad ble satt. Rekker fra før det teller ikke. */
    val dagerFra: LocalDate? = null,
    /** Dagen hun fikk det. Null = står på lista. */
    val fatt: LocalDate? = null,
    /** Trekket i Vaner da belønningen ble brukt, så det kan angres. Tom = ingen poeng brukt. */
    val brukId: String = "",
    val opprettet: Long = 0,
    val endret: Long = 0,
    val slettet: Boolean = false,
) {
    val erBelonning: Boolean get() = poeng != null || dager != null
    val visNavn: String get() = navn.trim().ifEmpty { "Uten navn" }
}

data class Data(
    val lister: List<Liste> = emptyList(),
    val onsker: List<Onske> = emptyList(),
    /** Når hun sist slettet alt. Det som er eldre, skal ikke komme tilbake fra en annen telefon. */
    val slettetAlt: Long = 0,
) {
    fun nyesteStempel(): Long = maxOf(slettetAlt, lister.maxOfOrNull { it.endret } ?: 0L, onsker.maxOfOrNull { it.endret } ?: 0L)

    /** Listene hun ser. Den første finnes alltid, til hun har slettet den og har en annen. */
    val aktiveLister: List<Liste> get() {
        val egne = lister.filter { !it.slettet }.sortedWith(compareBy({ it.rekkefolge }, { it.id }))
        val forste = lister.firstOrNull { it.id == FORSTE_LISTE }
        return when {
            forste == null -> listOf(Liste(FORSTE_LISTE, FORSTE_LISTE_NAVN)) + egne
            egne.isEmpty() -> listOf(Liste(FORSTE_LISTE, FORSTE_LISTE_NAVN))
            else -> egne
        }
    }

    val aktive: List<Onske> get() = onsker.filter { !it.slettet }
    fun onske(id: String) = aktive.firstOrNull { it.id == id }

    /** Ønskene i en liste, nyeste øverst. Hører et ønske til en liste som er borte, vises det i den første, så det aldri blir usynlig. */
    fun iListe(listeId: String): List<Onske> {
        val l = aktiveLister; val ider = l.map { it.id }.toSet()
        return aktive.filter { (if (it.listeId in ider) it.listeId else l.first().id) == listeId }.sortedByDescending { it.opprettet }
    }

    /** Kategoriene hun har brukt, de vanligste først. */
    fun kategorier(blant: List<Onske> = aktive): List<String> =
        blant.map { it.kategori.trim() }.filter { it.isNotEmpty() }.groupingBy { it }.eachCount().entries
            .sortedWith(compareByDescending<Map.Entry<String, Int>> { it.value }.thenBy { it.key.lowercase() }).map { it.key }
}

/** Forslag til hun har laget sine egne. */
val KATEGORI_FORSLAG = listOf("Klær", "Bøker", "Hjem", "Hobby", "Opplevelser")

// ---------- Pris og lenke ----------

/** «1 299,50» → 129950 øre. Null når det ikke er et tall. */
fun lesPris(t: String): Long? {
    val s = t.lowercase().replace("kr", "").filter { !it.isWhitespace() && it != '\u00a0' }.removeSuffix(",-").removeSuffix("-")
    // Punktum foran nøyaktig tre sifre er tusenskille (1.299), ellers desimaltegn (12.50).
    val n = (if (Regex("""\d{1,3}(\.\d{3})+(,\d{1,2})?""").matches(s)) s.replace(".", "") else s).replace(',', '.')
    if (!Regex("""\d{1,9}(\.\d{0,2})?""").matches(n)) return null
    return n.trimEnd('.').toBigDecimal().movePointRight(2).toLong()
}

private fun tusen(n: Long): String = n.toString().reversed().chunked(3).joinToString("\u00a0").reversed()
/** 129950 → «1 299,50 kr», 129900 → «1 299 kr». */
fun prisTekst(ore: Long): String = tusen(ore / 100) + (if (ore % 100 != 0L) "," + (ore % 100).toString().padStart(2, '0') else "") + "\u00a0kr"
/** Slik prisen står i feltet når det åpnes. */
fun prisFelt(ore: Long?): String = ore?.let { "${it / 100}" + (if (it % 100 != 0L) "," + (it % 100).toString().padStart(2, '0') else "") } ?: ""

/** Lenken slik den kan åpnes: https foran når det mangler. Null når det ikke ligner en adresse. */
fun helLenke(t: String): String? {
    // Deler hun fra en butikkapp, kommer det ofte tekst foran selve lenken.
    val s = Regex("""https?://\S+""", RegexOption.IGNORE_CASE).find(t)?.value ?: t.trim()
    if (s.isEmpty() || s.any { it.isWhitespace() }) return null
    val u = when {
        s.startsWith("https://", true) -> s
        s.startsWith("http://", true) -> "https://" + s.substring(7)
        "://" in s -> return null
        else -> "https://$s"
    }
    val vert = runCatching { java.net.URL(u).host }.getOrNull() ?: return null
    return u.takeIf { Regex("""[^.\s]+(\.[^.\s]+)+""").matches(vert) }
}
/** «www.eksempel.no/vare/1» → «eksempel.no». */
fun nettsted(lenke: String): String? = helLenke(lenke)?.let { java.net.URL(it).host.removePrefix("www.") }

// ---------- JSON ----------

object Json {
    fun tilJson(d: Data): JSONObject = JSONObject().apply {
        put("versjon", 1)
        if (d.slettetAlt > 0) put("slettetAlt", d.slettetAlt)
        put("lister", JSONArray(d.lister.map { l ->
            JSONObject().put("id", l.id).put("navn", l.navn).put("rekkefolge", l.rekkefolge).put("endret", l.endret).put("slettet", l.slettet)
        }))
        put("onsker", JSONArray(d.onsker.map { o ->
            JSONObject().put("id", o.id).put("listeId", o.listeId).put("navn", o.navn).put("kategori", o.kategori)
                .put("pris", o.pris ?: JSONObject.NULL).put("lenke", o.lenke).put("bilde", o.bilde)
                .put("poeng", o.poeng ?: JSONObject.NULL).put("dager", o.dager ?: JSONObject.NULL)
                .put("dagerFra", o.dagerFra?.toString() ?: JSONObject.NULL).put("fatt", o.fatt?.toString() ?: JSONObject.NULL)
                .put("brukId", o.brukId).put("opprettet", o.opprettet).put("endret", o.endret).put("slettet", o.slettet)
        }))
    }

    private fun <T> liste(a: JSONArray?, f: (JSONObject) -> T): List<T> =
        if (a == null) emptyList() else (0 until a.length()).mapNotNull { i -> runCatching { f(a.getJSONObject(i)) }.getOrNull() }
    private fun JSONObject.dag(k: String): LocalDate? = if (isNull(k)) null else LocalDate.parse(getString(k))

    fun fraJson(o: JSONObject): Data = Data(
        lister = liste(o.optJSONArray("lister")) { l ->
            Liste(l.getString("id"), l.getString("navn"), l.optInt("rekkefolge"), l.optLong("endret"), l.optBoolean("slettet"))
        },
        onsker = liste(o.optJSONArray("onsker")) { x ->
            Onske(
                id = x.getString("id"), listeId = x.optString("listeId", FORSTE_LISTE), navn = x.optString("navn"), kategori = x.optString("kategori"),
                pris = if (x.isNull("pris")) null else x.getLong("pris"), lenke = x.optString("lenke"), bilde = x.optString("bilde"),
                poeng = if (x.isNull("poeng")) null else x.getInt("poeng"), dager = if (x.isNull("dager")) null else x.getInt("dager"),
                dagerFra = x.dag("dagerFra"), fatt = x.dag("fatt"), brukId = x.optString("brukId"),
                opprettet = x.optLong("opprettet"), endret = x.optLong("endret"), slettet = x.optBoolean("slettet"),
            )
        },
        slettetAlt = o.optLong("slettetAlt"),
    )
}

/** Sammenslåing mellom telefonen og kontoen: per liste og per ønske vinner det som er endret sist. Slettede blir stående som «slettet». */
object Flett {
    private fun <T> slaSammen(a: List<T>, b: List<T>, id: (T) -> String, endret: (T) -> Long): List<T> {
        val m = LinkedHashMap<String, T>()
        (a + b).forEach { x -> val f = m[id(x)]; if (f == null || endret(x) > endret(f)) m[id(x)] = x }
        return m.values.sortedBy(id) // fast rekkefølge, så to telefoner med det samme innholdet er like
    }

    fun flett(a: Data, b: Data): Data {
        val t = maxOf(a.slettetAlt, b.slettetAlt)
        fun Data.etter() = if (t <= 0) this else copy(lister = lister.filter { it.endret > t }, onsker = onsker.filter { it.endret > t })
        val x = a.etter(); val y = b.etter()
        return Data(slaSammen(x.lister, y.lister, { it.id }, { it.endret }), slaSammen(x.onsker, y.onsker, { it.id }, { it.endret }), t)
            .also { setSistStempel(it.nyesteStempel()) }
    }
}

/** Dataene på telefonen. Alt lagres med en gang (autolagring) og sendes til kontoen litt etter. */
object Lager {
    val data = MutableStateFlow<Data?>(null)
    private val laas = Any()
    private val skriveScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var skriveJobb: Job? = null

    private fun fil(ctx: Context, id: String? = Konto.id(ctx)) = File(ctx.filesDir, "onskeliste-${id ?: "lokal"}.json")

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
