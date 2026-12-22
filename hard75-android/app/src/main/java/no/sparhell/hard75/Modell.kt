package no.sparhell.hard75

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.util.Locale
import no.sparhell.felles.Konto
import no.sparhell.felles.Norsk
import no.sparhell.felles.lesTid


/** Hva som skjer når en dag glipper: start på nytt fra dag 1, eller bare fortsett. */
enum class Glipp { START_PA_NYTT, FORTSETT }

/**
 * Reglene hun følger. Alt kan endres i Profil › Regler (Tor 14.12.2026: «3,8 l vann er alt for mye for henne»).
 * Kosthold og alkohol er av/på. Null økter, null sider eller 0 liter betyr at regelen ikke gjelder.
 */
data class Regler(
    val variant: String = "Hard",
    val dager: Int = 75,
    val vannLiter: Double = 2.5,
    val okter: Int = 2,
    val minutter: Int = 45,
    val enUte: Boolean = true,
    val sider: Int = 10,
    val bilde: Boolean = true,
    val kosthold: Boolean = true,
    val alkohol: Boolean = true,
    val glipp: Glipp = Glipp.START_PA_NYTT,
    /** Hvilket kosthold hun følger (fritekst, hennes eget valg). Tom = ikke oppgitt. */
    val kostholdNavn: String = "",
) {
    val vannMl: Int get() = (vannLiter * 1000).toInt()

    companion object {
        val HARD = Regler("Hard", 75, 2.5, 2, 45, true, 10, true, true, true, Glipp.START_PA_NYTT)
        val MEDIUM = Regler("Medium", 75, 2.5, 1, 45, false, 10, true, true, true, Glipp.START_PA_NYTT)
        val SOFT = Regler("Soft", 75, 2.0, 1, 45, false, 5, false, true, false, Glipp.FORTSETT)
        val VARIANTER = listOf(HARD, MEDIUM, SOFT)
    }
}

/** Det hun har krysset av en dag. [bilde] sier bare at et bilde er tatt; selve bildet ligger kun på telefonen. */
data class Dag(
    val kosthold: Boolean = false,
    val ingenAlkohol: Boolean = false,
    val okter: List<Boolean> = emptyList(),
    val vannMl: Int = 0,
    val sider: Int = 0,
    val bilde: Boolean = false,
    /** Boka hun leste (tom = ikke oppgitt). */
    val bok: String = "",
    /** Hva hun trente, per økt (indeks som i [okter]; tom = ikke oppgitt). */
    val trente: List<String> = emptyList(),
) {
    fun trente(i: Int) = trente.getOrElse(i) { "" }
    fun medTrente(i: Int, tekst: String): Dag {
        val l = trente.toMutableList(); while (l.size <= i) l.add(""); l[i] = tekst.trim()
        while (l.isNotEmpty() && l.last().isEmpty()) l.removeAt(l.size - 1)
        return copy(trente = l)
    }
    fun okt(i: Int) = okter.getOrElse(i) { false }
    fun medOkt(i: Int, gjort: Boolean): Dag {
        val l = okter.toMutableList(); while (l.size <= i) l.add(false); l[i] = gjort
        return copy(okter = l)
    }
    val tom: Boolean get() = this == Dag()

    /** En regel er oppfylt for denne dagen. */
    fun kostholdOk(r: Regler) = !r.kosthold || kosthold
    fun alkoholOk(r: Regler) = !r.alkohol || ingenAlkohol
    fun okterOk(r: Regler) = (0 until r.okter).all { okt(it) }
    fun vannOk(r: Regler) = r.vannMl <= 0 || vannMl >= r.vannMl
    fun siderOk(r: Regler) = r.sider <= 0 || sider >= r.sider
    fun bildeOk(r: Regler) = !r.bilde || bilde

    fun fullfort(r: Regler) = kostholdOk(r) && alkoholOk(r) && okterOk(r) && vannOk(r) && siderOk(r) && bildeOk(r)

    /** Antall oppgaver som gjelder, og hvor mange som er gjort (for fremdriften på I dag). */
    fun telling(r: Regler): Pair<Int, Int> {
        val krav = mutableListOf<Boolean>()
        if (r.kosthold) krav += kostholdOk(r)
        if (r.alkohol) krav += alkoholOk(r)
        for (i in 0 until r.okter) krav += okt(i)
        if (r.vannMl > 0) krav += vannOk(r)
        if (r.sider > 0) krav += siderOk(r)
        if (r.bilde) krav += bildeOk(r)
        return krav.count { it } to krav.size
    }
}

/** Status for en dag i Reisen. Glipp vises nøytralt grått, aldri rødt. */
enum class DagStatus { FULLFORT, I_DAG, KOMMENDE, GLIPPET }

data class Data(
    val regler: Regler = Regler.HARD,
    /** Første dag i denne runden. Null = ikke startet. */
    val start: LocalDate? = null,
    val dager: Map<LocalDate, Dag> = emptyMap(),
    /** Datoer hun har angret en ny start for: de teller ikke som glipp igjen. */
    val tilgitt: Set<LocalDate> = emptySet(),
    /** Tidligere starter (når hun har startet på nytt), nyeste sist. */
    val tidligere: List<LocalDate> = emptyList(),
    /** Når hver del sist ble endret (for sammenslåing mellom telefoner): «r», «s», «d:<dato>». */
    val tider: Map<String, String> = emptyMap(),
) {
    fun dag(dato: LocalDate) = dager[dato] ?: Dag()

    /** Dag nummer (1 = startdagen). Null når hun ikke har startet, eller datoen er før start. */
    fun dagNr(dato: LocalDate): Int? {
        val s = start ?: return null
        val n = ChronoUnit.DAYS.between(s, dato).toInt() + 1
        return if (n >= 1) n else null
    }

    fun status(dato: LocalDate, idag: LocalDate): DagStatus = when {
        dato == idag -> if (dag(dato).fullfort(regler)) DagStatus.FULLFORT else DagStatus.I_DAG
        dato.isAfter(idag) -> DagStatus.KOMMENDE
        dag(dato).fullfort(regler) -> DagStatus.FULLFORT
        else -> DagStatus.GLIPPET
    }

    /** Alle dagene i runden, fra start. */
    fun alleDatoer(): List<LocalDate> = start?.let { s -> (0 until regler.dager).map { s.plusDays(it.toLong()) } } ?: emptyList()

    /** Første dag før i dag som ikke er fullført og ikke tilgitt (det som utløser en ny start). */
    fun forsteGlipp(idag: LocalDate): LocalDate? {
        val s = start ?: return null
        var d = s
        while (d.isBefore(idag) && d.isBefore(s.plusDays(regler.dager.toLong()))) {
            if (!dag(d).fullfort(regler) && d !in tilgitt) return d
            d = d.plusDays(1)
        }
        return null
    }

    /** Siste dag i runden er nådd og fullført. */
    fun ferdig(idag: LocalDate): Boolean {
        val s = start ?: return false
        val siste = s.plusDays(regler.dager.toLong() - 1)
        return !idag.isBefore(siste) && dag(siste).fullfort(regler)
    }
}

object Lager {
    private val _data = MutableStateFlow<Data?>(null)
    val data: StateFlow<Data?> = _data

    private fun fil(ctx: Context): File? = Konto.id(ctx)?.let { File(ctx.filesDir, "hard75-$it.json") }

    @Synchronized fun nullstill() { _data.value = null }

    @Synchronized
    fun last(ctx: Context): Data {
        _data.value?.let { return it }
        val f = fil(ctx) ?: return Data()
        val d = if (f.exists()) runCatching { fraJson(JSONObject(f.readText())) }.getOrElse {
            runCatching { f.copyTo(File(ctx.filesDir, f.name + ".bad"), overwrite = true) }
            // Glem hva som sist var likt i kontoen: ellers trodde synken at telefonen var à jour, og la den tomme utgaven over kontoen (22.12.2026).
            Konto.id(ctx)?.let { id -> Sky.glem(ctx, id); Sky.slettGrunn(ctx, id) }
            Data()
        } else Data()
        _data.value = d
        return d
    }

    @Synchronized
    private fun skriv(ctx: Context, d: Data) {
        _data.value = d
        val f = fil(ctx) ?: return
        val tmp = File(ctx.filesDir, f.name + ".tmp")
        tmp.writeText(tilJson(d).toString())
        if (!tmp.renameTo(f)) { tmp.copyTo(f, overwrite = true); tmp.delete() }
    }

    fun flettInn(ctx: Context, ny: (Data) -> Data): Data = synchronized(this) { val d = ny(last(ctx)); skriv(ctx, d); d }

    /** Alle endringer går hit: lagres på telefonen med en gang (autolagring) og sendes til kontoen litt etter. */
    fun endre(ctx: Context, endring: (Data) -> Data) {
        synchronized(this) { val g = last(ctx); skriv(ctx, stemple(g, endring(g))) }
        Sky.planleggPush(ctx)
    }

    fun stemple(g: Data, n: Data): Data {
        val naa = java.time.Instant.now().toString()
        val t = n.tider.toMutableMap()
        if (g.regler != n.regler) t["r"] = naa
        if (g.start != n.start || g.tilgitt != n.tilgitt || g.tidligere != n.tidligere) t["s"] = naa
        (g.dager.keys + n.dager.keys).forEach { if (g.dager[it] != n.dager[it]) t["d:$it"] = naa }
        return n.copy(tider = t)
    }

    fun erstatt(ctx: Context, d: Data) = skriv(ctx, d)

    fun settDag(ctx: Context, dato: LocalDate, endring: (Dag) -> Dag) = endre(ctx) { d ->
        val ny = endring(d.dag(dato))
        d.copy(dager = if (ny.tom) d.dager - dato else d.dager + (dato to ny))
    }

    /** Strengere regler gjelder fra nå: dager hun alt har fullført, teller ikke som glipp (ellers startet runden på nytt fra dag 1). */
    fun settRegler(ctx: Context, r: Regler) = endre(ctx) { d ->
        val idag = Klokke.idag()
        val gjort = d.alleDatoer().filter { it.isBefore(idag) && d.dag(it).fullfort(d.regler) && !d.dag(it).fullfort(r) } +
            // Går hun fra «Bare fortsett» til «Start på nytt», gjelder det fra nå: dager som alt er passert, starter ikke runden på nytt.
            (if (d.regler.glipp == Glipp.FORTSETT && r.glipp == Glipp.START_PA_NYTT) d.alleDatoer().filter { it.isBefore(idag) && !d.dag(it).fullfort(r) } else emptyList())
        d.copy(regler = r, tilgitt = d.tilgitt + gjort)
    }

    fun start(ctx: Context, dato: LocalDate) = endre(ctx) { d ->
        d.copy(start = dato, tilgitt = emptySet(), tidligere = d.start?.let { d.tidligere + it } ?: d.tidligere)
    }

    fun tilJson(d: Data): JSONObject = JSONObject().apply {
        val r = d.regler
        put("regler", JSONObject().put("variant", r.variant).put("dager", r.dager).put("vannLiter", r.vannLiter).put("okter", r.okter)
            .put("minutter", r.minutter).put("enUte", r.enUte).put("sider", r.sider).put("bilde", r.bilde).put("kosthold", r.kosthold)
            .put("alkohol", r.alkohol).put("glipp", r.glipp.name).put("kostholdNavn", r.kostholdNavn))
        d.start?.let { put("start", it.toString()) }
        put("dager", JSONObject().apply {
            d.dager.forEach { (dato, g) ->
                put(dato.toString(), JSONObject().put("kosthold", g.kosthold).put("ingenAlkohol", g.ingenAlkohol)
                    .put("okter", JSONArray(g.okter)).put("vannMl", g.vannMl).put("sider", g.sider).put("bilde", g.bilde)
                    .put("bok", g.bok).put("trente", JSONArray(g.trente)))
            }
        })
        put("tilgitt", JSONArray(d.tilgitt.map { it.toString() }))
        put("tidligere", JSONArray(d.tidligere.map { it.toString() }))
        put("tider", JSONObject(d.tider))
    }

    fun fraJson(o: JSONObject): Data {
        val r = o.optJSONObject("regler")
        val regler = if (r == null) Regler.HARD else Regler(
            variant = r.optString("variant", "Hard"), dager = r.optInt("dager", 75), vannLiter = snapVann(r.optDouble("vannLiter", 2.5)),
            okter = r.optInt("okter", 2), minutter = r.optInt("minutter", 45), enUte = r.optBoolean("enUte", true),
            sider = r.optInt("sider", 10), bilde = r.optBoolean("bilde", true), kosthold = r.optBoolean("kosthold", true),
            alkohol = r.optBoolean("alkohol", true), kostholdNavn = r.optString("kostholdNavn", ""),
            glipp = runCatching { Glipp.valueOf(r.optString("glipp")) }.getOrDefault(Glipp.START_PA_NYTT),
        )
        val dager = mutableMapOf<LocalDate, Dag>()
        o.optJSONObject("dager")?.let { dj ->
            dj.keys().forEach { k ->
                val g = dj.getJSONObject(k)
                val a = g.optJSONArray("okter") ?: JSONArray()
                runCatching { LocalDate.parse(k) }.getOrNull()?.let { dato ->
                    dager[dato] = Dag(g.optBoolean("kosthold"), g.optBoolean("ingenAlkohol"), (0 until a.length()).map { a.optBoolean(it) },
                        g.optInt("vannMl"), g.optInt("sider"), g.optBoolean("bilde"),
                        g.optString("bok", ""), g.optJSONArray("trente")?.let { t -> (0 until t.length()).map { t.optString(it, "") } } ?: emptyList())
                }
            }
        }
        fun datoer(navn: String) = o.optJSONArray(navn)?.let { a -> (0 until a.length()).mapNotNull { runCatching { LocalDate.parse(a.getString(it)) }.getOrNull() } } ?: emptyList()
        val tider = mutableMapOf<String, String>()
        o.optJSONObject("tider")?.let { t -> t.keys().forEach { tider[it] = t.getString(it) } }
        return Data(
            regler = regler,
            start = o.optString("start").takeIf { it.isNotBlank() }?.let { runCatching { LocalDate.parse(it) }.getOrNull() },
            dager = dager, tilgitt = datoer("tilgitt").toSet(), tidligere = datoer("tidligere"), tider = tider,
        )
    }
}

/** Slår sammen denne telefonen og kontoen mot sist felles versjon: per del (regler, start, hver dag), nyeste endring vinner. */
object Flett {
    private fun nyere(a: String?, b: String?): Boolean {
        if (a == null) return false
        if (b == null) return true
        val x = lesTid(a); val y = lesTid(b)
        return if (x != null && y != null) x.isAfter(y) else a > b
    }

    private fun <T> velg(grunn: T?, lokal: T?, fjern: T?, tl: String?, tf: String?): T? = when {
        lokal == fjern -> lokal
        lokal == grunn -> fjern
        fjern == grunn -> lokal
        nyere(tf, tl) -> fjern
        else -> lokal
    }

    /**
     * Samme dag endret på begge telefonene (eller her mens vannet kom fra Vaner): slås sammen felt for felt, så et kryss på den ene
     * ikke forsvinner fordi den andre la til vann (22.12.2026). Er samme felt endret begge steder, vinner den nyeste.
     */
    private fun flettDag(grunn: Dag?, lokal: Dag?, fjern: Dag?, tl: String?, tf: String?): Dag? {
        if (lokal == fjern || lokal == grunn || fjern == grunn) return velg(grunn, lokal, fjern, tl, tf)
        val g = grunn ?: Dag(); val l = lokal ?: Dag(); val f = fjern ?: Dag()
        @Suppress("UNCHECKED_CAST")
        fun <T> v(a: T, b: T, c: T): T = velg(a, b, c, tl, tf) as T
        val okter = (0 until maxOf(l.okter.size, f.okter.size)).map { v(g.okt(it), l.okt(it), f.okt(it)) }
        val trente = (0 until maxOf(l.trente.size, f.trente.size)).map { v(g.trente(it), l.trente(it), f.trente(it)) }.dropLastWhile { it.isEmpty() }
        return Dag(
            kosthold = v(g.kosthold, l.kosthold, f.kosthold), ingenAlkohol = v(g.ingenAlkohol, l.ingenAlkohol, f.ingenAlkohol),
            okter = okter, vannMl = v(g.vannMl, l.vannMl, f.vannMl), sider = v(g.sider, l.sider, f.sider),
            bilde = v(g.bilde, l.bilde, f.bilde), bok = v(g.bok, l.bok, f.bok), trente = trente,
        ).takeUnless { it.tom }
    }

    private data class Start(val start: LocalDate?, val tilgitt: Set<LocalDate>, val tidligere: List<LocalDate>)
    private fun Data.st() = Start(start, tilgitt, tidligere)

    fun flett(grunn: Data, lokal: Data, fjern: Data): Data {
        val tl = lokal.tider; val tf = fjern.tider
        val regler = velg(grunn.regler, lokal.regler, fjern.regler, tl["r"], tf["r"]) ?: lokal.regler
        val st = velg(grunn.st(), lokal.st(), fjern.st(), tl["s"], tf["s"]) ?: lokal.st()
        val dager = mutableMapOf<LocalDate, Dag>()
        for (dato in (lokal.dager.keys + fjern.dager.keys + grunn.dager.keys)) {
            flettDag(grunn.dager[dato], lokal.dager[dato], fjern.dager[dato], tl["d:$dato"], tf["d:$dato"])?.let { dager[dato] = it }
        }
        val tider = (tl.keys + tf.keys).associateWith { k -> listOfNotNull(tl[k], tf[k]).maxWithOrNull { x, y -> if (nyere(x, y)) 1 else if (nyere(y, x)) -1 else 0 }!! }
        return Data(regler, st.start, dager, st.tilgitt, st.tidligere, tider)
    }
}

/** Tall som «2,5» uten unødvendige desimaler. */
/** Ett glass vann er 2,5 dl (Elisabeth 15.12.2026); målet er 10 glass = 2,5 l. */
const val GLASS_ML = 250

/** Vannmålet går i hele glass-trinn à 0,25 l. Gammel standard 3,8 l blir 2,5 l, og 2,55 l blir 2,5 l. */
fun snapVann(l: Double): Double = if (Math.abs(l - 3.8) < 0.001) 2.5 else Math.round(l * 4) / 4.0

/** Antall glass av en mengde i ml, f.eks. «4», «2,5». */
fun glassTall(ml: Int): String {
    val g = ml / GLASS_ML.toDouble()
    return if (g == Math.floor(g)) g.toInt().toString() else String.format(Norsk, "%.1f", g).trimEnd('0').trimEnd(',')
}

fun literTekst(l: Double): String {
    val s = if (l == Math.floor(l)) l.toInt().toString() else String.format(Norsk, "%.2f", l).trimEnd('0').trimEnd(',')
    return "$s l"
}

/** Statistikk over loggen (bøker og treningstyper), regnet fra dagene i denne runden. */
data class Logg(
    val bøker: List<Pair<LocalDate, String>>,
    val leseDager: Int,
    val treningstyper: List<Pair<String, Int>>,
    val siste: List<Pair<LocalDate, String>>,
)

/** Navn sammenlignes uten store/små bokstaver og ekstra mellomrom, så «Løping» og «løping » telles som én. */
fun normNavn(s: String) = s.trim().replace(Regex("\\s+"), " ")

fun Data.logg(): Logg {
    val dager = dager.toSortedMap()
    val bøker = dager.filter { it.value.bok.isNotBlank() }.map { it.key to it.value.bok }
    val leseDager = dager.count { it.value.sider > 0 || it.value.bok.isNotBlank() }
    val typer = linkedMapOf<String, Pair<String, Int>>()
    dager.values.forEach { d -> d.trente.map { normNavn(it) }.filter { it.isNotEmpty() }.forEach { n ->
        val k = n.lowercase(Norsk); typer[k] = (typer[k]?.first ?: n) to ((typer[k]?.second ?: 0) + 1)
    } }
    val siste = dager.entries.reversed().mapNotNull { (dato, d) ->
        val deler = buildList { if (d.bok.isNotBlank()) add("leste ${d.bok}"); d.trente.filter { it.isNotBlank() }.forEach { add("trente $it") } }
        if (deler.isEmpty()) null else dato to deler.joinToString(", ")
    }.take(7)
    return Logg(bøker, leseDager, typer.values.sortedByDescending { it.second }, siste)
}

/** Tidligere svar (nyeste først, uten gjentakelser) som forslag mens hun skriver. */
fun Data.forslag(trening: Boolean, skrevet: String): List<String> {
    val alle = dager.toSortedMap().entries.reversed().flatMap { (_, d) -> if (trening) d.trente else listOf(d.bok) }
        .map { normNavn(it) }.filter { it.isNotEmpty() }.distinctBy { it.lowercase(Norsk) }
    val q = skrevet.trim().lowercase(Norsk)
    return alle.filter { q.isEmpty() || (it.lowercase(Norsk).contains(q) && it.lowercase(Norsk) != q) }.take(5)
}
