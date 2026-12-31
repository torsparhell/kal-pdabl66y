package no.sparhell.e3

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import no.sparhell.felles.Konto
import no.sparhell.felles.nettKall
import org.json.JSONArray
import org.json.JSONObject
import java.net.URLEncoder
import java.time.Instant
import java.time.LocalDate

/** Poengsaldo som tekst, med ekte minustegn (som i Vaner). */
fun saldoTekst(p: Int): String = if (p < 0) "−${-p}" else "$p"

/**
 * Langtidspoengene fra Vaner (samme konto). Saldoen regnes likt som i Vaner: alt som er tjent, minus belønninger brukt av langtidspoengene.
 * Brukes et ønske som belønning, legges trekket i den samme lista i Vaner («brukt»), så saldoen er lik i begge appene og kan angres.
 * Uten nett venter trekket på telefonen. Hvert trekk har sin egen id, så det aldri trekkes to ganger.
 */
object Vaner {
    /** Saldoen, med trekk som ikke er kommet fram ennå. Null = ikke hentet, eller hun bruker ikke poeng i Vaner. */
    val poeng = MutableStateFlow<Int?>(null)
    /** Kontoen har svart, men har ingen data fra Vaner. */
    val finnesIkke = MutableStateFlow(false)
    private val laas = Mutex()
    private val prefsLaas = Any()

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("vaner", Context.MODE_PRIVATE)
    private fun lesJson(ctx: Context, k: String) = prefs(ctx).getString(k, null)?.let { runCatching { JSONObject(it) }.getOrNull() } ?: JSONObject()
    private fun venter(ctx: Context, id: String) = lesJson(ctx, "venter-$id")
    fun venterNoe(ctx: Context, id: String) = venter(ctx, id).length() > 0

    private fun brukt(data: JSONObject): List<JSONObject> = data.optJSONArray("brukt")?.let { a -> (0 until a.length()).mapNotNull { a.optJSONObject(it) } } ?: emptyList()

    /** Alt som er tjent minus alt som er brukt av langtidspoengene (Data.langPoeng i Vaner). */
    fun saldo(data: JSONObject): Int {
        val tjent = data.optJSONObject("poeng")?.let { p -> p.keys().asSequence().sumOf { k -> p.optJSONObject(k)?.optInt("p") ?: 0 } } ?: 0
        return tjent - brukt(data).filter { it.optString("type") == "LANG" }.sumOf { it.optInt("pris") }
    }

    /** Vaners data med trekket lagt inn (inn = true) eller tatt ut. Tidsstempelet er det Vaner bruker når den slår sammen to telefoner. */
    fun medTrekk(data: JSONObject, id: String, t: JSONObject, naa: String): JSONObject {
        val ny = JSONObject(data.toString())
        val rest = brukt(ny).filter { it.optString("id") != id }
        val med = if (t.getBoolean("inn")) rest + JSONObject().put("id", id).put("dato", t.getString("dato")).put("navn", t.getString("navn")).put("pris", t.getInt("pris")).put("type", "LANG") else rest
        ny.put("brukt", JSONArray(med))
        (ny.optJSONObject("tider") ?: JSONObject().also { ny.put("tider", it) }).put("b:$id", naa)
        return ny
    }

    /** Husker det kontoen sist svarte (bare saldoen og id-ene til trekkene), så tallet er der også uten nett. */
    private fun husk(ctx: Context, id: String, data: JSONObject) {
        prefs(ctx).edit().putString("sist-$id", JSONObject().put("saldo", saldo(data)).put("ider", JSONArray(brukt(data).map { it.optString("id") })).toString()).commit()
    }

    /** Regner ut saldoen som vises, av det kontoen sist svarte og det som venter. */
    fun vis(ctx: Context) = synchronized(prefsLaas) {
        val id = Konto.id(ctx)
        val sist = id?.let { lesJson(ctx, "sist-$it") }
        if (id == null || sist == null || !sist.has("saldo")) { poeng.value = null; return@synchronized }
        val ider = sist.optJSONArray("ider")?.let { a -> (0 until a.length()).map { a.getString(it) }.toSet() } ?: emptySet()
        val v = venter(ctx, id)
        poeng.value = sist.getInt("saldo") + v.keys().asSequence().sumOf { k ->
            val t = v.getJSONObject(k)
            when { t.getBoolean("inn") && k !in ider -> -t.getInt("pris"); !t.getBoolean("inn") && k in ider -> t.getInt("pris"); else -> 0 }
        }
    }

    private fun legg(ctx: Context, brukId: String, inn: Boolean, navn: String, pris: Int) {
        val id = Konto.id(ctx) ?: return
        synchronized(prefsLaas) {
            val v = venter(ctx, id)
            v.put(brukId, JSONObject().put("inn", inn).put("dato", Klokke.idag().toString()).put("navn", navn).put("pris", pris))
            prefs(ctx).edit().putString("venter-$id", v.toString()).commit()
        }
        vis(ctx)
    }

    fun trekk(ctx: Context, brukId: String, navn: String, pris: Int) = legg(ctx, brukId, true, navn, pris)
    fun giTilbake(ctx: Context, brukId: String, pris: Int) = legg(ctx, brukId, false, "", pris)

    /** Raden i kontoen. Null når den ikke kunne leses. */
    private suspend fun les(ctx: Context): Pair<JSONObject?, String>? {
        val s = nettKall(ctx, "GET", "/rest/v1/vaner_data?select=data,oppdatert") ?: return null
        if (!s.ok) return null
        val a = runCatching { JSONArray(s.tekst) }.getOrNull() ?: return null
        val rad = a.optJSONObject(0) ?: return null to ""
        return (rad.optJSONObject("data") ?: return null) to rad.optString("oppdatert")
    }

    suspend fun hent(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        sendVentende(ctx)
        val (data, _) = laas.withLock { les(ctx) } ?: return
        if (Konto.id(ctx) != id) return
        finnesIkke.value = data == null
        if (data != null) synchronized(prefsLaas) { husk(ctx, id, data) }
        vis(ctx)
    }

    /** Legger trekkene som venter, inn i Vaner. Skriver bare når raden er uendret siden den ble lest, ellers leses den på nytt. */
    suspend fun sendVentende(ctx: Context): Boolean = laas.withLock {
        val id = Konto.id(ctx) ?: return@withLock false
        repeat(3) {
            val v = synchronized(prefsLaas) { venter(ctx, id) }
            if (v.length() == 0) return@withLock true
            val (data, oppdatert) = les(ctx) ?: return@withLock false
            if (Konto.id(ctx) != id) return@withLock false
            // Ingen data i Vaner: da finnes det heller ingen poeng å trekke fra.
            if (data == null) { synchronized(prefsLaas) { prefs(ctx).edit().remove("venter-$id").commit() }; return@withLock true }
            val naa = Instant.now().toString()
            val finnes = brukt(data).map { it.optString("id") }.toSet()
            var ny: JSONObject = data
            // Bare det som faktisk endrer noe: kom det fram forrige gang uten at telefonen fikk svar, skrives det ikke igjen.
            for (k in v.keys()) if (v.getJSONObject(k).getBoolean("inn") != (k in finnes)) ny = medTrekk(ny, k, v.getJSONObject(k), naa)
            if (ny !== data) {
                val s = nettKall(ctx, "PATCH", "/rest/v1/vaner_data?select=oppdatert&user_id=eq.$id&oppdatert=eq." + URLEncoder.encode(oppdatert, "UTF-8"),
                    JSONObject().put("data", ny).put("oppdatert", naa).toString(), mapOf("Prefer" to "return=representation")) ?: return@withLock false
                if (!s.ok) {
                    if (s.kode > 0) no.sparhell.felles.Feillogg.logg(ctx, "Vaner.sendVentende", "Trekket kom ikke til Vaner (HTTP ${s.kode})")
                    return@withLock false
                }
                if (runCatching { JSONArray(s.tekst).length() }.getOrDefault(0) == 0) return@repeat // endret imens
            }
            synchronized(prefsLaas) {
                husk(ctx, id, ny)
                // Har hun angret mens det ble sendt, står den nye endringen igjen til neste runde.
                val na = venter(ctx, id)
                for (k in v.keys()) if (na.optJSONObject(k)?.toString() == v.getJSONObject(k).toString()) na.remove(k)
                prefs(ctx).edit().putString("venter-$id", na.toString()).commit()
            }
            vis(ctx)
        }
        !venterNoe(ctx, id)
    }

    fun glem(ctx: Context, id: String?) {
        if (id != null) prefs(ctx).edit().remove("venter-$id").remove("sist-$id").commit()
        poeng.value = null; finnesIkke.value = false
    }
}

/** Det 75 Hard vet: når rundene startet, og hvilke dager som er fullført. */
data class Hard(val start: LocalDate?, val tidligere: Set<LocalDate>, val lengde: Int, val fullfort: Set<LocalDate>) {
    /** Dager på rad akkurat nå. Er ikke dagen i dag fullført ennå, teller rekka til og med i går. */
    fun paRad(idag: LocalDate): Int {
        val s = start ?: return 0
        var d = if (idag in fullfort) idag else idag.minusDays(1)
        var n = 0
        while (!d.isBefore(s) && d in fullfort) { n++; d = d.minusDays(1) }
        return n
    }

    /** Dag nummer i runden, null før start og etter siste dag. */
    fun dagNr(idag: LocalDate): Int? = start?.let { (java.time.temporal.ChronoUnit.DAYS.between(it, idag) + 1).toInt() }?.takeIf { it in 1..lengde }

    /** Har hun hatt [maal] dager på rad siden kravet ble satt? Det hun har nådd, mister hun ikke om rekka brytes etterpå. */
    fun naadd(maal: Int, fra: LocalDate, idag: LocalDate): Boolean {
        val starter = tidligere + setOfNotNull(start)
        var d = fullfort.minOrNull() ?: return false
        var n = 0
        while (!d.isAfter(idag)) {
            if (d in starter) n = 0
            n = if (d in fullfort) n + 1 else 0
            if (n >= maal && !d.isBefore(fra.minusDays(1))) return true
            d = d.plusDays(1)
        }
        return false
    }
}

/** Dagene på rad fra 75 Hard (samme konto, bare lesing). */
object Hard75 {
    val hard = MutableStateFlow<Hard?>(null)
    val finnesIkke = MutableStateFlow(false)
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("hard75", Context.MODE_PRIVATE)

    /** Samme regler som Dag.fullfort i 75 Hard. */
    fun tolk(o: JSONObject): Hard {
        val r = o.optJSONObject("regler") ?: JSONObject()
        val liter = r.optDouble("vannLiter", 2.5).let { if (Math.abs(it - 3.8) < 0.001) 2.5 else Math.round(it * 4) / 4.0 }
        val vann = (liter * 1000).toInt(); val sider = r.optInt("sider", 10); val okter = r.optInt("okter", 2)
        fun dato(s: String) = runCatching { LocalDate.parse(s) }.getOrNull()
        val ok = mutableSetOf<LocalDate>()
        o.optJSONObject("dager")?.let { dager ->
            for (k in dager.keys()) {
                val d = dager.optJSONObject(k) ?: continue
                val gjort = d.optJSONArray("okter") ?: JSONArray()
                if ((!r.optBoolean("kosthold", true) || d.optBoolean("kosthold")) && (!r.optBoolean("alkohol", true) || d.optBoolean("ingenAlkohol")) &&
                    (0 until okter).all { gjort.optBoolean(it) } && (vann <= 0 || d.optInt("vannMl") >= vann) && (sider <= 0 || d.optInt("sider") >= sider) &&
                    (!r.optBoolean("bilde", true) || d.optBoolean("bilde"))
                ) dato(k)?.let { ok += it }
            }
        }
        val tidligere = o.optJSONArray("tidligere")?.let { a -> (0 until a.length()).mapNotNull { dato(a.optString(it)) }.toSet() } ?: emptySet()
        return Hard(dato(o.optString("start")), tidligere, r.optInt("dager", 75), ok)
    }

    private fun tilJson(h: Hard) = JSONObject().put("start", h.start?.toString() ?: "").put("tidligere", JSONArray(h.tidligere.map { it.toString() }))
        .put("lengde", h.lengde).put("fullfort", JSONArray(h.fullfort.map { it.toString() }))
    private fun fraJson(o: JSONObject): Hard {
        fun datoer(k: String) = o.getJSONArray(k).let { a -> (0 until a.length()).map { LocalDate.parse(a.getString(it)) }.toSet() }
        return Hard(o.getString("start").takeIf { it.isNotEmpty() }?.let { LocalDate.parse(it) }, datoer("tidligere"), o.getInt("lengde"), datoer("fullfort"))
    }

    /** Det som sist ble hentet, så tallet er der også uten nett. */
    fun vis(ctx: Context) {
        hard.value = Konto.id(ctx)?.let { prefs(ctx).getString("sist-$it", null) }?.let { runCatching { fraJson(JSONObject(it)) }.getOrNull() }
    }

    suspend fun hent(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        val s = nettKall(ctx, "GET", "/rest/v1/trening_data?select=data&app=eq.hard75") ?: return
        if (!s.ok || Konto.id(ctx) != id) return
        val a = runCatching { JSONArray(s.tekst) }.getOrNull() ?: return
        val data = a.optJSONObject(0)?.optJSONObject("data")
        finnesIkke.value = data == null
        if (data == null) { prefs(ctx).edit().remove("sist-$id").commit(); hard.value = null; return }
        val h = runCatching { tolk(data) }.getOrNull() ?: return
        prefs(ctx).edit().putString("sist-$id", tilJson(h).toString()).commit()
        hard.value = h
    }

    fun glem(ctx: Context, id: String?) {
        if (id != null) prefs(ctx).edit().remove("sist-$id").commit()
        hard.value = null; finnesIkke.value = false
    }
}

/** Er belønningen klar? Begge kravene må være nådd når hun har satt begge. */
fun Onske.klar(poengNaa: Int?, h: Hard?, idag: LocalDate): Boolean {
    if (!erBelonning || fatt != null) return false
    val p = poeng?.let { poengNaa != null && poengNaa >= it } ?: true
    val d = dager?.let { h != null && h.naadd(it, dagerFra ?: idag, idag) } ?: true
    return p && d
}
