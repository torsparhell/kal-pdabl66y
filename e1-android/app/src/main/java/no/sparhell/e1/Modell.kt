package no.sparhell.e1

import no.sparhell.felles.Norsk
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import kotlin.math.ceil
import kotlin.math.floor

/** «I dag» og «nå» kan byttes ut i testene. */
object Klokke {
    var naa: () -> Instant = { Instant.now() }
    val sone: ZoneId get() = ZoneId.systemDefault()
    fun idag(): LocalDate = naa().atZone(sone).toLocalDate()
}

fun Instant.dato(): LocalDate = atZone(Klokke.sone).toLocalDate()
fun nyId(): String = java.util.UUID.randomUUID().toString()

data class Person(val id: String, val navn: String, val figur: String, val farge: String, val rekkefolge: Int)
data class Rom(val id: String, val navn: String, val type: String, val rekkefolge: Int, val arkivert: Boolean = false)

const val FAST = "fast"
const val NAR_SOM_HELST = "nar_som_helst"
/** Gjøres i bestemte måneder, for eksempel dekkskift i mars og oktober. Månedene står i [Oppgave.maneder]. */
const val FASTE = "faste_maneder"

/** Historikk der det ikke står hvem som gjorde det. */
val UKJENT = Person("ukjent", "Uten navn", "", "#D8CCD4", 99)

data class Oppgave(
    val id: String, val romId: String, val navn: String, val type: String = FAST,
    val hver: Int = 7, val enhet: String = "dager",
    /** Månedene oppgaven gjelder. Null = hele året. */
    val maneder: List<Int>? = null,
    val innsats: Int = 1,
    /** Hvem den gjelder. Tom = alle. */
    val hvem: List<String> = emptyList(),
    val paOmgang: Boolean = false, val tur: String? = null, val notat: String = "",
    /** Satt når fristen er bestemt for seg (hentet fra Tody, eller «Trengs nå»). Ellers regnes den fra sist gjort. */
    val forfall: LocalDate? = null,
    /** Dagen [forfall] ble bestemt. Bare feriedager etter den legges til. */
    val forfallSatt: LocalDate? = null,
    val pauseSiden: LocalDate? = null, val arkivert: Boolean = false, val kilde: String? = null,
) {
    val harFrist: Boolean get() = type != NAR_SOM_HELST
    val dager: Int get() = if (type == FASTE) 360 / (maneder?.size ?: 1).coerceAtLeast(1) else when (enhet) { "uker" -> hver * 7; "maneder" -> hver * 30; else -> hver }
}

data class Gjort(val id: String, val oppgaveId: String, val person: String, val tid: Instant, val innsats: Int)
data class Ferie(val fra: LocalDate, val til: LocalDate)
data class Oppsett(val innsatsPa: Boolean = true, val noyaktighet: String = "vanlig", val ferieFra: LocalDate? = null, val ferieTil: LocalDate? = null,
    /** Ferier som er over. De må huskes, ellers forfaller alt som ble utsatt, samtidig. */
    val ferier: List<Ferie> = emptyList()) {
    val alleFerier: List<Ferie> get() = (ferier + listOfNotNull(if (ferieFra != null && ferieTil != null) Ferie(ferieFra, ferieTil) else null)).distinct().sortedBy { it.fra }
}

enum class Tilstand { NAR_SOM_HELST, PAUSE, UTENFOR_SESONG, FERIE, VENTER, BOR_GJORES, OVER }

data class Status(val tilstand: Tilstand, val frist: LocalDate?, val dagerIgjen: Int, val ruter: Int) {
    val bor: Boolean get() = tilstand == Tilstand.BOR_GJORES || tilstand == Tilstand.OVER
}

data class Data(
    val personer: List<Person> = emptyList(), val rom: List<Rom> = emptyList(), val oppgaver: List<Oppgave> = emptyList(),
    val historikk: List<Gjort> = emptyList(), val oppsett: Oppsett = Oppsett(), val megSelv: String? = null,
) {
    val aktiveRom: List<Rom> by lazy { rom.filter { !it.arkivert }.sortedWith(compareBy({ it.rekkefolge }, { it.navn })) }
    val aktive: List<Oppgave> by lazy { val r = aktiveRom.map { it.id }.toSet(); oppgaver.filter { !it.arkivert && it.romId in r } }
    private val perOppgave: Map<String, List<Gjort>> by lazy { historikk.groupBy { it.oppgaveId }.mapValues { e -> e.value.sortedByDescending { it.tid } } }

    fun gjort(oppgaveId: String): List<Gjort> = perOppgave[oppgaveId] ?: emptyList()
    fun oppgave(id: String) = oppgaver.firstOrNull { it.id == id }
    fun romFor(o: Oppgave) = rom.firstOrNull { it.id == o.romId }
    fun person(id: String?) = personer.firstOrNull { it.id == id }
    /** Personene, og «Uten navn» når noe i lista ikke har noen av dem. */
    fun personerI(l: List<Gjort>): List<Person> = if (l.any { g -> person(g.person) == null }) personer + UKJENT else personer
    fun iRom(romId: String) = aktive.filter { it.romId == romId }

    /** Intervallet slik det gjelder nå: «Rolig» strekker det, «Grundig» korter det inn. */
    fun intervall(o: Oppgave): Int = when (oppsett.noyaktighet) {
        "rolig" -> ceil(o.dager * 1.25).toInt(); "grundig" -> floor(o.dager * 0.8).toInt(); else -> o.dager
    }.coerceAtLeast(1)

    /** Faste måneder: hele måneden er tiden den bør gjøres. Er måneden over uten at den er gjort, er den over fristen fra siste dag. */
    private fun fastFrist(o: Oppgave, idag: LocalDate): LocalDate {
        val m = o.maneder?.takeIf { it.isNotEmpty() } ?: return idag
        val sist = gjort(o.id).firstOrNull()?.tid?.dato()
        var s = idag.withDayOfMonth(1); while (s.monthValue !in m) s = s.minusMonths(1)
        val denne = s == idag.withDayOfMonth(1)
        if (if (sist == null) denne else sist < s) return if (denne) idag else s.plusMonths(1).minusDays(1)
        var n = s.plusMonths(1); while (n.monthValue !in m) n = n.plusMonths(1)
        return n
    }

    /** Når oppgaven bør gjøres. Feriedager teller ikke. */
    fun frist(o: Oppgave, idag: LocalDate, ferieFor: LocalDate? = null): LocalDate {
        if (o.type == FASTE && o.forfall == null) return fastFrist(o, idag)
        val hver = intervall(o).toLong()
        val sist = gjort(o.id).firstOrNull()?.tid?.dato()
        var frist = o.forfall ?: sist?.plusDays(hver) ?: idag
        val start = if (o.forfall != null) o.forfallSatt ?: idag else sist ?: idag
        var forste = start.plusDays(1)   // en dag som ligger i to ferier, teller bare én gang
        oppsett.alleFerier.filter { (it.til > start) && (ferieFor == null || it.til < ferieFor) }.forEach { f ->
            val fra = maxOf(f.fra, forste)
            // Var den alt over fristen da ferien begynte, teller bare feriedagene som har vært: «dager over» står stille så lenge.
            val til = if (f.fra <= frist) f.til else minOf(f.til, idag)
            if (til >= fra) { frist = frist.plusDays(ChronoUnit.DAYS.between(fra, til) + 1); forste = til.plusDays(1) }
        }
        // En sesongoppgave kan tidligst forfalle den dagen sesongen begynner.
        val m = o.maneder
        if (o.type == FAST && m != null && m.size < 12 && idag.monthValue in m) {
            var s = idag.withDayOfMonth(1); while (s.minusMonths(1).monthValue in m) s = s.minusMonths(1)
            frist = maxOf(frist, s)
        }
        return frist
    }

    fun status(o: Oppgave, idag: LocalDate): Status {
        if (o.type == NAR_SOM_HELST) return Status(Tilstand.NAR_SOM_HELST, null, 0, 0)
        if (o.pauseSiden != null) return Status(Tilstand.PAUSE, null, 0, 0)
        if (o.type == FAST && o.maneder != null && idag.monthValue !in o.maneder) return Status(Tilstand.UTENFOR_SESONG, null, 0, 0)
        val frist = frist(o, idag)
        val igjen = ChronoUnit.DAYS.between(idag, frist).toInt()
        val fra = oppsett.ferieFra; val til = oppsett.ferieTil
        if (fra != null && til != null && !idag.isBefore(fra) && !idag.isAfter(til)) return Status(Tilstand.FERIE, frist, igjen, 0)
        // Seks av ti ruter er fylt på fristen. Resten fylles etter hvert som den går over tiden.
        val del = 1 - igjen.toDouble() / intervall(o)
        val ruter = if (igjen < 0) (6 + ceil((del - 1) * 6).toInt()).coerceIn(7, 10) else floor(del * 6 + 1e-9).toInt().coerceIn(0, 6)
        return Status(if (igjen < 0) Tilstand.OVER else if (igjen == 0) Tilstand.BOR_GJORES else Tilstand.VENTER, frist, igjen, ruter)
    }

    /** Hjerter når innsats er på, ellers antall oppgaver. */
    fun vekt(innsats: Int): Int = if (oppsett.innsatsPa) innsats else 1

    /** Er oppgaven denne personens nå? Null = alle. */
    fun gjelder(o: Oppgave, person: String?): Boolean = when {
        person == null -> true
        o.paOmgang && o.tur != null -> o.tur == person
        o.hvem.isEmpty() -> true
        else -> person in o.hvem
    }

    /** Den neste i rekken etter at [person] gjorde den. */
    fun nesteTur(o: Oppgave, person: String): String? {
        if (!o.paOmgang) return o.tur
        val med = personer.sortedBy { it.rekkefolge }.map { it.id }.filter { o.hvem.isEmpty() || it in o.hvem }
        if (med.isEmpty()) return null
        val i = med.indexOf(person)
        return if (i < 0) o.tur else med[(i + 1) % med.size]
    }

    /** Snittet av dagene mellom de siste gangene. Null med færre enn to. */
    fun snitt(oppgaveId: String): Int? {
        val d = gjort(oppgaveId).take(7).map { it.tid.dato() }
        if (d.size < 2) return null
        return Math.round(ChronoUnit.DAYS.between(d.last(), d.first()).toDouble() / (d.size - 1)).toInt()
    }
}

fun statusTekst(s: Status): String = when (s.tilstand) {
    Tilstand.NAR_SOM_HELST -> "Når som helst"
    Tilstand.PAUSE -> "På pause"
    Tilstand.UTENFOR_SESONG -> "Utenfor sesong"
    Tilstand.FERIE -> "Ferie"
    Tilstand.BOR_GJORES -> "I dag"
    Tilstand.OVER -> if (s.dagerIgjen == -1) "1 dag over" else "${-s.dagerIgjen} dager over"
    Tilstand.VENTER -> if (s.dagerIgjen == 1) "Om 1 dag" else "Om ${s.dagerIgjen} dager"
}

fun manedKort(i: Int): String = java.time.Month.of(i).getDisplayName(java.time.format.TextStyle.SHORT, Norsk).removeSuffix(".")

fun hverTekst(o: Oppgave): String = if (o.type == FASTE) (o.maneder ?: emptyList()).map { manedKort(it) }.let { l -> if (l.size > 1) l.dropLast(1).joinToString(", ") + " og " + l.last() else l.joinToString() }.replaceFirstChar { it.uppercase() }
    else when (o.enhet) {
    "uker" -> if (o.hver == 1) "Hver uke" else "${o.hver} uker"
    "maneder" -> if (o.hver == 1) "Hver måned" else "${o.hver} måneder"
    else -> if (o.hver == 1) "Hver dag" else "${o.hver} dager"
}

fun hvemTekst(d: Data, o: Oppgave): String {
    val tur = if (o.paOmgang) d.person(o.tur) else null
    if (tur != null) return "${tur.navn} sin tur"
    return if (o.hvem.isEmpty()) "Alle" else o.hvem.mapNotNull { d.person(it)?.navn }.joinToString(" og ")
}

object Json {
    private fun JSONObject.tekst(k: String): String? = if (isNull(k)) null else optString(k)
    private fun JSONObject.dag(k: String): LocalDate? = tekst(k)?.takeIf { it.isNotBlank() }?.let { LocalDate.parse(it.take(10)) }
    private fun <T> JSONArray?.liste(f: (JSONObject) -> T): List<T> =
        if (this == null) emptyList() else (0 until length()).mapNotNull { i -> runCatching { f(getJSONObject(i)) }.getOrNull() }

    fun person(o: JSONObject) = Person(o.getString("id"), o.getString("navn"), o.optString("figur"), o.optString("farge"), o.optInt("rekkefolge"))
    fun rom(o: JSONObject) = Rom(o.getString("id"), o.getString("navn"), o.optString("type", "annet"), o.optInt("rekkefolge"), o.optBoolean("arkivert"))
    fun oppgave(o: JSONObject) = Oppgave(
        o.getString("id"), o.getString("rom_id"), o.getString("navn"), o.optString("type", FAST), o.optInt("hver", 7).coerceAtLeast(1), o.optString("enhet", "dager"),
        o.optJSONArray("maneder")?.let { a -> (0 until a.length()).map { a.getInt(it) } }?.takeIf { it.isNotEmpty() },
        o.optInt("innsats", 1), o.optJSONArray("hvem")?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: emptyList(),
        o.optBoolean("pa_omgang"), o.tekst("tur"), o.tekst("notat") ?: "", o.dag("forfall"), o.dag("forfall_satt"), o.dag("pause_siden"), o.optBoolean("arkivert"), o.tekst("kilde"),
    )
    fun gjort(o: JSONObject) = Gjort(o.getString("id"), o.getString("oppgave_id"), o.getString("person"),
        no.sparhell.felles.lesTid(o.getString("tid"))!!, o.optInt("innsats", 1))
    fun oppsett(o: JSONObject) = Oppsett(o.optBoolean("innsats_pa", true), o.optString("noyaktighet", "vanlig"), o.dag("ferie_fra"), o.dag("ferie_til"),
        o.optJSONArray("ferier").liste { Ferie(LocalDate.parse(it.getString("fra")), LocalDate.parse(it.getString("til"))) })

    fun til(p: Person): JSONObject = JSONObject().put("id", p.id).put("navn", p.navn).put("figur", p.figur).put("farge", p.farge).put("rekkefolge", p.rekkefolge)
    fun til(r: Rom): JSONObject = JSONObject().put("id", r.id).put("navn", r.navn).put("type", r.type).put("rekkefolge", r.rekkefolge).put("arkivert", r.arkivert)
    fun til(o: Oppgave): JSONObject = JSONObject().put("id", o.id).put("rom_id", o.romId).put("navn", o.navn).put("type", o.type).put("hver", o.hver).put("enhet", o.enhet)
        .put("maneder", o.maneder?.let { JSONArray(it) } ?: JSONObject.NULL).put("innsats", o.innsats).put("hvem", JSONArray(o.hvem)).put("pa_omgang", o.paOmgang)
        .put("tur", o.tur ?: JSONObject.NULL).put("notat", o.notat).put("forfall", o.forfall?.toString() ?: JSONObject.NULL)
        .put("forfall_satt", o.forfallSatt?.toString() ?: JSONObject.NULL).put("pause_siden", o.pauseSiden?.toString() ?: JSONObject.NULL)
        .put("arkivert", o.arkivert).put("kilde", o.kilde ?: JSONObject.NULL)
    fun til(g: Gjort): JSONObject = JSONObject().put("id", g.id).put("oppgave_id", g.oppgaveId).put("person", g.person).put("tid", g.tid.toString()).put("innsats", g.innsats)
    fun til(o: Oppsett): JSONObject = JSONObject().put("id", 1).put("innsats_pa", o.innsatsPa).put("noyaktighet", o.noyaktighet)
        .put("ferie_fra", o.ferieFra?.toString() ?: JSONObject.NULL).put("ferie_til", o.ferieTil?.toString() ?: JSONObject.NULL)
        .put("ferier", JSONArray(o.ferier.map { JSONObject().put("fra", it.fra.toString()).put("til", it.til.toString()) }))

    fun fil(d: Data): JSONObject = JSONObject().put("personer", JSONArray(d.personer.map { til(it) })).put("rom", JSONArray(d.rom.map { til(it) }))
        .put("oppgaver", JSONArray(d.oppgaver.map { til(it) })).put("historikk", JSONArray(d.historikk.map { til(it) })).put("oppsett", til(d.oppsett)).put("meg", d.megSelv ?: JSONObject.NULL)
    fun fraFil(o: JSONObject) = Data(o.optJSONArray("personer").liste(::person), o.optJSONArray("rom").liste(::rom), o.optJSONArray("oppgaver").liste(::oppgave),
        o.optJSONArray("historikk").liste(::gjort), o.optJSONObject("oppsett")?.let(::oppsett) ?: Oppsett(), o.tekst("meg"))
    fun <T> rader(tekst: String, f: (JSONObject) -> T): List<T> = JSONArray(tekst).liste(f)
}
