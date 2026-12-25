package no.sparhell.vaner

import no.sparhell.felles.*
import java.time.LocalDate
import java.time.LocalTime
import java.util.UUID

/** Daglige poeng nullstilles hver dag (til gøye ting som pusling og gaming). Langtidspoeng samles opp (til bøker, sushi osv.). */
/** Hvor langt under null langtidspoengene kan gå (poenggjeld). */
const val MAKS_GJELD = 100

/** Poengsaldo som tekst: negativ med ekte minustegn («−40»). */
fun saldoTekst(p: Int): String = if (p < 0) "−${-p}" else "$p"

enum class PoengType(val tekst: String) { DAG("Daglige poeng"), LANG("Langtidspoeng") }

/** Poeng for én ting hun har gjort. Gir like mange i begge typene. Nøkkelen i `Data.poeng` er «v:<vane>:<dato>», «o:<oppgave>» eller «r:<rutine>:<dato>». */
data class Poeng(val dato: LocalDate, val p: Int, val tekst: String, val navn: String)

/** En belønning hun har laget selv, med den prisen hun har satt. */
data class Belonning(
    val id: String = UUID.randomUUID().toString(),
    val navn: String,
    val pris: Int,
    val type: PoengType = PoengType.DAG,
)

/** En belønning hun har brukt (poengene er trukket fra). */
data class Bruk(
    val id: String = UUID.randomUUID().toString(),
    val dato: LocalDate,
    val navn: String,
    val pris: Int,
    val type: PoengType,
)

/** Reglene for hvor mange poeng hver ting gir. */
object PoengRegler {
    /** Bonus når rekka (dager på rad) når en milepæl. */
    val MILEPAELER = mapOf(7 to 2, 14 to 3, 30 to 5, 60 to 8, 100 to 10, 365 to 25)
    const val RUTINE_BONUS = 2
    const val IGJEN_BONUS = 3
    /** Dager uten å ha gjort noe før «endelig gjort» gir bonus. */
    const val LANG_PAUSE = 8

    /** Klokkeslettet hun skulle ha gjort en vane innen: rutinens tid, påminnelsen, ellers tiden på dagen (Kveld/Når som helst: ingen). */
    fun frist(d: Data, v: Vane): LocalTime? =
        d.rutineFor(v.id)?.tid ?: v.paminnelse ?: when (v.tid) {
            Tid.MORGEN -> LocalTime.of(9, 0)
            Tid.DAG -> LocalTime.of(16, 0)
            else -> null
        }

    private fun tekst(deler: List<String>) = deler.joinToString(", ")

    /** Poeng for en vane som ble gjort [dato] (ingen tidlig-bonus: samme poeng uansett klokkeslett, Elisabeth 21.12.2026) – regnet på data etter avkryssingen. Null = ingen poeng. */
    fun vane(d: Data, v: Vane, dato: LocalDate, idag: LocalDate, naa: LocalTime): Poeng? {
        if (v.utenMaal || dato != idag) return null
        var p = 1
        val deler = mutableListOf("gjort i dag")
        if (v.frekvens != Frekvens.PER_UKE) {
            val rekke = d.rekke(v, dato)
            MILEPAELER[rekke]?.let { p += it; deler += "$rekke dager på rad" }
        }
        val pause = (1..7).none { d.gjort(v, dato.minusDays(it.toLong())) } && !v.opprettet.isAfter(dato.minusDays(LANG_PAUSE.toLong()))
        if (pause) { p += IGJEN_BONUS; deler += "endelig igjen" }
        return Poeng(dato, p, tekst(deler), v.navn)
    }

    /** Poeng for en oppgave som ble krysset av [idag]. Oppgaver gir alltid minst 1 poeng, også etter fristen (Elisabeth 21.12.2026). Tidlig = +1, over en uke forsinket = «endelig»-bonus. */
    fun oppgave(o: Oppgave, idag: LocalDate): Poeng? {
        val dl = o.frist ?: o.planlagt
        val forsinket = dl != null && idag.isAfter(dl)
        var p = 0
        val deler = mutableListOf<String>()
        if (!forsinket) { p += 1; deler += "gjort i tide" } else { p += 1; deler += "gjort" }
        if (dl != null && idag.isBefore(dl)) { p += 1; deler += "tidlig" }
        if (dl != null && java.time.temporal.ChronoUnit.DAYS.between(dl, idag) >= 7) { p += IGJEN_BONUS; deler += "endelig gjort" }
        return Poeng(idag, p, tekst(deler), o.tittel)
    }

    /** Oppdaterer poengene etter at en vane ble endret en dag. Fjernes haken, trekkes poengene tilbake. */
    fun etterVane(gammel: Data, ny: Data, vaneId: String, dato: LocalDate, idag: LocalDate, naa: LocalTime): Data {
        val v = ny.vaner.firstOrNull { it.id == vaneId } ?: return ny
        val p = ny.poeng.toMutableMap()
        val nokkel = "v:$vaneId:$dato"
        val gjortNaa = ny.gjort(v, dato)
        if (gjortNaa && !gammel.gjort(v, dato)) vane(ny, v, dato, idag, naa)?.let { p[nokkel] = it }
        else if (!gjortNaa) p.remove(nokkel)
        ny.rutineFor(vaneId)?.let { r ->
            val rk = "r:${r.id}:$dato"
            val vaner = ny.vanerI(r).filter { ny.telles(it, dato) && (ny.forfaller(it, dato) || ny.gjort(it, dato)) }
            val ferdig = vaner.size >= 2 && vaner.all { ny.gjort(it, dato) }
            if (ferdig && dato == idag && rk !in p) p[rk] = Poeng(dato, RUTINE_BONUS, "hele rutinen gjort", r.navn)
            else if (!ferdig) p.remove(rk)
        }
        return ny.copy(poeng = p)
    }

    /** Etterbetaling (Elisabeth 22.12.2026): ferdige oppgaver fra de siste 7 dagene som står uten poeng (avkrysset før oppgaver alltid ga poeng) får poengene sine nå. */
    fun etterbetal(d: Data, idag: LocalDate): Data {
        val mangler = d.oppgaver.filter { o ->
            o.gjort && "o:${o.id}" !in d.poeng &&
                !(o.frist ?: o.planlagt ?: o.opprettet).isBefore(idag.minusDays(7))
        }
        val p = d.poeng.toMutableMap()
        mangler.forEach { o -> oppgave(o, idag)?.let { p["o:${o.id}"] = it } }
        // Underoppgaver ga 1 poeng per gruppe i 0.9.7–0.9.15, ikke 1 per underoppgave som hun ble lovet 19.12. Rettes her, med datoen poenget ble tjent.
        d.oppgaver.forEach { delstegPoeng(p, it, idag) }
        return if (p == d.poeng) d else d.copy(poeng = p)
    }

    /** Oppdaterer poengene etter at en oppgave ble krysset av eller fikk haken fjernet. */
    fun etterOppgave(gammel: Data, ny: Data, id: String, idag: LocalDate): Data {
        val o = ny.oppgaver.firstOrNull { it.id == id } ?: return ny
        val var0 = gammel.oppgaver.firstOrNull { it.id == id }?.gjort == true
        val p = ny.poeng.toMutableMap()
        if (o.gjort && !var0) oppgave(o, idag)?.let { p["o:$id"] = it }
        else if (!o.gjort) p.remove("o:$id")
        delstegPoeng(p, o, idag)
        return ny.copy(poeng = p)
    }

    /** Poeng for underoppgaver: 1 poeng per underoppgave, utbetalt når [Oppgave.delPoeng] av dem er gjort (3 gjort med 3 = 3 poeng, 6 = 6),
     *  og for resten når oppgaven krysses av (lovet Elisabeth 19.12.2026, rettet 22.12.2026). Regnes på nytt: fjernes haken, trekkes poeng
     *  tilbake. Allerede tjente poeng beholder datoen sin. Nøkler «s:<oppgave>:<nr>» og «s:<oppgave>:rest». */
    private fun delstegPoeng(p: MutableMap<String, Poeng>, o: Oppgave, idag: LocalDate) {
        val for0 = p.filterKeys { it.startsWith("s:${o.id}:") }
        for0.keys.forEach { p.remove(it) }
        if (o.delPoeng <= 0) return
        for (k in 1..(o.delGjort / o.delPoeng)) {
            val nokkel = "s:${o.id}:$k"
            p[nokkel] = Poeng(for0[nokkel]?.dato ?: idag, o.delPoeng, "${o.delPoeng} underoppgaver gjort", o.tittel)
        }
        val rest = o.delGjort % o.delPoeng
        if (o.gjort && rest > 0) {
            val nokkel = "s:${o.id}:rest"
            p[nokkel] = Poeng(for0[nokkel]?.dato ?: p["o:${o.id}"]?.dato ?: idag, rest, "$rest ${if (rest == 1) "underoppgave" else "underoppgaver"} til gjort", o.tittel)
        }
    }

    fun etterDelsteg(ny: Data, id: String, idag: LocalDate): Data {
        val o = ny.oppgaver.firstOrNull { it.id == id } ?: return ny
        val p = ny.poeng.toMutableMap()
        delstegPoeng(p, o, idag)
        return ny.copy(poeng = p)
    }

    /** Teksten i meldingen når hun har tjent poeng, f.eks. «+3 poeng: Vann (gjort i dag, tidlig)». Tom hvis ingen nye. */
    fun melding(gammel: Data, ny: Data): String {
        val nye = ny.poeng.filter { (k, p) -> gammel.poeng[k] != p }.values.toList()
        if (nye.isEmpty()) return ""
        val sum = nye.sumOf { it.p }
        return "+$sum poeng: " + nye.joinToString("; ") { "${it.navn} (${it.tekst})" }
    }
}
