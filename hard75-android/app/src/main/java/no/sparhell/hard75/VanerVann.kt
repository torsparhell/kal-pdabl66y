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
        (data.optJSONObject("logg")?.optJSONObject(k.vaneId)?.optInt(dato.toString(), 0) ?: 0).coerceAtLeast(0) * k.mlPerEnhet // -1 = hoppet over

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
        if (venter(ctx).has(dato.toString())) return // hennes siste endring er ikke kommet fram til Vaner ennå
        if (System.currentTimeMillis() - (senket[dato] ?: 0L) < 15_000) return
        if (vanerMl > Lager.last(ctx).dag(dato).vannMl) Lager.settDag(ctx, dato) { it.copy(vannMl = maxOf(it.vannMl, vanerMl)) }
    }

    // --- Vann som ikke er kommet fram til Vaner ennå (uten nett) ---
    // Før ble vann lagt inn uten nett aldri skrevet til Vaner, og «Angre» uten nett ble løftet opp igjen (22.12.2026).
    // For hver dag: «ml» = vannet i 75 Hard, «endring» = det som er lagt til eller trukket fra siden sist det kom fram.

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("vaner-vann", Context.MODE_PRIVATE)
    private fun venter(ctx: Context): JSONObject =
        Konto.id(ctx)?.let { id -> prefs(ctx).getString("venter-$id", null) }?.let { runCatching { JSONObject(it) }.getOrNull() } ?: JSONObject()
    private val venteLaas = Any()
    private fun endreVenter(ctx: Context, f: (JSONObject) -> Unit) = synchronized(venteLaas) {
        val id = Konto.id(ctx) ?: return@synchronized
        val v = venter(ctx); f(v)
        prefs(ctx).edit().putString("venter-$id", v.toString()).apply()
    }
    fun glem(ctx: Context, id: String) { prefs(ctx).edit().remove("venter-$id").apply() }

    /** Husker at vannet for dagen ble endret fra [fra] til [ml]. Kalles før [sendVentende]. */
    fun husk(ctx: Context, dato: LocalDate, fra: Int, ml: Int) = endreVenter(ctx) { v ->
        val g = v.optJSONObject(dato.toString())
        v.put(dato.toString(), JSONObject().put("ml", ml).put("endring", (g?.optInt("endring") ?: 0) + ml - fra)
            .apply { g?.optString("sendt")?.takeIf { it.isNotBlank() }?.let { put("sendt", it).put("sendtEndring", g.optInt("sendtEndring")) } })
    }

    /**
     * Ny mengde i Vaner. Legger hun til, legges det oppå det Vaner har (og aldri under det 75 Hard viser). Trekker hun fra, trekkes bare
     * det fra. Før ble Vaner satt til 75 Hards tall, så vann logget i Vaner uten at 75 Hard visste om det, forsvant.
     */
    fun nyMengde(vanerMl: Int, ml: Int, endring: Int, mlPerEnhet: Int): Int {
        fun hele(x: Int) = ceil(maxOf(x, 0).toDouble() / mlPerEnhet).toInt() * mlPerEnhet
        val foer = ml - endring
        return when {
            endring == 0 -> vanerMl
            vanerMl - foer in 0 until mlPerEnhet -> hele(ml) // de var like (på avrunding nær): Vaner får det 75 Hard viser
            endring > 0 -> hele(maxOf(vanerMl + endring, ml))
            vanerMl < foer -> minOf(vanerMl, hele(ml))
            else -> maxOf(vanerMl + endring, 0) / mlPerEnhet * mlPerEnhet
        }
    }

    /** Vannet etter «Angre»: det som var før, eller – har Vaner lagt til noe imens – det som er der nå minus det hun angret. */
    fun etterAngre(naa: Int, foer: Int, lagtTil: Int): Int =
        if (naa - (foer + lagtTil) in 0 until (kobling.value?.mlPerEnhet ?: GLASS_ML)) foer else (naa - lagtTil).coerceAtLeast(0)

    /** Vaners rad: data og «oppdatert». Uten data når hun ikke har noen rad. Null når kontoen ikke kunne leses. */
    private class Rad(val data: JSONObject?, val oppdatert: String)

    private suspend fun lesRad(ctx: Context): Rad? {
        val (kode, tekst) = nettKall(ctx, "GET", "/rest/v1/vaner_data?select=data,oppdatert") ?: return null
        if (kode !in 200..299) return null
        val a = runCatching { JSONArray(tekst) }.getOrNull() ?: return null
        val rad = a.optJSONObject(0) ?: return Rad(null, "")
        return Rad(rad.optJSONObject("data") ?: return null, rad.optString("oppdatert"))
    }

    /** Henter Vaners vann for dagen. Kalles når I dag åpnes, når appen kommer tilbake og når Vaner endres (sanntid). */
    suspend fun hent(ctx: Context, dato: LocalDate): Boolean = hent(ctx, dato, dato)

    /** Henter Vaners vann for dagene fra–til. Sann når kontoen kunne leses (også når hun ikke har noen vannvane). */
    suspend fun hent(ctx: Context, fra: LocalDate, til: LocalDate): Boolean {
        sendVentende(ctx)
        return laas.withLock {
            val rad = lesRad(ctx) ?: return@withLock false
            val data = rad.data
            val k = data?.let { finnVane(it) }
            kobling.value = k
            if (data != null && k != null) generateSequence(fra) { it.plusDays(1) }.takeWhile { !it.isAfter(til) }.forEach { bruk(ctx, it, mlFor(data, k, it)) }
            true
        }
    }

    /** Skriver vannet som venter, til Vaner. Bare når raden ikke er endret imens; ellers les på nytt (høyst 3 forsøk per dag). Sann når ingenting venter. */
    suspend fun sendVentende(ctx: Context): Boolean = laas.withLock {
        val id = Konto.id(ctx) ?: return@withLock true
        for (dag in venter(ctx).keys().asSequence().toList()) {
            val dato = runCatching { LocalDate.parse(dag) }.getOrNull()
            if (dato == null) { endreVenter(ctx) { it.remove(dag) }; continue }
            var ferdig = false
            var forsok = 0
            while (!ferdig && forsok++ < 3) {
                val rad = lesRad(ctx) ?: return@withLock false
                val data = rad.data
                val k = data?.let { finnVane(it) }
                kobling.value = k
                if (data == null || k == null) { endreVenter(ctx) { it.remove(dag) }; break } // ingen vannvane i Vaner: ingenting å skrive
                val v = venter(ctx).optJSONObject(dag) ?: break
                val tid = data.optJSONObject("tider")?.optString("l:${k.vaneId}:$dag")
                // Forrige forsøk kom fram, men svaret ble borte: det skal ikke telles en gang til.
                val alt = if (v.optString("sendt").isNotBlank() && v.optString("sendt") == tid) v.optInt("sendtEndring") else 0
                val endring = v.optInt("endring") - alt
                val vanersMl = mlFor(data, k, dato)
                val nyMl = nyMengde(vanersMl, v.optInt("ml"), endring, k.mlPerEnhet)
                if (nyMl == vanersMl) { trekkFra(ctx, dag, v.optInt("endring")); ferdig = true; continue }
                // Alltid nyere enn raden, også når klokka på denne telefonen går sakte.
                val naa = maxOf(Instant.now(), no.sparhell.felles.lesTid(rad.oppdatert)?.plusMillis(1) ?: Instant.EPOCH).toString()
                endreVenter(ctx) { x -> x.optJSONObject(dag)?.put("sendt", naa)?.put("sendtEndring", v.optInt("endring")) }
                val body = JSONObject().put("data", medVerdi(data, k, dato, nyMl, naa)).put("oppdatert", naa).toString()
                val sti = "/rest/v1/vaner_data?user_id=eq.$id&oppdatert=eq." + URLEncoder.encode(rad.oppdatert, "UTF-8")
                val (kode, tekst) = nettKall(ctx, "PATCH", sti, body, mapOf("Prefer" to "return=representation")) ?: return@withLock false
                if (kode !in 200..299) return@withLock false
                if (runCatching { JSONArray(tekst).length() }.getOrDefault(0) > 0) { trekkFra(ctx, dag, v.optInt("endring")); ferdig = true }
            }
        }
        venter(ctx).length() == 0
    }

    /** [sendt] er kommet fram. La hun inn mer imens, venter bare resten. */
    private fun trekkFra(ctx: Context, dag: String, sendt: Int) = endreVenter(ctx) { v ->
        val x = v.optJSONObject(dag) ?: return@endreVenter
        val rest = x.optInt("endring") - sendt
        if (rest == 0) v.remove(dag) else v.put(dag, JSONObject().put("ml", x.optInt("ml")).put("endring", rest))
    }
}
