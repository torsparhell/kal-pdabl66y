package no.sparhell.vaner

import no.sparhell.felles.*
import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalTime
import java.time.temporal.TemporalAdjusters
import java.util.UUID

enum class Tid(val tekst: String) { MORGEN("Morgen"), DAG("Dag"), KVELD("Kveld"), NAAR("Når som helst") }

enum class Frekvens { HVER_DAG, DAGER, PER_UKE }

/** Kryss = krysses av én gang. Tell = telles opp til et antall (f.eks. 8 glass). */
enum class Type { KRYSS, TELL }

data class Vane(
    val id: String = UUID.randomUUID().toString(),
    val navn: String,
    val ikon: String = "spa",
    val farge: Int = 0,
    val tid: Tid = Tid.NAAR,
    val frekvens: Frekvens = Frekvens.HVER_DAG,
    val dager: Set<DayOfWeek> = DayOfWeek.entries.toSet(),
    val perUke: Int = 3,
    val type: Type = Type.KRYSS,
    val maal: Int = 1,
    val enhet: String = "",
    val maalTekst: String = "",
    val paminnelse: LocalTime? = null,
    val hvorfor: String = "",
    val opprettet: LocalDate = LocalDate.now(),
    val rekkefolge: Int = 0,
    /** Hvor mange minutter vanen tar (0 = ikke oppgitt). Rutiner summerer dette. */
    val minutter: Int = 0,
) {
    val antallMaal: Int get() = if (type == Type.TELL) maal.coerceAtLeast(1) else 1

    /** Teller-vane uten mål (maal = 0): bare for å spore hvor ofte hun gjør noe, f.eks. kopper kaffe. Blir aldri «ferdig». */
    val utenMaal: Boolean get() = type == Type.TELL && maal <= 0
}

/** «2,5» / «3» – ett desimal med komma, uten «,0». */
fun desimalTekst(f: Float): String {
    val t = String.format(java.util.Locale.forLanguageTag("nb-NO"), "%.1f", f)
    return if (t.endsWith(",0")) t.dropLast(2) else t
}

/** «45 min», «1 t» eller «1 t 15 min». */
fun varighetTekst(min: Int): String = when {
    min < 60 -> "$min min"
    min % 60 == 0 -> "${min / 60} t"
    else -> "${min / 60} t ${min % 60} min"
}

/** Summen av minuttene til vanene; 0 når ingen har oppgitt tid. */
fun List<Vane>.sumMinutter(): Int = sumOf { it.minutter.coerceAtLeast(0) }

/**
 * Tekst bak rutinenavnet på I dag: gjenstående tid (« · 32 min igjen»), « · Ferdig» når alt er gjort eller hoppet over,
 * og ingenting når ingen vaner i rutinen har varighet.
 */
fun igjenTekst(totalMinutter: Int, gjenstaaende: List<Vane>): String = when {
    totalMinutter <= 0 -> ""
    gjenstaaende.isEmpty() -> " · Ferdig"
    gjenstaaende.sumMinutter() > 0 -> " · ${varighetTekst(gjenstaaende.sumMinutter())} igjen"
    else -> ""
}

/** Merke bak vanenavnet: flamme ved rekke over 5, stjerne ved rekke over 14. Tomt ellers. */
fun rekkeMerke(rekke: Int): String = when {
    rekke > 14 -> "⭐"
    rekke > 5 -> "🔥"
    else -> ""
}

/** Én vane i rapporten for en periode. */
data class VaneRapport(val vane: Vane, val gjortDager: Int, val andel: Float?, val besteRekke: Int, val rekke: Int)

/** Rapport for en uke, måned eller et år. */
data class Rapport(val fullPott: Int, val dager: Int, val vaner: List<VaneRapport>) {
    /** Vaner som er gjort på under halvparten av det de skulle. Svakest først. */
    val forsomte: List<VaneRapport> get() = vaner.filter { (it.andel ?: 1f) < 0.5f }.sortedBy { it.andel ?: 1f }
}

/** Rutine: en samling vaner som gjøres samlet på et fast klokkeslett (f.eks. Morgenrutine kl. 07:00). */
data class Rutine(
    val id: String = UUID.randomUUID().toString(),
    val navn: String,
    val tid: LocalTime = LocalTime.of(7, 0),
    val vaner: List<String> = emptyList(),
    val paminnelse: Boolean = true,
)

/** Oppgave (to-do) med estimert og faktisk tid. Viktighet: 0 = lav, 1 = vanlig, 2 = høy. */
data class Oppgave(
    val id: String = UUID.randomUUID().toString(),
    val tittel: String,
    val estimat: Int = 0,
    val viktighet: Int = 1,
    val frist: LocalDate? = null,
    val planlagt: LocalDate? = null,
    val gjort: Boolean = false,
    /** Hvor lang tid den faktisk tok (minutter). Null = ikke oppgitt. */
    val faktisk: Int? = null,
    val opprettet: LocalDate = LocalDate.now(),
    /** Underoppgaver (trinn) hun har brutt oppgaven ned i. */
    val delsteg: List<Delsteg> = emptyList(),
    /** Antall underoppgaver som må gjøres før poengene for dem (1 per underoppgave) utbetales, 3 eller 5 f.eks. 0 = ingen poeng for underoppgaver. */
    val delPoeng: Int = 0,
) {
    val delGjort: Int get() = delsteg.count { it.gjort }
}

/** Ett trinn i en oppgave. */
data class Delsteg(val id: String = UUID.randomUUID().toString(), val tittel: String, val gjort: Boolean = false)

/** Dagens fem blokker i Min dag. */
enum class Blokk(val tekst: String, val tidsrom: String) {
    MORGEN("Morgen", "frem til 09:00"),
    FORMIDDAG("Formiddag", "09–12"),
    ETTERMIDDAG("Ettermiddag", "12–16"),
    KVELD("Kveld", "16–20"),
    NATT("Natt", "20 og utover"),
}

fun blokkFra(t: LocalTime): Blokk = when {
    t.hour < 9 -> Blokk.MORGEN
    t.hour < 12 -> Blokk.FORMIDDAG
    t.hour < 16 -> Blokk.ETTERMIDDAG
    t.hour < 20 -> Blokk.KVELD
    else -> Blokk.NATT
}

private fun ord(t: String): Set<String> =
    t.lowercase(Norsk).split(Regex("[^\\p{L}\\p{N}]+")).filter { it.length >= 3 }.toSet()

/** Enkel likhet mellom to titler (0–1): andel felles ord. Like titler gir 1. */
fun titteLikhet(a: String, b: String): Float {
    if (a.trim().equals(b.trim(), ignoreCase = true) && a.isNotBlank()) return 1f
    val x = ord(a); val y = ord(b)
    if (x.isEmpty() || y.isEmpty()) return 0f
    return x.intersect(y).size.toFloat() / x.union(y).size
}

/** Forslag til estimat (minutter) ut fra faktisk tid på avkryssede oppgaver med lignende tittel, og hvor mange det bygger på. */
fun foreslaaEstimat(oppgaver: List<Oppgave>, tittel: String, unntatt: String? = null): Pair<Int, Int>? {
    if (tittel.isBlank()) return null
    val like = oppgaver.filter { it.gjort && (it.faktisk ?: 0) > 0 && it.id != unntatt && titteLikhet(tittel, it.tittel) >= 0.5f }
    if (like.isEmpty()) return null
    return Pair(Math.round(like.sumOf { it.faktisk!! }.toDouble() / like.size).toInt(), like.size)
}

/** Verdier per dag: tall ≥ 0 = antall gjort, HOPPET = hoppet over. */
const val HOPPET = -1

data class Data(
    val vaner: List<Vane> = emptyList(),
    val logg: Map<String, Map<LocalDate, Int>> = emptyMap(),
    val rutiner: List<Rutine> = emptyList(),
    /** Når hver vane («v:<id>»), rutine («r:<id>») og dag («l:<id>:<dato>») sist ble endret på en av telefonene.
     *  Brukes når to telefoner har endret det samme: den nyeste endringen vinner. */
    val tider: Map<String, String> = emptyMap(),
    val oppgaver: List<Oppgave> = emptyList(),
    /** Hvilken blokk i Min dag et element er flyttet til en gitt dag: «<dato>:v:<vaneId>» / «<dato>:o:<oppgaveId>» → blokk. */
    val plassering: Map<String, Blokk> = emptyMap(),
    /** Poeng hun har tjent (se Poeng.kt). Nøkkel: «v:<vane>:<dato>», «o:<oppgave>», «r:<rutine>:<dato>». */
    val poeng: Map<String, Poeng> = emptyMap(),
    /** Belønningene hun selv har laget, med pris. */
    val belonninger: List<Belonning> = emptyList(),
    /** Belønninger hun har brukt. */
    val brukt: List<Bruk> = emptyList(),
    /** Målene hun selv har laget (se Maal.kt). */
    val maal: List<Maal> = emptyList(),
    /** Mål per dag: «<dato>:<målId>» → [MAAL_VALGT] (ligger på toppen den dagen) og/eller [MAAL_GJORT] (krysset av). */
    val maalDag: Map<String, Int> = emptyMap(),
) {
    /** Daglige poeng igjen i dag: tjent i dag minus brukt i dag. Nullstilles av seg selv hver dag. */
    fun dagPoeng(idag: LocalDate): Int =
        (poeng.values.filter { it.dato == idag }.sumOf { it.p } - brukt.filter { it.type == PoengType.DAG && it.dato == idag }.sumOf { it.pris }).coerceAtLeast(0)

    /** Langtidspoeng: alt hun har tjent, minus det hun har brukt. Kan bli negativ (poenggjeld, maks [MAKS_GJELD]);
     *  nye poeng nedbetaler gjelden av seg selv fordi saldoen er summen. */
    fun langPoeng(): Int =
        poeng.values.sumOf { it.p } - brukt.filter { it.type == PoengType.LANG }.sumOf { it.pris }

    /** Kan belønningen brukes nå? Daglige poeng må dekke prisen. Langtidspoeng kan brukes på forhånd, men saldoen kan aldri havne under −[MAKS_GJELD]. */
    fun kanBruke(b: Belonning, idag: LocalDate): Boolean =
        if (b.type == PoengType.LANG) langPoeng() - b.pris >= -MAKS_GJELD else dagPoeng(idag) >= b.pris

    fun saldo(type: PoengType, idag: LocalDate): Int = if (type == PoengType.DAG) dagPoeng(idag) else langPoeng()


    /** Blokken en rutine står i på en dag: den hun har flyttet den til, ellers ut fra klokkeslettet på rutinen. */
    fun blokkRutine(r: Rutine, dato: LocalDate): Blokk = plassering["$dato:r:${r.id}"] ?: blokkFra(r.tid)

    /** Blokken en vane står i på en dag. Vaner i en rutine følger rutinen. Ellers: den hun har flyttet den til,
     *  klokkeslettet på påminnelsen, og til slutt tiden på dagen hun har valgt (morgen/dag/kveld). */
    fun blokkVane(v: Vane, dato: LocalDate): Blokk = rutineFor(v.id)?.let { blokkRutine(it, dato) }
        ?: plassering["$dato:v:${v.id}"]
        ?: v.paminnelse?.let { blokkFra(it) }
        ?: when (v.tid) {
            Tid.MORGEN -> Blokk.MORGEN
            Tid.KVELD -> Blokk.KVELD
            else -> Blokk.FORMIDDAG
        }

    fun blokkOppgave(o: Oppgave, dato: LocalDate): Blokk = plassering["$dato:o:${o.id}"] ?: Blokk.FORMIDDAG

    /** Blokken hun selv har lagt oppgaven i den dagen, eller null. Oppgaver uten blokk står øverst i Min dag
     *  («Å gjøre i dag») til hun flytter dem (Elisabeth 12.12.2026). */
    fun plassertOppgave(o: Oppgave, dato: LocalDate): Blokk? = plassering["$dato:o:${o.id}"]

    /** Oppgavene som er planlagt en dag. */
    fun oppgaverPaa(dato: LocalDate): List<Oppgave> = oppgaver.filter { it.planlagt == dato }

    /** Rutinene sortert etter klokkeslett. */
    val rutinerSortert: List<Rutine> get() = rutiner.sortedBy { it.tid }

    /** Rutinen en vane er med i (en vane kan bare være med i én rutine). */
    fun rutineFor(vaneId: String): Rutine? = rutinerSortert.firstOrNull { vaneId in it.vaner }

    /** Vanene i en rutine, i den rekkefølgen de ble lagt til, uten slettede vaner. */
    fun vanerI(r: Rutine): List<Vane> = r.vaner.mapNotNull { id -> vaner.firstOrNull { it.id == id } }

    fun verdi(id: String, dato: LocalDate): Int = logg[id]?.get(dato) ?: 0
    fun gjort(v: Vane, dato: LocalDate): Boolean = !v.utenMaal && verdi(v.id, dato) >= v.antallMaal

    /** Antall registrert en dag (0 hvis ingenting eller hoppet over). */
    fun antall(v: Vane, dato: LocalDate): Int = verdi(v.id, dato).coerceAtLeast(0)

    /** Telles denne vanen med i «x av y»? Ikke hoppet over, og ikke teller-vaner uten mål (de er aldri ferdige). */
    fun telles(v: Vane, dato: LocalDate): Boolean = !hoppet(v, dato) && !v.utenMaal

    /** Sum av antall i en periode (til og med i dag). */
    fun sumAntall(v: Vane, fra: LocalDate, til: LocalDate): Int =
        (logg[v.id] ?: emptyMap()).filter { (dato, n) -> n > 0 && !dato.isBefore(fra) && !dato.isAfter(til) }.values.sum()

    /** Snitt antall per dag i en periode: fra første dag vanen fantes til og med i dag (eller periodens slutt). Null uten dager. */
    fun snittPerDag(v: Vane, fra: LocalDate, til: LocalDate, idag: LocalDate): Float? {
        val start = maxOf(fra, v.opprettet)
        val slutt = minOf(til, idag)
        if (slutt.isBefore(start)) return null
        val dager = java.time.temporal.ChronoUnit.DAYS.between(start, slutt) + 1
        return sumAntall(v, start, slutt).toFloat() / dager
    }
    fun hoppet(v: Vane, dato: LocalDate): Boolean = verdi(v.id, dato) == HOPPET

    fun ukeStart(dato: LocalDate): LocalDate = dato.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

    fun gjortIUka(v: Vane, dato: LocalDate): Int {
        val start = ukeStart(dato)
        return (0..6).count { gjort(v, start.plusDays(it.toLong())) }
    }

    /** Skal vanen vises og telles denne dagen? */
    fun forfaller(v: Vane, dato: LocalDate): Boolean {
        if (dato.isBefore(v.opprettet)) return false
        return when (v.frekvens) {
            Frekvens.HVER_DAG -> true
            Frekvens.DAGER -> dato.dayOfWeek in v.dager
            // «X ganger i uka»: vises hver dag. Den teller med en dag når den er gjort,
            // eller så lenge ukemålet ikke er nådd.
            Frekvens.PER_UKE -> gjort(v, dato) || gjortIUka(v, dato) < v.perUke
        }
    }

    fun dagensVaner(dato: LocalDate): List<Vane> = vaner.filter { forfaller(it, dato) || gjort(it, dato) }

    /** Andel (0–1) av vanene som ble gjort en dag, eller null hvis ingen forfalt. */
    fun andel(dato: LocalDate): Float? {
        val liste = dagensVaner(dato).filter { telles(it, dato) }
        if (liste.isEmpty()) return null
        return liste.count { gjort(it, dato) }.toFloat() / liste.size
    }

    /** Rekke: dager på rad (eller uker på rad for «X ganger i uka»). Hoppet over bryter ikke rekka. */
    fun rekke(v: Vane, idag: LocalDate = LocalDate.now()): Int {
        if (v.frekvens == Frekvens.PER_UKE) {
            var uke = ukeStart(idag)
            var n = 0
            if (gjortIUka(v, uke) < v.perUke) uke = uke.minusWeeks(1)
            while (!uke.isBefore(ukeStart(v.opprettet)) && gjortIUka(v, uke) >= v.perUke) { n++; uke = uke.minusWeeks(1) }
            return n
        }
        var d = if (gjort(v, idag)) idag else idag.minusDays(1)
        var n = 0
        while (!d.isBefore(v.opprettet)) {
            val skal = v.frekvens == Frekvens.HVER_DAG || d.dayOfWeek in v.dager
            if (skal) {
                if (gjort(v, d)) n++ else if (!hoppet(v, d)) break
            }
            d = d.minusDays(1)
        }
        return n
    }

    fun besteRekke(v: Vane, idag: LocalDate = LocalDate.now()): Int {
        if (v.frekvens == Frekvens.PER_UKE) {
            var uke = ukeStart(v.opprettet); var n = 0; var best = 0
            while (!uke.isAfter(idag)) {
                if (gjortIUka(v, uke) >= v.perUke) { n++; best = maxOf(best, n) } else if (uke != ukeStart(idag)) n = 0
                uke = uke.plusWeeks(1)
            }
            return best
        }
        var d = v.opprettet; var n = 0; var best = 0
        while (!d.isAfter(idag)) {
            val skal = v.frekvens == Frekvens.HVER_DAG || d.dayOfWeek in v.dager
            if (skal) {
                if (gjort(v, d)) { n++; best = maxOf(best, n) } else if (!hoppet(v, d) && d != idag) n = 0
            }
            d = d.plusDays(1)
        }
        return best
    }

    /** Andel gjort i en periode, av dagene vanen skulle gjøres (uten hoppet over). */
    fun andelPeriode(v: Vane, fra: LocalDate, til: LocalDate): Float? {
        var skal = 0; var gjorte = 0
        var d = maxOf(fra, v.opprettet)
        val slutt = minOf(til, LocalDate.now())
        while (!d.isAfter(slutt)) {
            val forfalt = when (v.frekvens) {
                Frekvens.HVER_DAG -> true
                Frekvens.DAGER -> d.dayOfWeek in v.dager
                Frekvens.PER_UKE -> false
            }
            if (forfalt && !hoppet(v, d)) { skal++; if (gjort(v, d)) gjorte++ }
            d = d.plusDays(1)
        }
        if (v.frekvens == Frekvens.PER_UKE) {
            // Uker: mål = perUke per uke i perioden.
            var uke = ukeStart(maxOf(fra, v.opprettet)); var maal = 0; var oppnadd = 0
            while (!uke.isAfter(slutt)) {
                maal += v.perUke; oppnadd += minOf(v.perUke, gjortIUka(v, uke)); uke = uke.plusWeeks(1)
            }
            return if (maal == 0) null else oppnadd.toFloat() / maal
        }
        return if (skal == 0) null else gjorte.toFloat() / skal
    }

    /** Rapport for perioden fra–til (til og med i dag): dager med full pott, dager per vane, lengste rekke. Teller-vaner uten mål er ikke med. */
    fun rapport(fra: LocalDate, til: LocalDate, idag: LocalDate): Rapport {
        val slutt = minOf(til, idag)
        var dager = 0; var full = 0
        var dag = fra
        while (!dag.isAfter(slutt)) {
            val a = andel(dag)
            if (a != null) { dager++; if (a >= 1f) full++ }
            dag = dag.plusDays(1)
        }
        val liste = vaner.filterNot { it.utenMaal }.map { v ->
            val gjorte = generateSequence(maxOf(fra, v.opprettet)) { it.plusDays(1) }.takeWhile { !it.isAfter(slutt) }.count { gjort(v, it) }
            VaneRapport(v, gjorte, andelPeriode(v, fra, til), besteRekke(v, idag), rekke(v, idag))
        }
        return Rapport(full, dager, liste)
    }

    fun totaltGjort(): Int = vaner.filterNot { it.utenMaal }.sumOf { v -> logg[v.id]?.count { (_, n) -> n >= v.antallMaal } ?: 0 }
}

/** Lagrer alt i én JSON-fil i appens private mappe. Brukes av både appen og varslene. */
object Lager {
    private val _data = MutableStateFlow<Data?>(null)
    val data: StateFlow<Data?> = _data

    /** Én fil per konto. Uten innlogging finnes ingen vaner på telefonen. */
    private fun fil(ctx: Context): File? = Konto.id(ctx)?.let { File(ctx.filesDir, "vaner-$it.json") }

    @Synchronized
    fun nullstill() { _data.value = null }

    /** Vaner laget før kontoer fantes (vaner.json) flyttes til kontoen første gang hun logger inn. */
    @Synchronized
    fun flyttGammelFil(ctx: Context, id: String) {
        val gammel = File(ctx.filesDir, "vaner.json")
        val ny = File(ctx.filesDir, "vaner-$id.json")
        if (gammel.exists() && !ny.exists()) gammel.renameTo(ny) else if (gammel.exists()) gammel.delete()
    }

    @Synchronized
    fun last(ctx: Context): Data {
        _data.value?.let { return it }
        val f = fil(ctx) ?: return Data()
        val d = if (f.exists()) runCatching { fraJson(JSONObject(f.readText())) }.getOrElse {
            // Kan ikke fila leses i det hele tatt, tas en kopi før noe skrives over den, så ingenting er borte for godt.
            runCatching { f.copyTo(File(ctx.filesDir, f.name + ".bad"), overwrite = true) }
            // Glem hva som sist var likt i kontoen: ellers trodde synken at telefonen var à jour, og la den tomme utgaven over kontoen (22.12.2026).
            Konto.id(ctx)?.let { id -> Sky.glem(ctx, id); Sky.slettGrunn(ctx, id) }
            Data()
        } else Data()
        val d2 = PoengRegler.etterbetal(d, LocalDate.now())
        _data.value = d2
        return d2
    }

    @Synchronized
    private fun skriv(ctx: Context, d: Data) {
        _data.value = d
        val f = fil(ctx) ?: return
        val tmp = File(ctx.filesDir, f.name + ".tmp")
        tmp.writeText(tilJson(d).toString())
        if (!tmp.renameTo(f)) { tmp.copyTo(f, overwrite = true); tmp.delete() }
    }

    /** Regner ut ny tilstand fra det som ligger på telefonen akkurat nå, og lagrer den (uten å sende den til kontoen). */
    fun flettInn(ctx: Context, ny: (Data) -> Data): Data = synchronized(this) {
        val d = ny(last(ctx)); skriv(ctx, d); d
    }

    fun endre(ctx: Context, endring: (Data) -> Data) {
        synchronized(this) { val gammel = last(ctx); skriv(ctx, stemple(gammel, PoengRegler.etterbetal(endring(gammel), LocalDate.now()))) }
        Sky.planleggPush(ctx)
    }

    /** Setter tidspunkt på det som er endret (også slettet), så sammenslåing mellom telefoner vet hva som er nyest. */
    fun stemple(gammel: Data, ny: Data): Data {
        val naa = java.time.Instant.now().toString()
        val t = ny.tider.toMutableMap()
        val gv = gammel.vaner.associateBy { it.id }; val nv = ny.vaner.associateBy { it.id }
        (gv.keys + nv.keys).forEach { if (gv[it] != nv[it]) t["v:$it"] = naa }
        val gr = gammel.rutiner.associateBy { it.id }; val nr = ny.rutiner.associateBy { it.id }
        (gr.keys + nr.keys).forEach { if (gr[it] != nr[it]) t["r:$it"] = naa }
        val go = gammel.oppgaver.associateBy { it.id }; val no = ny.oppgaver.associateBy { it.id }
        (go.keys + no.keys).forEach { if (go[it] != no[it]) t["o:$it"] = naa }
        (gammel.plassering.keys + ny.plassering.keys).forEach { if (gammel.plassering[it] != ny.plassering[it]) t["p:$it"] = naa }
        (gammel.poeng.keys + ny.poeng.keys).forEach { if (gammel.poeng[it] != ny.poeng[it]) t["q:$it"] = naa }
        val gg = gammel.belonninger.associateBy { it.id }; val ng = ny.belonninger.associateBy { it.id }
        (gg.keys + ng.keys).forEach { if (gg[it] != ng[it]) t["g:$it"] = naa }
        val gb = gammel.brukt.associateBy { it.id }; val nb = ny.brukt.associateBy { it.id }
        (gb.keys + nb.keys).forEach { if (gb[it] != nb[it]) t["b:$it"] = naa }
        val gm = gammel.maal.associateBy { it.id }; val nm = ny.maal.associateBy { it.id }
        (gm.keys + nm.keys).forEach { if (gm[it] != nm[it]) t["n:$it"] = naa }
        (gammel.maalDag.keys + ny.maalDag.keys).forEach { if (gammel.maalDag[it] != ny.maalDag[it]) t["m:$it"] = naa }
        (gammel.logg.keys + ny.logg.keys).forEach { id ->
            val a = gammel.logg[id] ?: emptyMap(); val b = ny.logg[id] ?: emptyMap()
            (a.keys + b.keys).forEach { d -> if (a[d] != b[d]) t["l:$id:$d"] = naa }
        }
        return ny.copy(tider = t)
    }

    /** Erstatter alt med det som ligger i kontoen (uten å sende det tilbake). */
    fun erstatt(ctx: Context, d: Data) = skriv(ctx, d)

    fun settVerdi(ctx: Context, id: String, dato: LocalDate, verdi: Int) {
        val for0 = last(ctx)
        endre(ctx) { d ->
            val dager = (d.logg[id] ?: emptyMap()).toMutableMap()
            if (verdi == 0) dager.remove(dato) else dager[dato] = verdi
            PoengRegler.etterVane(d, d.copy(logg = d.logg + (id to dager)), id, dato, LocalDate.now(), java.time.LocalTime.now())
        }
        poengMelding(ctx, for0)
    }

    /** Viser «+3 poeng …» når hun nettopp har tjent poeng. */
    private fun poengMelding(ctx: Context, for0: Data) {
        val tekst = PoengRegler.melding(for0, last(ctx))
        if (tekst.isNotEmpty()) runCatching { android.widget.Toast.makeText(ctx.applicationContext, tekst, android.widget.Toast.LENGTH_SHORT).show() }
    }

    fun lagreBelonning(ctx: Context, b: Belonning) = endre(ctx) { d ->
        d.copy(belonninger = if (d.belonninger.any { it.id == b.id }) d.belonninger.map { if (it.id == b.id) b else it } else d.belonninger + b)
    }

    fun slettBelonning(ctx: Context, id: String) = endre(ctx) { d -> d.copy(belonninger = d.belonninger.filterNot { it.id == id }) }

    /** Bruker en belønning: prisen trekkes fra daglige poeng (i dag) eller langtidspoeng. Langtidspoeng kan brukes på forhånd (gjeld opp til [MAKS_GJELD]). Returnerer false hvis det ikke er lov. */
    fun brukBelonning(ctx: Context, id: String, idag: LocalDate): Boolean {
        var ok = false
        endre(ctx) { d ->
            val b = d.belonninger.firstOrNull { it.id == id }
            if (b == null || !d.kanBruke(b, idag)) d
            else { ok = true; d.copy(brukt = d.brukt + Bruk(dato = idag, navn = b.navn, pris = b.pris, type = b.type)) }
        }
        return ok
    }

    /** Angrer at en belønning ble brukt: poengene kommer tilbake. */
    fun angreBruk(ctx: Context, id: String) = endre(ctx) { d -> d.copy(brukt = d.brukt.filterNot { it.id == id }) }

    fun lagreVane(ctx: Context, v: Vane) = endre(ctx) { d ->
        val finnes = d.vaner.any { it.id == v.id }
        val ny = if (finnes) d.vaner.map { if (it.id == v.id) v else it }
        else d.vaner + v.copy(rekkefolge = (d.vaner.maxOfOrNull { it.rekkefolge } ?: 0) + 1)
        d.copy(vaner = ny)
    }

    fun slettVane(ctx: Context, id: String) = endre(ctx) { d ->
        d.copy(
            vaner = d.vaner.filterNot { it.id == id }, logg = d.logg - id,
            plassering = d.plassering.filterKeys { !it.endsWith(":v:$id") },
            rutiner = d.rutiner.map { r -> r.copy(vaner = r.vaner - id) },
        )
    }

    /** Lagrer en rutine. Vaner som legges i den, tas ut av andre rutiner. */
    fun lagreRutine(ctx: Context, r: Rutine) = endre(ctx) { d ->
        val andre = d.rutiner.filterNot { it.id == r.id }.map { a -> a.copy(vaner = a.vaner.filterNot { it in r.vaner }) }
        val finnes = d.rutiner.any { it.id == r.id }
        d.copy(rutiner = if (finnes) d.rutiner.map { if (it.id == r.id) r else andre.first { a -> a.id == it.id } } else andre + r)
    }

    /** Tar en vane ut av rutinen den er i, så den er en egen vane igjen. */
    fun taUtAvRutine(ctx: Context, vaneId: String) = endre(ctx) { d ->
        d.copy(rutiner = d.rutiner.map { r -> if (vaneId in r.vaner) r.copy(vaner = r.vaner - vaneId) else r })
    }

    fun lagreOppgave(ctx: Context, o: Oppgave) {
        val for0 = last(ctx)
        endre(ctx) { d ->
            PoengRegler.etterDelsteg(d.copy(oppgaver = if (d.oppgaver.any { it.id == o.id }) d.oppgaver.map { if (it.id == o.id) o else it } else d.oppgaver + o), o.id, LocalDate.now())
        }
        poengMelding(ctx, for0)
    }

    /** Krysser av (eller fjerner avkryssingen på) en underoppgave. Poeng for underoppgaver regnes på nytt. */
    fun krysDelsteg(ctx: Context, oppgaveId: String, delId: String, gjort: Boolean) {
        val for0 = last(ctx)
        endre(ctx) { d ->
            PoengRegler.etterDelsteg(
                d.copy(oppgaver = d.oppgaver.map { o -> if (o.id == oppgaveId) o.copy(delsteg = o.delsteg.map { if (it.id == delId) it.copy(gjort = gjort) else it }) else o }),
                oppgaveId, LocalDate.now(),
            )
        }
        poengMelding(ctx, for0)
    }

    fun slettOppgave(ctx: Context, id: String) = endre(ctx) { d ->
        d.copy(oppgaver = d.oppgaver.filterNot { it.id == id }, plassering = d.plassering.filterKeys { !it.endsWith(":o:$id") })
    }

    /** Krysser av en oppgave (med faktisk tid, eller null når hun hopper over spørsmålet), eller fjerner avkryssingen. */
    fun avkryssOppgave(ctx: Context, id: String, gjort: Boolean, faktisk: Int?) {
        val for0 = last(ctx)
        endre(ctx) { d ->
            PoengRegler.etterOppgave(d, d.copy(oppgaver = d.oppgaver.map { if (it.id == id) it.copy(gjort = gjort, faktisk = if (gjort) faktisk else null) else it }), id, LocalDate.now())
        }
        poengMelding(ctx, for0)
    }

    /** Utsetter en oppgave til en annen dag (Elisabeth 12.12.2026). Plasseringen den gamle dagen fjernes,
     *  så den står øverst i Min dag den nye dagen til hun legger den i en blokk. */
    fun utsettOppgave(ctx: Context, id: String, fra: LocalDate, til: LocalDate) = endre(ctx) { d ->
        d.copy(
            oppgaver = d.oppgaver.map { if (it.id == id) it.copy(planlagt = til) else it },
            plassering = d.plassering - "$fra:o:$id",
        )
    }

    /** Flytter en vane eller oppgave til en annen blokk i Min dag, for den ene dagen. */
    fun flyttTilBlokk(ctx: Context, dato: LocalDate, nokkel: String, blokk: Blokk) = endre(ctx) { d ->
        d.copy(plassering = d.plassering + ("$dato:$nokkel" to blokk))
    }

    fun slettRutine(ctx: Context, id: String) = endre(ctx) { d -> d.copy(rutiner = d.rutiner.filterNot { it.id == id }, plassering = d.plassering.filterKeys { !it.endsWith(":r:$id") }) }

    fun tilJson(d: Data): JSONObject = JSONObject().apply {
        put("versjon", 1)
        put("vaner", JSONArray().apply {
            d.vaner.forEach { v ->
                put(JSONObject().apply {
                    put("id", v.id); put("navn", v.navn); put("ikon", v.ikon); put("farge", v.farge)
                    put("tid", v.tid.name); put("frekvens", v.frekvens.name)
                    put("dager", JSONArray(v.dager.map { it.value }))
                    put("perUke", v.perUke); put("type", v.type.name); put("maal", v.maal)
                    put("enhet", v.enhet); put("maalTekst", v.maalTekst)
                    put("paminnelse", v.paminnelse?.toString() ?: "")
                    put("hvorfor", v.hvorfor); put("opprettet", v.opprettet.toString())
                    put("rekkefolge", v.rekkefolge); put("minutter", v.minutter)
                })
            }
        })
        put("rutiner", JSONArray().apply {
            d.rutiner.forEach { r ->
                put(JSONObject().apply {
                    put("id", r.id); put("navn", r.navn); put("tid", r.tid.toString())
                    put("vaner", JSONArray(r.vaner)); put("paminnelse", r.paminnelse)
                })
            }
        })
        put("logg", JSONObject().apply {
            d.logg.forEach { (id, dager) ->
                put(id, JSONObject().apply { dager.forEach { (dato, n) -> put(dato.toString(), n) } })
            }
        })
        put("tider", JSONObject().apply { d.tider.forEach { (k, v) -> put(k, v) } })
        put("oppgaver", JSONArray().apply {
            d.oppgaver.forEach { o ->
                put(JSONObject().apply {
                    put("id", o.id); put("tittel", o.tittel); put("estimat", o.estimat); put("viktighet", o.viktighet)
                    put("frist", o.frist?.toString() ?: ""); put("planlagt", o.planlagt?.toString() ?: "")
                    put("gjort", o.gjort); put("faktisk", o.faktisk ?: -1); put("opprettet", o.opprettet.toString())
                    put("delPoeng", o.delPoeng)
                    put("delsteg", JSONArray().apply { o.delsteg.forEach { ds -> put(JSONObject().apply { put("id", ds.id); put("tittel", ds.tittel); put("gjort", ds.gjort) }) } })
                })
            }
        })
        put("plassering", JSONObject().apply { d.plassering.forEach { (k, b) -> put(k, b.name) } })
        put("poeng", JSONObject().apply {
            d.poeng.forEach { (k, p) -> put(k, JSONObject().apply { put("dato", p.dato.toString()); put("p", p.p); put("tekst", p.tekst); put("navn", p.navn) }) }
        })
        put("belonninger", JSONArray().apply {
            d.belonninger.forEach { b -> put(JSONObject().apply { put("id", b.id); put("navn", b.navn); put("pris", b.pris); put("type", b.type.name) }) }
        })
        put("maal", JSONArray().apply { d.maal.forEach { m -> put(JSONObject().apply { put("id", m.id); put("navn", m.navn); put("opprettet", m.opprettet.toString()) }) } })
        put("maalDag", JSONObject().apply { d.maalDag.forEach { (k, v) -> put(k, v) } })
        put("brukt", JSONArray().apply {
            d.brukt.forEach { b -> put(JSONObject().apply { put("id", b.id); put("dato", b.dato.toString()); put("navn", b.navn); put("pris", b.pris); put("type", b.type.name) }) }
        })
    }

    fun fraJson(o: JSONObject): Data {
        val vaner = mutableListOf<Vane>()
        val arr = o.optJSONArray("vaner") ?: JSONArray()
        for (i in 0 until arr.length()) runCatching {
            val v = arr.getJSONObject(i)
            val dagerArr = v.optJSONArray("dager") ?: JSONArray()
            val dager = (0 until dagerArr.length()).map { DayOfWeek.of(dagerArr.getInt(it)) }.toSet()
            vaner += Vane(
                id = v.getString("id"),
                navn = v.optString("navn"),
                ikon = v.optString("ikon", "spa"),
                farge = v.optInt("farge", 0),
                tid = runCatching { Tid.valueOf(v.optString("tid")) }.getOrDefault(Tid.NAAR),
                frekvens = runCatching { Frekvens.valueOf(v.optString("frekvens")) }.getOrDefault(Frekvens.HVER_DAG),
                dager = dager.ifEmpty { DayOfWeek.entries.toSet() },
                perUke = v.optInt("perUke", 3),
                type = runCatching { Type.valueOf(v.optString("type")) }.getOrDefault(Type.KRYSS),
                maal = v.optInt("maal", 1),
                enhet = v.optString("enhet"),
                maalTekst = v.optString("maalTekst"),
                paminnelse = v.optString("paminnelse").takeIf { it.isNotBlank() }?.let { runCatching { LocalTime.parse(it) }.getOrNull() },
                hvorfor = v.optString("hvorfor"),
                opprettet = runCatching { LocalDate.parse(v.optString("opprettet")) }.getOrDefault(LocalDate.now()),
                rekkefolge = v.optInt("rekkefolge", i),
                minutter = v.optInt("minutter", 0).coerceAtLeast(0),
            )
        } // En ødelagt vane hoppes over; resten leses som vanlig.
        val logg = mutableMapOf<String, Map<LocalDate, Int>>()
        val lo = o.optJSONObject("logg") ?: JSONObject()
        lo.keys().forEach { id ->
            val dagerO = lo.optJSONObject(id) ?: return@forEach
            val m = mutableMapOf<LocalDate, Int>()
            dagerO.keys().forEach { k -> runCatching { m[LocalDate.parse(k)] = dagerO.getInt(k) } }
            logg[id] = m
        }
        val rutiner = mutableListOf<Rutine>()
        val ra = o.optJSONArray("rutiner") ?: JSONArray()
        for (i in 0 until ra.length()) runCatching {
            val r = ra.getJSONObject(i)
            val va = r.optJSONArray("vaner") ?: JSONArray()
            rutiner += Rutine(
                id = r.getString("id"),
                navn = r.optString("navn"),
                tid = runCatching { LocalTime.parse(r.optString("tid")) }.getOrDefault(LocalTime.of(7, 0)),
                vaner = (0 until va.length()).mapNotNull { va.optString(it).takeIf { s -> s.isNotBlank() } },
                paminnelse = r.optBoolean("paminnelse", true),
            )
        }
        val tider = mutableMapOf<String, String>()
        o.optJSONObject("tider")?.let { to -> to.keys().forEach { k -> tider[k] = to.optString(k) } }
        val oppgaver = mutableListOf<Oppgave>()
        val oa = o.optJSONArray("oppgaver") ?: JSONArray()
        for (i in 0 until oa.length()) runCatching {
            val x = oa.getJSONObject(i)
            oppgaver += Oppgave(
                id = x.getString("id"), tittel = x.optString("tittel"),
                estimat = x.optInt("estimat", 0).coerceAtLeast(0), viktighet = x.optInt("viktighet", 1).coerceIn(0, 2),
                frist = x.optString("frist").takeIf { it.isNotBlank() }?.let { runCatching { LocalDate.parse(it) }.getOrNull() },
                planlagt = x.optString("planlagt").takeIf { it.isNotBlank() }?.let { runCatching { LocalDate.parse(it) }.getOrNull() },
                gjort = x.optBoolean("gjort", false), faktisk = x.optInt("faktisk", -1).takeIf { it >= 0 },
                opprettet = runCatching { LocalDate.parse(x.optString("opprettet")) }.getOrDefault(LocalDate.now()),
                delPoeng = x.optInt("delPoeng", 0).coerceIn(0, 50),
                delsteg = x.optJSONArray("delsteg")?.let { da -> (0 until da.length()).mapNotNull { j -> runCatching { da.getJSONObject(j).let { Delsteg(it.getString("id"), it.optString("tittel"), it.optBoolean("gjort", false)) } }.getOrNull() } } ?: emptyList(),
            )
        }
        val plassering = mutableMapOf<String, Blokk>()
        o.optJSONObject("plassering")?.let { po -> po.keys().forEach { k -> runCatching { Blokk.valueOf(po.getString(k)) }.getOrNull()?.let { plassering[k] = it } } }
        val poeng = mutableMapOf<String, Poeng>()
        o.optJSONObject("poeng")?.let { po -> po.keys().forEach { k -> runCatching {
            val x = po.getJSONObject(k)
            poeng[k] = Poeng(LocalDate.parse(x.getString("dato")), x.optInt("p", 0), x.optString("tekst"), x.optString("navn"))
        } } }
        val belonninger = mutableListOf<Belonning>()
        val ba = o.optJSONArray("belonninger") ?: JSONArray()
        for (i in 0 until ba.length()) runCatching {
            val x = ba.getJSONObject(i)
            belonninger += Belonning(x.getString("id"), x.optString("navn"), x.optInt("pris", 1).coerceAtLeast(1),
                runCatching { PoengType.valueOf(x.optString("type")) }.getOrDefault(PoengType.DAG))
        }
        val brukt = mutableListOf<Bruk>()
        val bu = o.optJSONArray("brukt") ?: JSONArray()
        for (i in 0 until bu.length()) runCatching {
            val x = bu.getJSONObject(i)
            brukt += Bruk(x.getString("id"), LocalDate.parse(x.getString("dato")), x.optString("navn"), x.optInt("pris", 0),
                runCatching { PoengType.valueOf(x.optString("type")) }.getOrDefault(PoengType.DAG))
        }
        val maal = mutableListOf<Maal>()
        val ma = o.optJSONArray("maal") ?: JSONArray()
        for (i in 0 until ma.length()) runCatching {
            val x = ma.getJSONObject(i)
            maal += Maal(x.getString("id"), x.optString("navn"), runCatching { LocalDate.parse(x.optString("opprettet")) }.getOrDefault(LocalDate.now()))
        }
        val maalDag = mutableMapOf<String, Int>()
        o.optJSONObject("maalDag")?.let { mo -> mo.keys().forEach { k -> val v = mo.optInt(k, 0); if (v != 0) maalDag[k] = v } }
        return Data(vaner.sortedBy { it.rekkefolge }, logg, rutiner, tider, oppgaver, plassering, poeng, belonninger, brukt, maal, maalDag)
    }
}
