package no.sparhell.hard75

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject
import java.net.URLEncoder
import java.time.Instant
import java.time.LocalDate
import kotlin.math.ceil
import no.sparhell.felles.Konto
import no.sparhell.felles.nettKall

/**
 * Vannet synkes med Vaner (Tor 14.12.2026): hun bruker samme konto. Finnes en teller-vane med «vann» i navnet,
 * vises vannet i 75 Hard som det største av 75 Hards egen logg og Vaners verdi, og vann lagt til i 75 Hard
 * skrives også til Vaner. Uten en slik vane virker vannet som før, uten feilmelding.
 */
object VanerVann {
    /** Vannvanen i Vaner: id og hvor mange ml én enhet er. */
    data class Kobling(val vaneId: String, val mlPerEnhet: Int, val navn: String)

    val kobling = MutableStateFlow<Kobling?>(null)
    private val laas = Mutex()

    fun mlPerEnhet(enhet: String): Int = when (enhet.trim().lowercase()) {
        "dl" -> 100
        "l", "liter" -> 1000
        "ml" -> 1
        else -> 250 // «glass», tomt og alt annet
    }

    /** Finner vannvanen i Vaners data (teller-vane med «vann» i navnet). */
    fun finnVane(data: JSONObject): Kobling? {
        val vaner = data.optJSONArray("vaner") ?: return null
        for (i in 0 until vaner.length()) {
            val v = vaner.optJSONObject(i) ?: continue
            if (v.optString("type") == "TELL" && v.optString("navn").contains("vann", ignoreCase = true)) {
                return Kobling(v.optString("id"), mlPerEnhet(v.optString("enhet")), v.optString("navn"))
            }
        }
        return null
    }

    /** Vaners vann for en dag, i ml (0 når ingenting er logget). */
    fun mlFor(data: JSONObject, k: Kobling, dato: LocalDate): Int =
        (data.optJSONObject("logg")?.optJSONObject(k.vaneId)?.optInt(dato.toString(), 0) ?: 0) * k.mlPerEnhet

    /** Vaners data med ny verdi for dagen (rundet opp til hele enheter) og tidsstempel for sammenslåing i Vaner. */
    fun medVerdi(data: JSONObject, k: Kobling, dato: LocalDate, ml: Int, naa: String): JSONObject {
        val ny = JSONObject(data.toString())
        val enheter = ceil(ml.toDouble() / k.mlPerEnhet).toInt()
        val logg = ny.optJSONObject("logg") ?: JSONObject().also { ny.put("logg", it) }
        val vane = logg.optJSONObject(k.vaneId) ?: JSONObject().also { logg.put(k.vaneId, it) }
        if (enheter <= 0) vane.remove(dato.toString()) else vane.put(dato.toString(), enheter)
        val tider = ny.optJSONObject("tider") ?: JSONObject().also { ny.put("tider", it) }
        tider.put("l:${k.vaneId}:$dato", naa)
        return ny
    }

    /** Løfter 75 Hards egen logg til Vaners verdi når Vaner har mer (så fullført-dager og Reisen stemmer). */
    /** Når hun selv har satt vannet ned (Angre), løftes det ikke tilbake før skrivingen til Vaner har rukket fram (gk 21.12.2026). */
    private val senket = java.util.concurrent.ConcurrentHashMap<LocalDate, Long>()
    fun senketLokalt(dato: LocalDate) { senket[dato] = System.currentTimeMillis() }

    fun bruk(ctx: Context, dato: LocalDate, vanerMl: Int) {
        if (System.currentTimeMillis() - (senket[dato] ?: 0L) < 15_000) return
        if (vanerMl > Lager.last(ctx).dag(dato).vannMl) Lager.settDag(ctx, dato) { it.copy(vannMl = maxOf(it.vannMl, vanerMl)) }
    }

    private suspend fun lesRad(ctx: Context): Pair<JSONObject, String>? {
        val (kode, tekst) = nettKall(ctx, "GET", "/rest/v1/vaner_data?select=data,oppdatert") ?: return null
        if (kode !in 200..299) return null
        val rad = runCatching { JSONArray(tekst).getJSONObject(0) }.getOrNull() ?: return null
        return rad.getJSONObject("data") to rad.optString("oppdatert")
    }

    /** Henter Vaners vann for dagen. Kalles når I dag åpnes, når appen kommer tilbake og når Vaner endres (sanntid). */
    suspend fun hent(ctx: Context, dato: LocalDate): Boolean = laas.withLock {
        val (data, _) = lesRad(ctx) ?: return@withLock false
        val k = finnVane(data)
        kobling.value = k
        if (k != null) bruk(ctx, dato, mlFor(data, k, dato))
        true
    }

    /** Skriver 75 Hards vann for dagen til Vaner. Bare når raden ikke er endret imens; ellers les på nytt (høyst 3 forsøk). */
    suspend fun skriv(ctx: Context, dato: LocalDate, ml: Int) = laas.withLock {
        val id = Konto.id(ctx) ?: return@withLock
        repeat(3) {
            val (data, oppdatert) = lesRad(ctx) ?: return@withLock
            val k = finnVane(data) ?: run { kobling.value = null; return@withLock }
            kobling.value = k
            val vanersMl = mlFor(data, k, dato)
            if (ceil(ml.toDouble() / k.mlPerEnhet).toInt() * k.mlPerEnhet == vanersMl) return@withLock
            // Alltid nyere enn raden, også når klokka på denne telefonen går sakte.
            val naa = maxOf(Instant.now(), no.sparhell.felles.lesTid(oppdatert)?.plusMillis(1) ?: Instant.EPOCH).toString()
            val body = JSONObject().put("data", medVerdi(data, k, dato, ml, naa)).put("oppdatert", naa).toString()
            val sti = "/rest/v1/vaner_data?user_id=eq.$id&oppdatert=eq." + URLEncoder.encode(oppdatert, "UTF-8")
            val (kode, tekst) = nettKall(ctx, "PATCH", sti, body, mapOf("Prefer" to "return=representation")) ?: return@withLock
            if (kode in 200..299 && runCatching { JSONArray(tekst).length() }.getOrDefault(0) > 0) return@withLock
        }
    }
}
