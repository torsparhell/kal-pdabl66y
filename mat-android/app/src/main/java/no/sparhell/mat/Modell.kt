package no.sparhell.mat

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/** «I dag» og «nå» kan byttes ut i testene, så de ikke avhenger av når de kjøres. */
object Klokke {
    var naa: () -> Instant = { Instant.now() }
    val sone: ZoneId get() = ZoneId.systemDefault()
    fun idag(): LocalDate = naa().atZone(sone).toLocalDate()
}

fun Instant.dato(): LocalDate = atZone(Klokke.sone).toLocalDate()
fun nyId(): String = UUID.randomUUID().toString()
private var sistStempel = 0L
/** Tidsstempel for sammenslåing. Alltid større enn forrige, så to endringer samme millisekund (eller angre rett etter) ikke står likt. */
/** Går klokka på den andre telefonen foran, må neste endring her likevel bli nyere enn det som kom derfra – ellers ble den forkastet (22.12.2026). */
@Synchronized fun setSistStempel(sett: Long) { sistStempel = maxOf(sistStempel, sett) }
@Synchronized fun stempel(): Long { sistStempel = maxOf(Klokke.naa().toEpochMilli(), sistStempel + 1); return sistStempel }

/** Det appen kan vise og ha mål på. Steg er hvor mye ett trykk på + og − endrer målet. */
enum class Naering(val nokkel: String, val tekst: String, val enhet: String, val steg: Double, val standard: Retning) {
    KCAL("kcal", "Kalorier", "kcal", 50.0, Retning.RUNDT),
    PROTEIN("protein", "Protein", "g", 5.0, Retning.MINST),
    FIBER("fiber", "Fiber", "g", 1.0, Retning.MINST),
    SUKKER("sukker", "Sukker", "g", 5.0, Retning.UNDER),
    KARBO("karbo", "Karbo", "g", 10.0, Retning.RUNDT),
    FETT("fett", "Fett", "g", 5.0, Retning.RUNDT),
    METTET("mettet", "Mettet fett", "g", 1.0, Retning.UNDER),
    SALT("salt", "Salt", "g", 0.5, Retning.UNDER),
    JERN("jern", "Jern", "mg", 1.0, Retning.MINST),
}
enum class Retning(val tekst: String) { MINST("Minst"), UNDER("Helst under"), RUNDT("Omtrent") }

/** En næring hun vil se. [tall] er null til hun selv velger et mål – appen foreslår aldri et tall. */
data class Mal(val naering: Naering, val tall: Double? = null, val retning: Retning = naering.standard)

data class Porsjon(val navn: String, val gram: Double)

/** En matvare i et måltid. [per100] mangler det kilden ikke oppgir. */
data class Vare(
    val navn: String, val gram: Double, val mengde: String, val per100: Map<String, Double>,
    val kilde: String = "anslag", val kildeId: String? = null, val kildeNavn: String? = null, val porsjoner: List<Porsjon> = emptyList(),
) {
    /** Hvor tallene kommer fra. Claudes egne anslag er alltid merket. */
    fun kildeTekst(): String = when (kilde) {
        "matvaretabellen" -> "Matvaretabellen" + (kildeNavn?.let { ": $it" } ?: "")
        "kassalapp" -> "Kassalapp, tallene fra pakken"
        "openfoodfacts" -> "Open Food Facts"
        "pakke" -> "Næringstabellen på pakken"
        else -> "Anslag fra Claude"
    }
    /** Nytt gramtall. Mengden i ord («2 skiver») gjelder ikke lenger når tallet er endret for hånd. */
    fun medGram(g: Double, tekst: String? = null) = g.coerceIn(1.0, 5000.0).let { copy(gram = it, mengde = tekst ?: "${tall(it)} g") }
}

data class Valg(val tekst: String, val varer: List<Vare>)
data class Sporsmal(val tekst: String, val valg: List<Valg>)

data class Maltid(
    val id: String, val tid: Instant, val tittel: String, val varer: List<Vare>,
    /** Litt 0,7 · Vanlig 1 · Mye 1,4. Ganges med alle varene. */
    val faktor: Double = 1.0,
    val sporsmal: Sporsmal? = null,
    /** Det hun svarte på spørsmålet. Varene i svaret telles med i tillegg. */
    val svar: String? = null,
    val endret: Long = 0, val slettet: Boolean = false,
) {
    val alleVarer: List<Vare> get() = varer + (sporsmal?.valg?.firstOrNull { it.tekst == svar }?.varer ?: emptyList())
    fun sum(n: Naering): Double = alleVarer.sumOf { (it.per100[n.nokkel] ?: 0.0) * it.gram / 100 } * faktor
}

/** Navnet på måltidet etter klokka. */
fun maltidNavn(t: Instant): String = t.atZone(Klokke.sone).toLocalTime().let { k ->
    when { k.hour < 4 -> "Kveldsmat"; k < java.time.LocalTime.of(10, 30) -> "Frokost"; k.hour < 15 -> "Lunsj"; k.hour < 20 -> "Middag"; else -> "Kveldsmat" }
}

data class Innstillinger(
    val mal: List<Mal> = listOf(Mal(Naering.PROTEIN), Mal(Naering.FIBER), Mal(Naering.SUKKER)),
    /** Av som standard: da finnes ikke ordet kalorier utenfor denne bryteren. */
    val visKalorier: Boolean = false,
    /** Minutter etter midnatt, null = av. */
    val paminnelse: Int? = null,
    val symptomerPa: Boolean = false,
    val endret: Long = 0,
) {
    /** Næringene som vises, i hennes rekkefølge. Kalorier bare når hun har slått dem på. */
    fun vises(): List<Mal> = if (!visKalorier) mal.filter { it.naering != Naering.KCAL }
        else if (mal.any { it.naering == Naering.KCAL }) mal else listOf(Mal(Naering.KCAL)) + mal
}

data class Data(val maltider: List<Maltid> = emptyList(), val inn: Innstillinger = Innstillinger(), val slettetAlt: Long = 0) {
    fun nyesteStempel(): Long = maxOf(maltider.maxOfOrNull { it.endret } ?: 0L, inn.endret, slettetAlt)
    val logget get() = maltider.filter { !it.slettet }
    fun paDag(d: LocalDate) = logget.filter { it.tid.dato() == d }.sortedByDescending { it.tid }
    fun sum(d: LocalDate, n: Naering) = paDag(d).sumOf { it.sum(n) }
    fun maltid(id: String) = logget.firstOrNull { it.id == id }
    /** Det hun har logget minst to ganger siste 60 dager, oftest først. Nyeste utgave av måltidet brukes. */
    fun ofte(idag: LocalDate, antall: Int = 5): List<Pair<Maltid, Int>> = logget.filter { it.tid.dato() > idag.minusDays(60) && it.tittel.isNotBlank() }
        .groupBy { it.tittel.trim().lowercase() }.values.filter { it.size >= 2 }
        .map { l -> l.maxBy { it.tid } to l.size }.sortedWith(compareByDescending<Pair<Maltid, Int>> { it.second }.thenByDescending { it.first.tid }).take(antall)
}

/** Norsk tall: heltall over 10, ellers høyst én desimal. */
fun tall(x: Double): String = if (x >= 10 || x == Math.floor(x)) "${Math.round(x)}" else String.format(no.sparhell.felles.Norsk, "%.1f", x).removeSuffix(",0")

// ---------- JSON ----------

object Json {
    fun vare(v: Vare): JSONObject = JSONObject().put("navn", v.navn).put("gram", v.gram).put("mengde", v.mengde)
        .put("per100", JSONObject().apply { v.per100.forEach { (k, x) -> put(k, x) } }).put("kilde", v.kilde)
        .put("kilde_id", v.kildeId ?: JSONObject.NULL).put("kilde_navn", v.kildeNavn ?: JSONObject.NULL)
        .put("porsjoner", JSONArray(v.porsjoner.map { JSONObject().put("navn", it.navn).put("gram", it.gram) }))

    fun vare(o: JSONObject): Vare = Vare(
        o.getString("navn"), o.optDouble("gram", 100.0).takeIf { it.isFinite() } ?: 100.0, o.optString("mengde"),
        o.optJSONObject("per100")?.let { p -> p.keys().asSequence().mapNotNull { k -> p.optDouble(k).takeIf { it.isFinite() }?.let { k to it } }.toMap() } ?: emptyMap(),
        o.optString("kilde", "anslag"), o.tekstEllerNull("kilde_id"), o.tekstEllerNull("kilde_navn"),
        liste(o.optJSONArray("porsjoner")) { Porsjon(it.getString("navn"), it.getDouble("gram")) },
    )
    fun varer(a: JSONArray?): List<Vare> = liste(a) { vare(it) }

    private fun sporsmal(s: Sporsmal): JSONObject = JSONObject().put("tekst", s.tekst)
        .put("valg", JSONArray(s.valg.map { JSONObject().put("tekst", it.tekst).put("varer", JSONArray(it.varer.map { v -> vare(v) })) }))
    fun sporsmal(o: JSONObject?): Sporsmal? = o?.let { s ->
        Sporsmal(s.optString("tekst"), liste(s.optJSONArray("valg")) { Valg(it.getString("tekst"), varer(it.optJSONArray("varer"))) }).takeIf { it.valg.size >= 2 }
    }

    fun tilJson(d: Data): JSONObject = JSONObject().apply {
        put("versjon", 1)
        if (d.slettetAlt > 0) put("slettetAlt", d.slettetAlt)
        put("maltider", JSONArray(d.maltider.map { m ->
            JSONObject().put("id", m.id).put("tid", m.tid.toString()).put("tittel", m.tittel).put("varer", JSONArray(m.varer.map { v -> vare(v) }))
                .put("faktor", m.faktor).put("sporsmal", m.sporsmal?.let { sporsmal(it) } ?: JSONObject.NULL).put("svar", m.svar ?: JSONObject.NULL)
                .put("endret", m.endret).put("slettet", m.slettet)
        }))
        put("innstillinger", JSONObject().put("mal", JSONArray(d.inn.mal.map {
            JSONObject().put("naering", it.naering.name).put("tall", it.tall ?: JSONObject.NULL).put("retning", it.retning.name)
        })).put("visKalorier", d.inn.visKalorier).put("paminnelse", d.inn.paminnelse ?: JSONObject.NULL)
            .put("symptomerPa", d.inn.symptomerPa).put("endret", d.inn.endret))
    }

    private fun <T> liste(a: JSONArray?, f: (JSONObject) -> T?): List<T> =
        if (a == null) emptyList() else (0 until a.length()).mapNotNull { i -> runCatching { f(a.getJSONObject(i)) }.getOrNull() }
    private fun JSONObject.tekstEllerNull(k: String) = if (isNull(k)) null else optString(k).takeIf { it.isNotBlank() }

    fun fraJson(o: JSONObject): Data = Data(
        maltider = liste(o.optJSONArray("maltider")) { m ->
            Maltid(m.getString("id"), Instant.parse(m.getString("tid")), m.optString("tittel"), varer(m.optJSONArray("varer")), m.optDouble("faktor", 1.0),
                sporsmal(m.optJSONObject("sporsmal")), m.tekstEllerNull("svar"), m.optLong("endret"), m.optBoolean("slettet"))
        },
        inn = o.optJSONObject("innstillinger")?.let { i ->
            Innstillinger(
                liste(i.optJSONArray("mal")) { x -> Mal(Naering.valueOf(x.getString("naering")), if (x.isNull("tall")) null else x.getDouble("tall"),
                    runCatching { Retning.valueOf(x.optString("retning")) }.getOrNull() ?: Naering.valueOf(x.getString("naering")).standard) },
                i.optBoolean("visKalorier"), if (i.isNull("paminnelse")) null else i.optInt("paminnelse"), i.optBoolean("symptomerPa"), i.optLong("endret"))
        } ?: Innstillinger(),
        slettetAlt = o.optLong("slettetAlt"),
    )
}

/**
 * Sammenslåing mellom telefonen og kontoen (to telefoner): per måltid vinner det som er endret sist. Slettede måltider står igjen
 * som merke uten innhold, så en sletting på én telefon ikke kommer tilbake.
 */
object Flett {
    private fun Data.etter(t: Long): Data = if (t <= 0) this else copy(maltider = maltider.filter { it.endret > t }, inn = if (inn.endret > t) inn else Innstillinger())

    fun flett(a0: Data, b0: Data): Data {
        val t = maxOf(a0.slettetAlt, b0.slettetAlt)
        val a = a0.etter(t); val b = b0.etter(t)
        val m = LinkedHashMap<String, Maltid>()
        (a.maltider + b.maltider).forEach { x -> val f = m[x.id]; if (f == null || x.endret > f.endret) m[x.id] = x }
        return Data(m.values.toList(), if (b.inn.endret > a.inn.endret) b.inn else a.inn, t).also { setSistStempel(it.nyesteStempel()) }
    }
}

/** Dataene på telefonen. Alt lagres med en gang (autolagring) og sendes til kontoen litt etter. */
object Lager {
    val data = MutableStateFlow<Data?>(null)
    private val laas = Any()

    private fun fil(ctx: Context): File = File(ctx.filesDir, "mat-${no.sparhell.felles.Konto.id(ctx) ?: "lokal"}.json")

    /** Sann når fila på telefonen ikke kunne leses (ødelagt): da skal ingenting sendes til kontoen før den er hentet. */
    @Volatile var fraOdelagtFil = false

    fun last(ctx: Context): Data = synchronized(laas) {
        data.value ?: lesFil(ctx).also { data.value = it; setSistStempel(it.nyesteStempel()) }
    }

    /** Leser fila. Er den ødelagt, tas en kopi (.bad) og feilen lagres, i stedet for å bli stille til tom data (gk 21.12.2026). */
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
        val f = konto?.let { File(ctx.filesDir, "mat-$it.json") } ?: fil(ctx); val tmp = File(f.path + ".tmp")
        runCatching {
            tmp.writeText(Json.tilJson(d).toString())
            if (!tmp.renameTo(f)) { f.delete(); check(tmp.renameTo(f)) { "rename" } }
        }.onFailure { e -> no.sparhell.felles.Feillogg.logg(ctx, "Lager.skriv", "Datafila ble ikke lagret: ${e.javaClass.simpleName}") }
    }

    /** Endrer, lagrer på telefonen og planlegger lagring i kontoen. */
    fun endre(ctx: Context, f: (Data) -> Data) {
        // Ingenting endret: da er det heller ikke noe å sende.
        val endret = synchronized(laas) { val g = last(ctx); val n = f(g); if (n == g) false else { skriv(ctx, n); true } }
        if (endret) Sky.planleggPush(ctx)
    }

    /** For synk: slår sammen med det som ligger på telefonen nå, uten å planlegge ny lagring. */
    fun flettInn(ctx: Context, f: (Data) -> Data): Data = synchronized(laas) { f(last(ctx)).also { skriv(ctx, it) } }

    /** For testene: start med disse dataene. */
    fun erstatt(ctx: Context, d: Data) = synchronized(laas) { skriv(ctx, d); fraOdelagtFil = false }

    fun nullstill() = synchronized(laas) { skriveJobb?.cancel(); data.value = null }

    /** Fjerner alt fra telefonen: fila, kopien av en uleselig fil og bildene av maten. */
    fun slettFil(ctx: Context, id: String) = synchronized(laas) {
        skriveJobb?.cancel()
        listOf("", ".bad", ".tmp").forEach { File(ctx.filesDir, "mat-$id.json$it").delete() }
        Bilder.slettAlle(ctx)
    }
}
