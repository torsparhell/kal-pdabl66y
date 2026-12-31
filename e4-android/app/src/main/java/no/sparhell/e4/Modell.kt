package no.sparhell.e4

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.util.UUID

/** «I dag» og «nå» kan byttes ut i testene, så de ikke avhenger av når de kjøres. */
object Klokke {
    var naa: () -> Instant = { Instant.now() }
    fun idag(): LocalDate = naa().atZone(ZoneId.systemDefault()).toLocalDate()
}

fun nyId(): String = UUID.randomUUID().toString()
private var sistStempel = 0L
/** Går klokka på den andre telefonen foran, må neste endring her likevel bli nyere enn det som kom derfra. */
@Synchronized fun setSistStempel(sett: Long) { sistStempel = maxOf(sistStempel, sett) }
/** Tidsstempel for sammenslåing. Alltid større enn forrige, så to endringer i samme millisekund ikke står likt. */
@Synchronized fun stempel(): Long { sistStempel = maxOf(Klokke.naa().toEpochMilli(), sistStempel + 1); return sistStempel }

enum class Slag { UTGIFT, INNTEKT }

/** Alle beløp er hele øre, så summene aldri får avrundingsfeil. [ramme] er per måned, 0 = ingen ramme (bare utgifter har ramme). */
data class Kategori(
    val id: String, val navn: String, val slag: Slag, val ramme: Long = 0, val rekkefolge: Int = 0,
    val endret: Long = 0, val slettet: Boolean = false,
)

/** En inntekt eller en utgift. [kategoriId] tom = uten kategori. */
data class Post(
    val id: String, val slag: Slag, val belop: Long, val kategoriId: String, val dato: LocalDate, val notat: String = "",
    val endret: Long = 0, val slettet: Boolean = false,
)

enum class KontoType(val tekst: String) { BRUK("Brukskonto"), SPARING("Sparing"), GJELD("Gjeld") }

/** En konto med saldo hun legger inn selv, hele øre. Gjeld legges inn som et positivt beløp og trekkes fra i rapporten. */
data class Konto(
    val id: String, val navn: String, val type: KontoType, val saldo: Long = 0, val rekkefolge: Int = 0,
    val endret: Long = 0, val slettet: Boolean = false,
)

data class Data(
    val kategorier: List<Kategori> = emptyList(),
    val poster: List<Post> = emptyList(),
    /** Når hun sist slettet alt. Det som er eldre, skal ikke komme tilbake fra en annen telefon. */
    val slettetAlt: Long = 0,
    val kontoer: List<Konto> = emptyList(),
) {
    fun nyesteStempel(): Long = maxOf(kategorier.maxOfOrNull { it.endret } ?: 0L, poster.maxOfOrNull { it.endret } ?: 0L, kontoer.maxOfOrNull { it.endret } ?: 0L, slettetAlt)
    fun aktiveKontoer() = kontoer.filter { !it.slettet }.sortedWith(compareBy({ it.type.ordinal }, { it.rekkefolge }, { it.endret }))
    fun kontoer(t: KontoType) = aktiveKontoer().filter { it.type == t }
    fun kontoSum(t: KontoType) = kontoer(t).sumOf { it.saldo }
    /** Brukskonto + sparing − gjeld. */
    fun beholdning() = kontoSum(KontoType.BRUK) + kontoSum(KontoType.SPARING) - kontoSum(KontoType.GJELD)
    fun aktive(slag: Slag) = kategorier.filter { !it.slettet && it.slag == slag }.sortedWith(compareBy({ it.rekkefolge }, { it.endret }))
    fun kategori(id: String) = kategorier.firstOrNull { it.id == id && !it.slettet }
    val tom get() = kategorier.none { !it.slettet } && poster.none { !it.slettet } && kontoer.none { !it.slettet }

    fun iMaaned(m: YearMonth) = poster.filter { !it.slettet && YearMonth.from(it.dato) == m }
        .sortedWith(compareByDescending<Post> { it.dato }.thenByDescending { it.endret })
    fun sum(m: YearMonth, slag: Slag) = iMaaned(m).filter { it.slag == slag }.sumOf { it.belop }
    fun sum(m: YearMonth, k: Kategori) = iMaaned(m).filter { it.slag == k.slag && it.kategoriId == k.id }.sumOf { it.belop }
    /** Det som står uten kategori, også når kategorien er fjernet: summen øverst og radene skal alltid stemme. */
    fun utenKategori(m: YearMonth, slag: Slag) = iMaaned(m).filter { it.slag == slag && kategori(it.kategoriId)?.slag != slag }.sumOf { it.belop }
}

/** Forslag til kategorier. Faste id-er, så to telefoner som velger det samme forslaget, får én kategori. */
val FORSLAG: List<Kategori> = listOf("mat" to "Mat", "bolig" to "Bolig", "transport" to "Transport", "klar" to "Klær", "moro" to "Moro", "helse" to "Helse", "abonnement" to "Abonnementer")
    .mapIndexed { i, (id, navn) -> Kategori("std-$id", navn, Slag.UTGIFT, rekkefolge = i) } +
    listOf("lonn" to "Lønn", "gave" to "Gaver", "salg" to "Salg").mapIndexed { i, (id, navn) -> Kategori("std-$id", navn, Slag.INNTEKT, rekkefolge = i) }

/** Forslagene hun ikke alt har, verken som forslag eller med samme navn. */
fun Data.forslag(slag: Slag): List<Kategori> {
    val har = aktive(slag)
    return FORSLAG.filter { f -> f.slag == slag && har.none { it.id == f.id || it.navn.equals(f.navn, ignoreCase = true) } }
}

// ---------- Beløp ----------

/** «1 234,50», «1234.5», «1.234,50» og «1234 kr» → øre. Null når det ikke er et beløp over 0. */
fun lesBelop(tekst: String): Long? {
    var t = tekst.lowercase().replace("kr", "").filter { !it.isWhitespace() && it != '\u00A0' && it != '\u202F' }
    // Komma er desimaltegn. Punktum er tusenskille når det også er komma, eller når det står nøyaktig tre siffer bak.
    t = if (',' in t) t.replace(".", "").replace(',', '.') else if (Regex("""\d{1,3}(\.\d{3})+""").matches(t)) t.replace(".", "") else t
    if (!Regex("""\d{1,9}(\.\d{0,2})?|\.\d{1,2}""").matches(t)) return null
    return java.math.BigDecimal(if (t.startsWith(".")) "0$t" else t.removeSuffix(".")).movePointRight(2).toLong().takeIf { it > 0 }
}

/** Beløpet slik det står i et felt: «1234» eller «1234,50». */
fun feltBelop(ore: Long): String = if (ore <= 0) "" else if (ore % 100 == 0L) "${ore / 100}" else "${ore / 100},${"%02d".format(ore % 100)}"

/** «1 234 kr» eller «1 234,50 kr», med harde mellomrom så beløpet aldri brytes over to linjer. */
fun kr(ore: Long): String {
    val a = kotlin.math.abs(ore)
    val hele = (a / 100).toString().reversed().chunked(3).joinToString("\u00A0").reversed()
    return (if (ore < 0) "−" else "") + hele + (if (a % 100 == 0L) "" else ",${"%02d".format(a % 100)}") + "\u00A0kr"
}

// ---------- JSON ----------

object Json {
    fun tilJson(d: Data): JSONObject = JSONObject().apply {
        put("versjon", 1)
        if (d.slettetAlt > 0) put("slettetAlt", d.slettetAlt)
        put("kategorier", JSONArray(d.kategorier.map { k ->
            JSONObject().put("id", k.id).put("navn", k.navn).put("slag", k.slag.name).put("ramme", k.ramme).put("rekkefolge", k.rekkefolge)
                .put("endret", k.endret).put("slettet", k.slettet)
        }))
        put("kontoer", JSONArray(d.kontoer.map { k ->
            JSONObject().put("id", k.id).put("navn", k.navn).put("type", k.type.name).put("saldo", k.saldo).put("rekkefolge", k.rekkefolge)
                .put("endret", k.endret).put("slettet", k.slettet)
        }))
        put("poster", JSONArray(d.poster.map { p ->
            JSONObject().put("id", p.id).put("slag", p.slag.name).put("belop", p.belop).put("kategoriId", p.kategoriId).put("dato", p.dato.toString())
                .put("notat", p.notat).put("endret", p.endret).put("slettet", p.slettet)
        }))
    }

    /** En rad denne versjonen ikke kan lese, hoppes over her og beholdes i kontoen (Ukjent.behold). */
    private fun <T> liste(a: JSONArray?, f: (JSONObject) -> T): List<T> =
        if (a == null) emptyList() else (0 until a.length()).mapNotNull { i -> runCatching { f(a.getJSONObject(i)) }.getOrNull() }

    fun fraJson(o: JSONObject): Data = Data(
        kategorier = liste(o.optJSONArray("kategorier")) { k ->
            Kategori(k.getString("id"), k.getString("navn"), Slag.valueOf(k.getString("slag")), k.optLong("ramme"), k.optInt("rekkefolge"), k.optLong("endret"), k.optBoolean("slettet"))
        },
        poster = liste(o.optJSONArray("poster")) { p ->
            Post(p.getString("id"), Slag.valueOf(p.getString("slag")), p.getLong("belop"), p.optString("kategoriId"), LocalDate.parse(p.getString("dato")),
                p.optString("notat"), p.optLong("endret"), p.optBoolean("slettet"))
        },
        slettetAlt = o.optLong("slettetAlt"),
        kontoer = liste(o.optJSONArray("kontoer")) { k ->
            Konto(k.getString("id"), k.getString("navn"), KontoType.valueOf(k.getString("type")), k.optLong("saldo"), k.optInt("rekkefolge"), k.optLong("endret"), k.optBoolean("slettet"))
        },
    )
}

/**
 * Sammenslåing mellom telefonen og kontoen (to telefoner): per kategori og per post vinner den som er endret sist.
 * Slettede ting står igjen som «slettet», så en sletting på én telefon ikke kommer tilbake.
 */
object Flett {
    private fun <T> slaSammen(a: List<T>, b: List<T>, id: (T) -> String, endret: (T) -> Long): List<T> {
        val m = LinkedHashMap<String, T>()
        (a + b).forEach { x -> val f = m[id(x)]; if (f == null || endret(x) > endret(f)) m[id(x)] = x }
        return m.values.toList()
    }

    /** Uten det som er eldre enn «Slett alle dataene mine». */
    private fun Data.etter(t: Long): Data = if (t <= 0) this else copy(kategorier = kategorier.filter { it.endret > t }, poster = poster.filter { it.endret > t }, kontoer = kontoer.filter { it.endret > t })

    fun flett(a0: Data, b0: Data): Data {
        val t = maxOf(a0.slettetAlt, b0.slettetAlt); val a = a0.etter(t); val b = b0.etter(t)
        return Data(slaSammen(a.kategorier, b.kategorier, { it.id }, { it.endret }), slaSammen(a.poster, b.poster, { it.id }, { it.endret }), t,
            slaSammen(a.kontoer, b.kontoer, { it.id }, { it.endret }))
            .also { setSistStempel(it.nyesteStempel()) }
    }
}

/** Dataene på telefonen. Alt lagres med en gang og sendes til kontoen litt etter. */
object Lager {
    val data = MutableStateFlow<Data?>(null)
    private val laas = Any()

    private fun fil(ctx: Context): File = File(ctx.filesDir, "e4-${no.sparhell.felles.Konto.id(ctx) ?: "lokal"}.json")

    /** Sann når fila på telefonen ikke kunne leses (ødelagt). */
    @Volatile var fraOdelagtFil = false

    fun last(ctx: Context): Data = synchronized(laas) {
        data.value ?: lesFil(ctx).also { data.value = it; setSistStempel(it.nyesteStempel()) }
    }

    /** Er fila ødelagt, tas en kopi (.bad) og feilen lagres, i stedet for å bli stille til tom data. */
    private fun lesFil(ctx: Context): Data {
        val f = fil(ctx)
        if (!f.exists()) return Data()
        return runCatching { Json.fraJson(JSONObject(f.readText())) }.getOrElse { e ->
            runCatching { f.copyTo(File(f.path + ".bad"), overwrite = true) }
            fraOdelagtFil = true
            no.sparhell.felles.Feillogg.logg(ctx, "Lager.last", "Datafila kunne ikke leses: ${e.javaClass.simpleName}")
            Data()
        }
    }

    private val skriveScope = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.SupervisorJob() + kotlinx.coroutines.Dispatchers.IO)
    private var skriveJobb: kotlinx.coroutines.Job? = null

    /** Oppdaterer skjermen med en gang; fila skrives trygt (tmp + rename) litt etter, ikke på hovedtråden per tastetrykk. */
    private fun skriv(ctx: Context, d: Data) {
        data.value = d
        skriveJobb?.cancel()
        skriveJobb = skriveScope.launch { kotlinx.coroutines.delay(300); skrivNaa(ctx) }
    }

    /** Skriver det som ligger i minnet nå til fila. */
    fun skrivNaa(ctx: Context, konto: String? = null) = synchronized(laas) {
        val d = data.value ?: return@synchronized
        val f = konto?.let { File(ctx.filesDir, "e4-$it.json") } ?: fil(ctx); val tmp = File(f.path + ".tmp")
        runCatching {
            tmp.writeText(Json.tilJson(d).toString())
            if (!tmp.renameTo(f)) { f.delete(); check(tmp.renameTo(f)) { "rename" } }
        }.onFailure { e -> no.sparhell.felles.Feillogg.logg(ctx, "Lager.skriv", "Datafila ble ikke lagret: ${e.javaClass.simpleName}") }
    }

    /** Endrer, lagrer på telefonen og planlegger lagring i kontoen. */
    fun endre(ctx: Context, f: (Data) -> Data) {
        val endret = synchronized(laas) { val g = last(ctx); val n = f(g); if (n == g) false else { skriv(ctx, n); true } }
        if (endret) Sky.planleggPush(ctx)
    }

    /** For synk: slår sammen med det som ligger på telefonen nå, uten å planlegge ny lagring. */
    fun flettInn(ctx: Context, f: (Data) -> Data): Data = synchronized(laas) { f(last(ctx)).also { skriv(ctx, it) } }

    fun erstatt(ctx: Context, d: Data) = synchronized(laas) { skriv(ctx, d); fraOdelagtFil = false }

    fun nullstill() = synchronized(laas) { skriveJobb?.cancel(); data.value = null }

    /** Fjerner alt fra telefonen, også kopien av en uleselig fil. */
    fun slettFil(ctx: Context, id: String) = synchronized(laas) {
        skriveJobb?.cancel()
        listOf("", ".bad", ".tmp").forEach { File(ctx.filesDir, "e4-$id.json$it").delete() }
    }
}
