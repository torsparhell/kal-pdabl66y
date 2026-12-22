package no.sparhell.hjem

import org.json.JSONArray
import org.json.JSONObject
import java.text.NumberFormat
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

// Regnereglene bak «Kalenderen», «Huset» og «Sparing» – de samme som på iPhone og Mac (hjem-ios/Hjem/HjemData.swift og
// Seksjoner.swift). Ingen nettkall her, så alt kan testes med oppdiktede tall.

// ---------- hvem som ser hva ----------

/**
 * «Hjemme» (Huset og Sparing) vises bare når telefonen står på Tor og visningen er «Vanlig».
 * Tor 30.11.2026: Hjem og Home Assistant skal bare han se. Veggskjerm og e-ink er ikke endret.
 */
fun visesHjemme(hvem: String, visning: String): Boolean = hvem == "Tor" && visning == "auto"

// ---------- kalenderen ----------

/** `id`, `raaFra` og `raaTil`: slik telefonens kalender har hendelsen, for å åpne den der. */
data class Hendelse(
    val tittel: String, val start: Instant, val slutt: Instant, val heldag: Boolean, val farge: Int,
    val id: Long = 0, val raaFra: Long = 0, val raaTil: Long = 0,
)

/** En hendelse (én gjentakelse) slik telefonen gir den: millisekunder, og heldags i UTC. */
data class RaaHendelse(
    val id: Long, val tittel: String?, val fra: Long, val til: Long, val heldag: Boolean, val farge: Int,
    val avlyst: Boolean = false, val avslatt: Boolean = false,
)

/** En rad i «Kalenderen»: hendelsen og det som står til venstre («17:00», «i dag», «i morgen»). */
data class KalenderRad(val h: Hendelse, val naar: String) { val id get() = "${h.id}-${h.raaFra}" }

/**
 * Uten avlyste og avslåtte. Heldags hendelser ligger fra midnatt til midnatt i UTC: datoene brukes, og døgnet følger
 * telefonens tid – også døgnene på 23 og 25 timer når klokka stilles.
 */
fun tilHendelser(raa: List<RaaHendelse>, sone: ZoneId): List<Hendelse> =
    raa.filter { !it.avlyst && !it.avslatt }.distinctBy { it.id to it.fra }.map { r ->
        val navn = r.tittel?.trim().orEmpty().ifEmpty { "Uten tittel" }
        val farge = r.farge or 0xFF000000.toInt()
        if (r.heldag) {
            val fra = Instant.ofEpochMilli(r.fra).atZone(ZoneOffset.UTC).toLocalDate()
            val til = maxOf(Instant.ofEpochMilli(r.til).atZone(ZoneOffset.UTC).toLocalDate(), fra.plusDays(1))
            Hendelse(navn, fra.atStartOfDay(sone).toInstant(), til.atStartOfDay(sone).toInstant(), true, farge, r.id, r.fra, r.til)
        } else Hendelse(navn, Instant.ofEpochMilli(r.fra), Instant.ofEpochMilli(r.til), false, farge, r.id, r.fra, r.til)
    }

fun kalenderRader(raa: List<RaaHendelse>, naa: Instant, sone: ZoneId): List<KalenderRad> =
    kommende(tilHendelser(raa, sone), naa, sone).map { KalenderRad(it, naarTekst(it, naa, sone)) }

/** Det som gjenstår i dag og alt i morgen; er begge tomme, den første hendelsen etter det. */
fun kommende(alle: List<Hendelse>, naa: Instant, sone: ZoneId): List<Hendelse> {
    val idag = naa.atZone(sone).toLocalDate()
    val igjen = alle.filter { it.slutt.isAfter(naa) }.sortedWith(compareBy({ dagFor(it, idag, sone) }, { !it.heldag }, { it.start }))
    val naer = igjen.filter { dagFor(it, idag, sone) <= idag.plusDays(1) }
    return naer.ifEmpty { igjen.take(1) }
}

/** Dagen hendelsen hører til på forsiden: noe som startet før i dag og fortsatt varer, står på i dag. */
private fun dagFor(h: Hendelse, idag: LocalDate, sone: ZoneId): LocalDate = maxOf(h.start.atZone(sone).toLocalDate(), idag)

fun naarTekst(h: Hendelse, naa: Instant, sone: ZoneId): String {
    val idag = naa.atZone(sone).toLocalDate()
    val dag = dagFor(h, idag, sone)
    return when {
        dag == idag && (h.heldag || h.start.atZone(sone).toLocalDate() < idag) -> "i dag"
        dag == idag -> h.start.atZone(sone).format(DateTimeFormatter.ofPattern("HH:mm"))
        dag == idag.plusDays(1) -> "i morgen"
        else -> dag.format(DateTimeFormatter.ofPattern("d. MMM", Dato.norsk))
    }
}

// ---------- Huset (Home Assistant) ----------

data class HAEntitet(val id: String, val state: String, val navn: String, val attr: Map<String, Any> = emptyMap()) {
    val domene get() = id.substringBefore('.')
    val utilgjengelig get() = state == "unavailable" || state == "unknown"
    val pa get() = state == "on"
    fun tall(k: String): Double? = (attr[k] as? Number)?.toDouble()
    fun tekst(k: String): String? = (attr[k] as? String)?.takeIf { it.isNotBlank() }
}

data class HAStandard(val lys: List<String> = emptyList(), val musikk: String? = null)

fun tolkEntiteter(a: JSONArray): List<HAEntitet> = (0 until a.length()).map { i ->
    val o = a.getJSONObject(i)
    val attr = o.optJSONObject("attr")
    val m = mutableMapOf<String, Any>()
    attr?.keys()?.forEach { k -> attr.get(k).let { if (it is Number || it is String) m[k] = it } }
    HAEntitet(o.getString("id"), o.str("state") ?: "unknown", o.str("navn") ?: o.getString("id"), m)
}

/** Lysene Tor har valgt («ha-standard»); er ingen valgt, alle som svarer. */
fun lysene(alle: List<HAEntitet>, std: HAStandard): List<HAEntitet> =
    if (std.lys.isNotEmpty()) std.lys.mapNotNull { id -> alle.firstOrNull { it.id == id } }
    else alle.filter { it.domene == "light" && !it.utilgjengelig }

fun stovsugeren(alle: List<HAEntitet>): HAEntitet? = alle.firstOrNull { it.domene == "vacuum" }

fun hoyttaleren(alle: List<HAEntitet>, std: HAStandard): HAEntitet? =
    alle.firstOrNull { it.id == std.musikk } ?: alle.firstOrNull { it.domene == "media_player" && !it.utilgjengelig }

fun lysTekst(x: HAEntitet): String = when {
    x.utilgjengelig -> "Utilgjengelig"
    !x.pa -> "Av"
    else -> x.tall("brightness")?.let { "${Math.round(it / 2.55)} %" } ?: "På"
}

fun stovAktiv(state: String) = state == "cleaning" || state == "returning"

fun stovTekst(x: HAEntitet): String {
    val t = when (x.state) {
        "cleaning" -> "Støvsuger"
        "docked" -> "I laderen"
        "returning" -> "På vei hjem"
        "idle" -> "Venter"
        "paused" -> "Pause"
        "error" -> "Feil"
        "unavailable", "unknown" -> "Svarer ikke"
        else -> x.state
    }
    return t + (x.tall("battery_level")?.let { " · ${it.toInt()} %" } ?: "")
}

fun lysPaaTekst(lys: List<HAEntitet>): String = when (val n = lys.count { it.pa }) {
    0 -> "Ingen lys på"
    1 -> "1 lys på"
    else -> "$n lys på"
}

// ---------- Sparing ----------

data class Sparekonto(val id: String, val navn: String, val saldo: Double)
data class Sparepunkt(val dag: LocalDate, val sum: Double, val kontoer: Map<String, Double>)
data class SparingData(val kontoer: List<Sparekonto>, val historikk: List<Sparepunkt>) {
    val total get() = kontoer.sumOf { it.saldo }
    fun saldo(konto: String): Double = if (konto == "alle") total else kontoer.firstOrNull { it.id == konto }?.saldo ?: 0.0

    /** Endringen siste måned (fire uker tilbake), som på iPhone. */
    val sisteManed get() = if (historikk.size > 4) total - historikk[historikk.size - 5].sum else 0.0

    /** Hvor mye kontoen (eller alle) har økt per måned de siste ca. tre månedene. */
    fun trend(konto: String): Double {
        if (historikk.size < 2) return 0.0
        val siste = historikk.last()
        val tidl = historikk[maxOf(0, historikk.size - 14)]
        val verdi = { p: Sparepunkt -> if (konto == "alle") p.sum else p.kontoer[konto] ?: 0.0 }
        val dager = maxOf(1L, ChronoUnit.DAYS.between(tidl.dag, siste.dag))
        return (verdi(siste) - verdi(tidl)) / dager * DAGER_I_MND
    }
}

private const val DAGER_I_MND = 30.44

fun tolkSparing(j: JSONObject): SparingData {
    val k = j.optJSONArray("kontoer") ?: JSONArray()
    val h = j.optJSONArray("historikk") ?: JSONArray()
    return SparingData(
        (0 until k.length()).map { i -> k.getJSONObject(i).let { Sparekonto(it.getString("id"), it.str("navn") ?: "Konto", it.optDouble("saldo", 0.0)) } },
        (0 until h.length()).mapNotNull { i ->
            val o = h.getJSONObject(i)
            val dag = runCatching { LocalDate.parse(o.getString("dato")) }.getOrNull() ?: return@mapNotNull null
            val per = mutableMapOf<String, Double>()
            o.optJSONObject("kontoer")?.let { p -> p.keys().forEach { n -> per[n] = p.optDouble(n, 0.0) } }
            Sparepunkt(dag, o.optDouble("sum", 0.0), per)
        },
    )
}

/** Konto-id eller «alle»; datoen er «yyyy-MM-dd» eller null. Samme format som iPhone, Mac og nettsiden. */
data class Sparemal(val id: String, val navn: String, val konto: String, val belop: Double, val dato: String?) {
    val visNavn get() = navn.ifBlank { "Mål" }
}

fun Sparemal.tilJson(): JSONObject = JSONObject().put("id", id).put("navn", navn).put("konto", konto).put("belop", belop).put("dato", dato ?: JSONObject.NULL)
fun Sparemal(j: JSONObject) = Sparemal(j.getString("id"), j.str("navn") ?: "", j.str("konto") ?: "alle", j.optDouble("belop", 0.0), j.str("dato"))

fun tolkMal(data: JSONObject?): List<Sparemal> {
    val a = data?.optJSONArray("mal") ?: return emptyList()
    return (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.takeIf { it.str("id") != null }?.let { Sparemal(it) } }
}

/** Én endring av sparemålene som ikke er lagret ennå: nytt innhold, eller slettet (mal = null). */
data class MalEndring(val id: String, val mal: Sparemal?, val plass: Int = Int.MAX_VALUE)

fun MalEndring.tilJson(): JSONObject = JSONObject().put("id", id).put("mal", mal?.tilJson() ?: JSONObject.NULL).put("plass", plass)
fun MalEndring(j: JSONObject) = MalEndring(j.getString("id"), j.optJSONObject("mal")?.let { Sparemal(it) }, j.optInt("plass", Int.MAX_VALUE))

/** Legger bare det denne telefonen har endret oppå det som ligger på serveren, så andres endringer blir stående. */
fun flettMal(server: List<Sparemal>, endringer: List<MalEndring>): List<Sparemal> {
    val ut = server.toMutableList()
    for (e in endringer) {
        val i = ut.indexOfFirst { it.id == e.id }
        when {
            e.mal == null -> if (i >= 0) ut.removeAt(i)
            i >= 0 -> ut[i] = e.mal
            else -> ut.add(e.plass.coerceIn(0, ut.size), e.mal)
        }
    }
    return ut
}

data class Vurdering(val tekst: String, val iRute: Boolean)

fun vurder(mal: Sparemal, naa: Double, mnd: Double, idag: LocalDate): Vurdering {
    if (naa >= mal.belop) return Vurdering("Nådd! 🎉", true)
    val slutt = mal.dato?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
    if (slutt != null) {
        if (slutt < idag) return Vurdering("Fristen er passert · ${Penger.kort(mal.belop - naa)} igjen", false)
        val igjen = maxOf(0.01, ChronoUnit.DAYS.between(idag, slutt) / DAGER_I_MND)
        val trengs = (mal.belop - naa) / igjen
        val ok = mnd >= trengs
        return Vurdering(
            (if (ok) "I rute" else "Bak skjema") + " · innen ${slutt.format(DateTimeFormatter.ofPattern("d. MMM yyyy", Dato.norsk))}\n" +
                "Trenger ${Penger.kort(trengs)}/mnd · sparer ${Penger.kort(maxOf(0.0, mnd))}/mnd", ok)
    }
    if (mnd > 0) {
        val dager = ((mal.belop - naa) / mnd * DAGER_I_MND).toLong()
        if (dager < 365L * 100) return Vurdering("Nås ca. " + idag.plusDays(dager).format(DateTimeFormatter.ofPattern("MMMM yyyy", Dato.norsk)), true)
    }
    return Vurdering("Ingen økning de siste tre månedene", false)
}

fun andel(mal: Sparemal, naa: Double): Float = (naa / maxOf(mal.belop, 1.0)).coerceIn(0.0, 1.0).toFloat()

/** Raden på forsiden: det første målet som ikke er nådd, i prosent. Aldri beløp på forsiden. */
fun sparingTekst(d: SparingData?, mal: List<Sparemal>): String {
    if (d == null) return ""
    if (mal.isEmpty()) return "Ingen mål ennå"
    val m = mal.firstOrNull { d.saldo(it.konto) < it.belop } ?: return if (mal.size == 1) "${mal[0].visNavn} er nådd" else "Alle målene er nådd"
    return "${m.visNavn} ${(andel(m, d.saldo(m.konto)) * 100).toInt()} %"
}

/** «25 000», «25000,50» → tall; null når det ikke er et beløp. */
fun lesBelop(t: String): Double? =
    t.filterNot { it.isWhitespace() || it == '\u00a0' || it == '\u202f' }.removeSuffix("kr").replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() && it >= 0 }

object Penger {
    private fun tall(v: Double, desimaler: Int): String = NumberFormat.getNumberInstance(Dato.norsk)
        .apply { minimumFractionDigits = desimaler; maximumFractionDigits = desimaler }.format(v)
    fun kr(v: Double): String = tall(v, 0) + "\u00a0kr"
    fun kort(v: Double): String = when {
        Math.abs(v) >= 1_000_000 -> tall(v / 1_000_000, 1) + "\u00a0mill"
        Math.abs(v) >= 10_000 -> "${Math.round(v / 1000)}k"
        else -> tall(v, 0)
    }
}
