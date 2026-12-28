package no.sparhell.hjem.rn

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import no.sparhell.hjem.ApiFeil

/** Databasen, slik broen trenger den. Byttes ut i prøvene. */
interface RadNett {
    val innlogget: Boolean
    /** Radene med disse id-ene: id, data og updated_at. `id` er en betingelse, for eksempel «eq.x» eller «in.("a","b")». */
    suspend fun hent(id: String): List<Kart>
    /** Alt siden trenger. */
    suspend fun hentAlle(): List<Kart>
    /** Skriver uansett hva som står der. */
    suspend fun skriv(id: String, v: Any, tid: String)
    /** Skriver bare når raden er slik den var (`lest`), eller ikke finnes (null). false: noen kom imellom. */
    suspend fun skrivHvis(id: String, v: Any, tid: String, lest: String?): Boolean
    suspend fun slett(id: String)
}
/** Det som ligger på telefonen mellom gangene */
interface RadLager { fun les(): Kart?; fun skriv(v: Kart) }

/** Navnene på radene, som `VeggNokkel` og `RNBro` på iPhone */
object Rad {
    const val EGNE = "hjem.prove.rn."
    const val VALG = "hjem.rn.valg."
    const val KODE = "hjem.prove.rn"
    const val TILLATT = "hjem.tillatt"
    const val VEGG = EGNE + "vegg."
    const val INNHOLD = EGNE + "innhold."
    const val VEGGER = "hjem.vegger."
    /** Veggen som fantes før det kunne være flere */
    const val FORSTE = "gang"
    /** Hva Elisabeths profil kan bruke. Skrives bare fra iPhonen til Tor. */
    const val HENNES = VALG + "elisabeth"

    fun egen(id: String) = (id.startsWith(EGNE) || id.startsWith(VALG)) && id.length < 160
    /** Her slås endringer fra to skjermer sammen */
    fun flettes(id: String) = id.startsWith(VEGG) || id.startsWith(INNHOLD) || id.startsWith(EGNE + "lager.")
    fun vegg(vegg: String?, profil: String, oppsett: String) = VEGG + (vegg?.let { "$it." } ?: "") + profil + "." + oppsett
}

/**
 * Radene siden leser og skriver (hjem_innstillinger). Alt lagres på telefonen med en gang og sendes når den er på nett.
 * De samme reglene som `RNBro` på iPhone. Kalles bare på hovedtråden.
 */
class RNRader(
    private val nett: RadNett,
    private val lager: RadLager,
    private val scope: CoroutineScope,
    private val si: (Kart) -> Unit,
    private val logg: (String, String) -> Unit = { _, _ -> },
    private val iso: () -> String,
    private val feiltekst: (Exception) -> Pair<String, String>,
) {
    class Avvist(tekst: String) : Exception(tekst)

    private val r = LinkedHashMap<String, Any>()
    /** Endret her, ikke sendt ennå. Overlever at appen lukkes. */
    private val usendt = LinkedHashSet<String>()
    /** Det serveren sist hadde, så endringer fra to skjermer kan slås sammen */
    private val grunnlag = HashMap<String, Any>()
    private var sender = false
    /** Rader serveren har sagt nei til, med grunnen. De venter til de endres eller han prøver igjen; resten sendes. */
    private val avvist = LinkedHashMap<String, Kart>()
    /** Teller endringer her: en henting som gikk samtidig, kan ha lest det gamle */
    var endringer = 0; private set
    private val egneTider = ArrayDeque<String>()
    /** Radene er lest fra serveren siden appen startet */
    var lest = false; private set
    var etterRad: (String) -> Unit = {}

    val rader: Map<String, Any> get() = r
    val antallVenter get() = usendt.size

    init {
        lager.les()?.let { l ->
            Json.kart(l["rader"])?.forEach { (k, v) -> if (v != null) r[k] = v }
            (l["usendt"] as? List<*>)?.forEach { (it as? String)?.let(usendt::add) }
            Json.kart(l["grunnlag"])?.forEach { (k, v) -> if (v != null) grunnlag[k] = v }
        }
    }

    fun lagre() = lager.skriv(mapOf("rader" to LinkedHashMap(r), "usendt" to usendt.toList(), "grunnlag" to HashMap(grunnlag)))
    private fun merk(id: String) { endringer++; avvist.remove(id); usendt += id; lagre(); scope.launch { send() } }

    /** `grunn`: det siden så da endringen ble gjort. Kom det noe fra en annen skjerm imens, beholdes begge. */
    fun sett(id: String, v: Any, grunn: Any?) {
        val her = r[id]
        val ny = if (Rad.flettes(id) && grunn != null && her != null && grunn != her) slaaSammen(id, grunn, v, her) else null
        r[id] = ny ?: v
        if (ny != null) si(mapOf("type" to "rad", "id" to id, "v" to ny))
        merk(id)
    }
    fun slett(id: String) { r.remove(id); merk(id) }
    suspend fun proevIgjen() { avvist.clear(); send() }

    /** Fliser på en vegg slås sammen etter id, innhold felt for felt. null: formene passer ikke sammen. */
    private fun slaaSammen(id: String, g: Any?, m: Any, t: Any): Any? {
        val ml = Json.kartliste(m); val tl = Json.kartliste(t)
        if (ml != null && tl != null) return if (id.startsWith(Rad.VEGG)) Fletting.flettVegg(Json.kartliste(g), ml, tl) else null
        return Fletting.flett(Json.kart(g), Json.kart(m) ?: return null, Json.kart(t) ?: return null)
    }
    private fun nyTid(): String = iso().also { egneTider.addLast(it); while (egneTider.size > 30) egneTider.removeFirst() }

    suspend fun send() {
        if (sender) return
        if (!nett.innlogget) { if (usendt.isNotEmpty()) si(mapOf("type" to "ikkeLagret", "tekst" to "Hjemme er ikke logget inn", "kode" to "innlogging")); return }
        sender = true
        try {
            while (true) {
                val id = usendt.firstOrNull { it !in avvist } ?: run { avvist.values.firstOrNull()?.let(si); return }
                val v = r[id]
                try {
                    when {
                        v != null && Rad.flettes(id) -> { sendInnhold(id, v); if (avvist.isEmpty()) si(mapOf("type" to "lagret")); continue }
                        v != null -> nett.skriv(id, v, nyTid())
                        else -> nett.slett(id)
                    }
                    endringer++
                    // Endret igjen mens den ble sendt: da sendes den en gang til
                    if (v == r[id]) { usendt -= id; if (v == null) grunnlag.remove(id); lagre() }
                    if (avvist.isEmpty()) si(mapOf("type" to "lagret"))
                } catch (e: CancellationException) { throw e } catch (e: Exception) {
                    val (tekst, kode) = feiltekst(e)
                    val melding: Kart = mapOf("type" to "ikkeLagret", "tekst" to tekst, "kode" to kode)
                    if (e is ApiFeil && e.kode in 400..499 && e.kode !in listOf(401, 408, 409, 429)) { avvist[id] = melding; logg("vegg.rn.lagring", "$id: $kode"); continue }
                    si(melding)
                    if (e !is java.io.IOException) logg("vegg.rn.lagring", "$id: $kode")
                    return
                }
            }
        } finally { sender = false }
    }

    /** Leser det som ligger på serveren, slår sammen, og skriver bare hvis ingen har skrevet imens. */
    private suspend fun sendInnhold(id: String, mitt: Any) {
        repeat(5) {
            val rad = nett.hent("eq.$id").firstOrNull()
            val deres = Json.kart(rad?.get("data"))?.get("v")?.takeIf { it != org.json.JSONObject.NULL }
            // Uten kjent grunnlag for en vegg gjelder det som ses her, ellers kom flisene som er tatt bort, tilbake
            val ut = if (deres == null || (id.startsWith(Rad.VEGG) && grunnlag[id] == null)) mitt else slaaSammen(id, grunnlag[id], mitt, deres) ?: mitt
            if (!nett.skrivHvis(id, ut, nyTid(), rad?.get("updated_at") as? String)) return@repeat
            endringer++
            grunnlag[id] = ut
            val naa = r[id]
            if (naa == mitt) { usendt -= id; r[id] = ut } else if (naa != null) r[id] = slaaSammen(id, mitt, naa, ut) ?: naa   // sendes en gang til
            lagre()
            r[id]?.let { if (it != mitt && it != naa) si(mapOf("type" to "rad", "id" to id, "v" to it)) }
            return
        }
        throw ApiFeil(409, "Endret på en annen skjerm samtidig")
    }

    /** En rad fra serveren */
    fun ta(id: String, data: Any?, tid: String? = null) {
        if (tid != null && egneTider.any { sammeTid(it, tid) }) return
        val v = Json.kart(data)?.get("v") ?: return
        if (!Rad.egen(id) || id in usendt || v == org.json.JSONObject.NULL) return
        // Også når innholdet er likt: ellers bygger neste sammenslåing på noe serveren hadde før
        val nytt = Rad.flettes(id) && grunnlag[id] != v
        if (nytt) grunnlag[id] = v
        if (v == r[id]) { if (nytt) lagre(); return }
        r[id] = v
        lagre()
        si(mapOf("type" to "rad", "id" to id, "v" to v))
        etterRad(id)
    }
    private fun sammeTid(a: String, b: String) = a == b || runCatching { java.time.OffsetDateTime.parse(a).toInstant() == java.time.OffsetDateTime.parse(b).toInstant() }.getOrDefault(false)

    fun borte(id: String) {
        if (!Rad.egen(id) || id in usendt || r.remove(id) == null) return
        grunnlag.remove(id); lagre()
        si(mapOf("type" to "borte", "id" to id))
        etterRad(id)
    }

    /** Leser alt på nytt. `andre`: rader som ikke er sidens egne (veggene, koden, tilgangene). */
    suspend fun hentAlle(andre: (Map<String, Any?>) -> Unit) {
        if (!nett.innlogget) return
        val nr = endringer
        val alle = nett.hentAlle()
        // Noe ble endret her imens: svaret kan være eldre, og en ny flis ville blitt meldt som slettet
        if (nr != endringer) return
        val kart = LinkedHashMap<String, Any?>()
        for (x in alle) (x["id"] as? String)?.let { kart[it] = x["data"] }
        andre(kart.filterKeys { !Rad.egen(it) })
        for ((id, d) in kart) if (Rad.egen(id)) ta(id, d)
        for (id in r.keys.toList()) if (id !in kart) borte(id)
        lest = true
        send()
    }

    /** Veggene slik de er på serveren akkurat nå, så siden bygger på det som faktisk henger der. Uten nett: feiler. */
    suspend fun ferske(ider: List<String>): Kart {
        val ok = Regex("[A-Za-z0-9._-]+")
        if (ider.isEmpty() || ider.size > 12 || ider.any { !it.startsWith(Rad.VEGG) || it.length >= 120 || !ok.matches(it) }) throw Avvist("Ugyldig")
        send()
        if (ider.any { it in usendt }) throw Avvist("Fikk ikke sendt det som er endret her")
        val funnet = nett.hent(ider.joinToString(",", "in.(", ")") { "\"$it\"" }).associate { (it["id"] as? String ?: "") to it["data"] }
        return ider.associateWith { id ->
            val v = Json.kart(funnet[id])?.get("v")
            if (v != null) ta(id, funnet[id])
            v ?: org.json.JSONObject.NULL
        }
    }

    fun tomAlt() { r.clear(); avvist.clear(); usendt.clear(); grunnlag.clear(); egneTider.clear(); lest = false; endringer++; lagre() }
}
