package no.sparhell.mat

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import no.sparhell.felles.nettKall
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate

/** Vann og kaffe en dag, fra Vaner. Null = ikke logget eller finnes ikke. */
data class Drikke(val vannMl: Int? = null, val kaffe: Int? = null)
/** Plagene i Symptomer: hvilke dager hver av dem er logget. Bare lest når hun har slått koblingen på. */
data class Plage(val navn: String, val dager: Set<LocalDate>)

/** Det Mat leser fra de andre appene hennes (samme konto). Leser bare, skriver aldri. */
object Kilder {
    val drikke = MutableStateFlow<Map<LocalDate, Drikke>>(emptyMap())
    val plager = MutableStateFlow<List<Plage>?>(null)
    val kosthold = MutableStateFlow<String?>(null)
    private var sist = 0L

    fun glem() { sist = 0L; drikke.value = emptyMap(); plager.value = null; kosthold.value = null }

    private fun mlPerEnhet(enhet: String): Int = when (enhet.trim().lowercase()) { "dl" -> 100; "l", "liter" -> 1000; "ml" -> 1; else -> 250 }

    /** Teller-vanene med «vann» og «kaffe» i navnet. −1 i Vaner betyr «hoppet over» og regnes som ukjent. */
    fun tolkVaner(data: JSONObject): Map<LocalDate, Drikke> {
        val vaner = data.optJSONArray("vaner") ?: return emptyMap()
        val logg = data.optJSONObject("logg") ?: return emptyMap()
        val teller = (0 until vaner.length()).mapNotNull { vaner.optJSONObject(it) }.filter { it.optString("type") == "TELL" }
        fun dager(navn: String): Pair<JSONObject, Map<LocalDate, Int>>? = teller.firstOrNull { navn in it.optString("navn").lowercase() }?.let { v ->
            val o = logg.optJSONObject(v.optString("id")) ?: JSONObject()
            v to o.keys().asSequence().filter { o.optInt(it, -1) >= 0 }.mapNotNull { k -> runCatching { LocalDate.parse(k) to o.optInt(k) }.getOrNull() }.toMap()
        }
        val vann = dager("vann"); val kaffe = dager("kaffe")
        return ((vann?.second?.keys ?: emptySet()) + (kaffe?.second?.keys ?: emptySet())).associateWith { d ->
            Drikke(vann?.let { (v, m) -> m[d]?.let { it * mlPerEnhet(v.optString("enhet")) } }, kaffe?.second?.get(d))
        }
    }

    fun tolkSymptomer(data: JSONObject): List<Plage> {
        val s = data.optJSONArray("symptomer") ?: return emptyList()
        val h = data.optJSONArray("hendelser") ?: JSONArray()
        val dager = mutableMapOf<String, MutableSet<LocalDate>>()
        for (i in 0 until h.length()) h.optJSONObject(i)?.takeIf { !it.optBoolean("slettet") }?.let { o ->
            runCatching { Instant.parse(o.getString("start")).dato() }.getOrNull()?.let { dager.getOrPut(o.optString("symptomId")) { mutableSetOf() } += it }
        }
        return (0 until s.length()).mapNotNull { s.optJSONObject(it) }.filter { !it.optBoolean("slettet") }
            .map { Plage(it.optString("navn"), dager[it.optString("id")] ?: emptySet()) }.filter { it.navn.isNotBlank() }
    }

    /** Høyst hvert tiende minutt, ikke ved hver gjenåpning. */
    suspend fun hent(ctx: Context, tving: Boolean = false) {
        if (!Lager.last(ctx).inn.symptomerPa) plager.value = null
        if (!tving && System.currentTimeMillis() - sist < 10 * 60_000) return
        suspend fun data(sti: String): JSONObject? = nettKall(ctx, "GET", sti)?.takeIf { it.ok }?.let { s -> runCatching { JSONArray(s.tekst).optJSONObject(0) }.getOrNull() }
        no.sparhell.felles.Konto.token(ctx) ?: return
        sist = System.currentTimeMillis()
        data("/rest/v1/vaner_data?select=data")?.optJSONObject("data")?.let { drikke.value = tolkVaner(it) }
        kosthold.value = data("/rest/v1/trening_data?select=navn:data->regler->>kostholdNavn&app=eq.hard75")?.let { o -> if (o.isNull("navn")) null else o.optString("navn").takeIf { it.isNotBlank() } }
        // Symptomer leses bare når hun har slått koblingen på.
        if (Lager.last(ctx).inn.symptomerPa) data("/rest/v1/trening_data?select=data&app=eq.symptomer")?.optJSONObject("data")?.let { d ->
            if (Lager.last(ctx).inn.symptomerPa) plager.value = tolkSymptomer(d)
        }
    }
}

/** Mønstrene regnes ut på telefonen. */
object Analyse {
    /** Snitt per dag med logg (dager uten logg teller ikke). */
    fun snitt(d: Data, n: Naering, idag: LocalDate, dager: Int): Double? = dagerMedLogg(d, idag, dager).takeIf { it.isNotEmpty() }?.let { l -> l.sumOf { d.sum(it, n) } / l.size }
    fun dagerMedLogg(d: Data, idag: LocalDate, dager: Int): Set<LocalDate> = d.logget.map { it.tid.dato() }.filter { it > idag.minusDays(dager.toLong()) && it <= idag }.toSet()

    fun oftest(d: Data, idag: LocalDate): List<Pair<String, Int>> = d.logget.filter { it.tid.dato() > idag.minusDays(30) }
        .flatMap { m -> m.alleVarer.map { it.navn.trim() }.distinctBy { it.lowercase() } }.groupBy { it.lowercase() }.values
        .map { it.first() to it.size }.sortedWith(compareByDescending<Pair<String, Int>> { it.second }.thenBy { it.first }).take(8)

    const val MIN_DAGER = 20
    const val MIN_MED = 5
    /** Dager med maten og plagen av dager med maten, og det samme for dagene uten maten. */
    data class Sammen(val mat: String, val medPlage: Int, val med: Int, val utenPlage: Int, val uten: Int)

    /** Null = for tidlig. Sortert etter hvor ofte hun spiser maten, ikke etter forskjellen, så ingenting pekes ut som en årsak. */
    fun sammen(d: Data, p: Plage, idag: LocalDate): List<Sammen>? {
        val dager = dagerMedLogg(d, idag, 90)
        if (dager.size < MIN_DAGER || p.dager.none { it in dager }) return null
        val mat = mutableMapOf<String, Pair<String, MutableSet<LocalDate>>>()
        d.logget.filter { it.tid.dato() in dager }.forEach { m -> m.alleVarer.forEach { v -> mat.getOrPut(v.navn.trim().lowercase()) { v.navn.trim() to mutableSetOf() }.second += m.tid.dato() } }
        return mat.values.filter { it.second.size >= MIN_MED && dager.size - it.second.size >= MIN_MED }.sortedByDescending { it.second.size }.take(6).map { (navn, med) ->
            val uten = dager - med
            Sammen(navn, med.count { it in p.dager }, med.size, uten.count { it in p.dager }, uten.size)
        }
    }
}
