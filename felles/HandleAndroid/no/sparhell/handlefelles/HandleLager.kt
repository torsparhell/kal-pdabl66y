package no.sparhell.handlefelles

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.URLEncoder
import java.time.Instant
import java.util.UUID
import java.util.concurrent.TimeUnit

// Handle – den delte dagligvarelista for Android (Tor 21.12.2026, skisse 3A).
// Samme liste, samme data og samme oppførsel som felles/Handle/*.swift (HandleLager) og felles/HandleWeb/handle.js:
// tabellen hjem_liste med liste = 'handle', databasefunksjonen handle_varer, kø uten nett, angre i boblen nederst.
// Delt kildemappe for Handle for Android (handle-android/) og Hjem for Android (hjem-android/) – lag aldri en egen
// handleliste i en av appene.

/** Én vare på lista (en rad i hjem_liste). */
data class HandleVare(val id: String, val tekst: String, val done: Boolean, val doneAt: String?, val lagetAv: String?, val createdAt: String) {
    fun tilJson(): JSONObject = JSONObject().put("id", id).put("tekst", tekst).put("done", done)
        .put("done_at", doneAt ?: JSONObject.NULL).put("laget_av", lagetAv ?: JSONObject.NULL).put("created_at", createdAt)

    companion object {
        fun fra(o: JSONObject) = HandleVare(
            o.getString("id"), o.optString("tekst"), o.optBoolean("done", false),
            if (o.isNull("done_at")) null else o.optString("done_at"),
            if (o.isNull("laget_av")) null else o.optString("laget_av"),
            o.optString("created_at"),
        )
    }
}

/** En vare som er kjøpt før (fra databasefunksjonen handle_varer) – til «Pleier å kjøpe» og forslagene. */
data class HandleKjent(val tekst: String, val ganger: Int)

/** Det som står i angre-boblen nederst. */
data class HandleAngre(val handlet: Boolean, val vare: HandleVare)

/** Feilen i banneret øverst: hvilken tjeneste, feilkoden og hva som skjedde. */
data class HandleFeil(
    val tjeneste: String, val kode: String, val tekst: String,
    /** Endringer serveren avviste. «Prøv igjen» legger dem i køen på nytt. */
    val avvist: List<JSONObject> = emptyList(),
)

enum class LagtTil { NY, FANTES, TOM }

private class HandleHttpFeil(val kode: Int, melding: String) : Exception(melding)
private class HandleIkkeInnlogget : Exception("Ikke logget inn")

object HandleLager {
    private const val URL = "https://oqdjxiokzjepznvhbvkn.supabase.co"
    /** Den offentlige publishable-nøkkelen; tilgangen styres av innloggingen og RLS. */
    private const val KEY = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"
    private const val TABELL = "hjem_liste"
    private val JSON = "application/json".toMediaType()
    private val http = OkHttpClient.Builder().callTimeout(30, TimeUnit.SECONDS).build()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var prefs: SharedPreferences? = null

    /** Appens innlogging: gyldig tilgangsnøkkel, null = ikke logget inn. Kalles på en bakgrunnstråd og kan kaste IOException uten nett. */
    var tilgang: (() -> String?)? = null
    /** Hvem som bruker enheten («Tor» eller «Elisabeth») når appen rundt har sin egen innstilling (Hjem). */
    var hvemFraApp: (() -> String)? = null
    /** Kalles etter at en endring er lagret på enheten eller køen er sendt. */
    var etterEndring: (() -> Unit)? = null

    var varer by mutableStateOf(listOf<HandleVare>()); private set
    var kjente by mutableStateOf(listOf<HandleKjent>()); private set
    var handlet by mutableStateOf(listOf<HandleVare>()); private set
    var ventende by mutableStateOf(0); private set
    var oppdatert by mutableStateOf<Long?>(null); private set
    var lastet by mutableStateOf(false); private set
    var frakoblet by mutableStateOf<String?>(null); private set
    var feil by mutableStateOf<HandleFeil?>(null)
    var angre by mutableStateOf<HandleAngre?>(null); private set
    /** Innloggingen mangler eller er gått ut – appen viser «Logg inn» i hovedvinduet. */
    var utlogget by mutableStateOf(false)
    private var hvemLagret by mutableStateOf("Elisabeth")

    private val ko = mutableListOf<JSONObject>()
    private var sender = false
    private var endringsNr = 0
    private var angreJobb: Job? = null
    /** Når «Handlet» og tidligere kjøp sist ble hentet (de endres sjelden) */
    private var sistAlt = 0L

    val hvem: String get() = hvemFraApp?.invoke() ?: hvemLagret
    fun settHvem(v: String) { hvemLagret = v; prefs?.edit()?.putString("hvem", v)?.apply() }
    var rullTil: Int
        get() = prefs?.getInt("rull", 0) ?: 0
        set(v) { prefs?.edit()?.putInt("rull", v)?.apply() }
    /** Hvor langt inn i den øverste raden, så lista åpner nøyaktig der man slapp */
    var rullInn: Int
        get() = prefs?.getInt("rullInn", 0) ?: 0
        set(v) { prefs?.edit()?.putInt("rullInn", v)?.apply() }

    /** Leser det som er lagret på enheten. Kalles én gang ved oppstart. */
    @Synchronized
    fun init(c: Context) {
        if (prefs != null) return
        val p = c.applicationContext.getSharedPreferences("handle-lager", Context.MODE_PRIVATE)
        prefs = p
        HandleLenker.init(c.applicationContext.getSharedPreferences("handle-lenketitler", Context.MODE_PRIVATE))
        hvemLagret = p.getString("hvem", "Elisabeth") ?: "Elisabeth"
        try {
            val b = JSONObject(p.getString("buffer", null) ?: return)
            varer = liste(b.optJSONArray("varer")).map(HandleVare::fra)
            handlet = liste(b.optJSONArray("handlet")).map(HandleVare::fra)
            kjente = liste(b.optJSONArray("kjente")).map { HandleKjent(it.optString("tekst"), it.optInt("ganger")) }
            ko.clear(); ko.addAll(liste(b.optJSONArray("ko")))
            ventende = ko.size
            if (b.has("oppdatert")) { oppdatert = b.optLong("oppdatert"); lastet = true }
        } catch (e: Exception) {
            // Ødelagt buffer: start tomt, lista hentes på nytt
        }
    }

    private fun liste(a: JSONArray?): List<JSONObject> = if (a == null) emptyList() else (0 until a.length()).map { a.getJSONObject(it) }

    private fun lagre() {
        ventende = ko.size
        val b = JSONObject()
            .put("varer", JSONArray(varer.map { it.tilJson() }))
            .put("handlet", JSONArray(handlet.map { it.tilJson() }))
            .put("kjente", JSONArray(kjente.map { JSONObject().put("tekst", it.tekst).put("ganger", it.ganger) }))
            .put("ko", JSONArray(ko))
        oppdatert?.let { b.put("oppdatert", it) }
        prefs?.edit()?.putString("buffer", b.toString())?.apply()
    }

    // ---------- det skjermene viser ----------

    /** «Pleier å kjøpe»: de vanligste tidligere varene som ikke står på lista nå. */
    val pleier: List<HandleKjent>
        get() { val paa = varer.map { it.tekst.lowercase() }.toSet(); return kjente.filter { it.tekst.lowercase() !in paa }.take(3) }

    /** Forslag mens man skriver: tidligere varer som begynner med (eller inneholder) teksten og ikke står på lista. */
    fun forslag(sok: String): List<HandleKjent> {
        val s = sok.trim().lowercase()
        val paa = varer.map { it.tekst.lowercase() }.toSet()
        val ledige = kjente.filter { it.tekst.lowercase() !in paa }
        if (s.isEmpty()) return ledige.take(6)
        val starter = ledige.filter { it.tekst.lowercase().startsWith(s) }
        val inneholder = ledige.filter { !it.tekst.lowercase().startsWith(s) && it.tekst.lowercase().contains(s) }
        return (starter + inneholder).filter { it.tekst.lowercase() != s }.take(6)
    }

    /** «Melk, egg, kaffe og kattemat» – hele navn, aldri kuttet. Mer enn seks: de fem første «og 7 til». */
    fun varetekst(navn: List<String>): String {
        if (navn.isEmpty()) return ""
        // En lenke nevnes med det korte navnet, aldri hele adressen (Tor 30.12.2026)
        var d = listOf(HandleLenker.kortnavn(navn[0])) + navn.drop(1).map { midtISetning(HandleLenker.kortnavn(it)) }
        if (d.size > 6) d = d.take(5) + "${d.size - 5} til"
        return if (d.size == 1) d[0] else d.dropLast(1).joinToString(", ") + " og " + d.last()
    }

    /** Liten forbokstav midt i oppramsingen, men forkortelser beholdes («OLW-chips», «TV-pute», «C-vitamin»). */
    private fun midtISetning(navn: String): String {
        val resten = navn.takeWhile { !it.isWhitespace() }.drop(1)
        if (resten.startsWith("-") || resten.any { it.isUpperCase() }) return navn
        return navn.take(1).lowercase() + navn.drop(1)
    }

    val ventendeTekst: String get() = if (ventende == 1) "1 endring sendes når nettet er tilbake." else "$ventende endringer sendes når nettet er tilbake."

    // ---------- endringer: lagres på enheten med en gang og sendes når det er nett ----------

    private fun iKo(art: String, id: String, felter: JSONObject? = null) {
        glemAvvist(art, id)
        leggIKo(art, id, felter)
        lagre()
        etterEndring?.invoke()
        scope.launch { sendVentende() }
    }

    private fun leggIKo(art: String, id: String, felter: JSONObject?) {
        endringsNr++
        val sist = ko.indexOfLast { it.optString("id") == id }
        if (art == "oppdater" && sist >= 0 && ko[sist].optString("art") == "oppdater" && !(sist == 0 && sender)) {
            // Slås sammen med en ventende oppdatering av samme rad (bare siste verdi per felt sendes)
            val samlet = ko[sist].getJSONObject("felter")
            felter?.keys()?.forEach { k -> samlet.put(k, felter.get(k)) }
        } else if (art == "slett" && ko.any { it.optString("id") == id && it.optString("art") == "settInn" && !it.optBoolean("forsokt") } &&
            !(sender && ko.firstOrNull()?.optString("id") == id)) {
            // Laget og slettet uten nett: databasen trenger aldri vite om raden
            ko.removeAll { it.optString("id") == id }
        } else {
            ko.add(JSONObject().put("art", art).put("id", id).put("felter", felter ?: JSONObject()))
        }
    }

    // Endringer serveren avviste, ligger i banneret til «Prøv igjen» (som HandleLager.provIgjen på iPhone). Er det gjort noe
    // nytt med varen etterpå (angret, krysset av på nytt eller slettet), gjelder ikke den avviste endringen lenger.

    /** Navnet på varer som er krysset av eller slettet, så banneret kan si hvilken vare det gjaldt */
    private val navnPaaRad = mutableMapOf<String, String>()

    private fun foreldet(gammel: JSONObject, art: String, id: String): Boolean =
        gammel.optString("id") == id && (art == "slett" || (art == "oppdater" && gammel.optString("art") == "oppdater"))

    private fun varenavn(op: JSONObject): String? {
        val id = op.optString("id")
        return op.optJSONObject("felter")?.optString("tekst")?.takeIf { it.isNotEmpty() }
            ?: (varer + handlet).firstOrNull { it.id == id }?.tekst ?: navnPaaRad[id]
    }

    private fun avvistFeil(kode: String, avvist: List<JSONObject>): HandleFeil {
        val navn = avvist.mapNotNull { varenavn(it) }.distinct()
        return HandleFeil("Lagring på serveren", kode,
            if (navn.isEmpty()) "En endring i handlelista ble avvist."
            else "Serveren avviste endringen av " + navn.joinToString(", ") { "«${HandleLenker.kortnavn(it)}»" } + ".", avvist)
    }

    private fun glemAvvist(art: String, id: String) {
        val f = feil ?: return
        if (f.avvist.none { foreldet(it, art, id) }) return
        val igjen = f.avvist.filterNot { foreldet(it, art, id) }
        feil = if (igjen.isEmpty()) null else avvistFeil(f.kode, igjen)
    }

    /** «Prøv igjen» i banneret: det serveren avviste, legges i køen igjen og sendes, og lista hentes på nytt. */
    fun provIgjen() {
        fullforAngre()   // en sletting i angre-boblen gjelder: den tar varen ut av det som prøves igjen
        val avvist = feil?.avvist ?: emptyList()
        feil = null
        for (op in avvist) {
            val id = op.optString("id")
            val art = op.optString("art")
            // Er varen lagt inn på nytt i mellomtiden, skal den ikke stå to ganger
            if (art == "settInn" && varer.any { it.id != id && it.tekst.equals(varenavn(op), ignoreCase = true) }) continue
            leggIKo(art, id, op.optJSONObject("felter"))
            // Krysset av etter at innleggingen ble avvist: varen skal ikke komme tilbake på lista
            val naar = if (art == "settInn") handlet.firstOrNull { it.id == id }?.doneAt else null
            if (naar != null) leggIKo("oppdater", id, JSONObject().put("done", true).put("done_at", naar).put("updated_at", naar))
        }
        if (avvist.isNotEmpty()) { lagre(); etterEndring?.invoke() }
        scope.launch { last(alt = true) }
    }

    /** Legger en vare på lista. Står den der fra før, legges den ikke inn to ganger. */
    fun leggTil(tekst: String): LagtTil {
        val t = tekst.trim()
        if (t.isEmpty()) return LagtTil.TOM
        if (varer.any { it.tekst.equals(t, ignoreCase = true) }) return LagtTil.FANTES
        val id = UUID.randomUUID().toString()
        val av = hvem
        varer = varer + HandleVare(id, t, false, null, av, Instant.now().toString())
        iKo("settInn", id, JSONObject().put("id", id).put("liste", "handle").put("tekst", t).put("laget_av", av))
        return LagtTil.NY
    }

    /** Krysser av: raden forsvinner fra lista, og Angre står i boblen nederst. Gir antall handlet i dag når lista ble tom. */
    fun kryssAv(v: HandleVare) {
        if (varer.none { it.id == v.id }) return
        fullforAngre()
        navnPaaRad[v.id] = v.tekst
        val naa = Instant.now().toString()
        val ferdig = v.copy(done = true, doneAt = naa)
        varer = varer.filter { it.id != v.id }
        handlet = listOf(ferdig) + handlet
        visAngre(HandleAngre(true, ferdig))
        iKo("oppdater", v.id, JSONObject().put("done", true).put("done_at", naa).put("updated_at", naa))
    }

    /** Sletter en vare (skrevet feil). Slettingen sendes først når angre-boblen er borte. */
    fun slett(v: HandleVare) {
        if (varer.none { it.id == v.id }) return
        fullforAngre()
        navnPaaRad[v.id] = v.tekst
        endringsNr++
        varer = varer.filter { it.id != v.id }
        visAngre(HandleAngre(false, v))
        lagre()
        etterEndring?.invoke()
    }

    private fun visAngre(a: HandleAngre) {
        angre = a
        angreJobb?.cancel()
        angreJobb = scope.launch { delay(6000); if (angre === a) fullforAngre() }   // boblen står i seks sekunder
    }

    /** «Angre» i boblen: varen kommer tilbake på lista. */
    fun angreSiste() {
        val a = angre ?: return
        angre = null; angreJobb?.cancel()
        val v = a.vare.copy(done = false, doneAt = null)
        handlet = handlet.filter { it.id != v.id }
        if (varer.none { it.id == v.id }) varer = (varer + v).sortedBy { it.createdAt }
        if (a.handlet) iKo("oppdater", v.id, JSONObject().put("done", false).put("done_at", JSONObject.NULL).put("updated_at", Instant.now().toString()))
        else { endringsNr++; lagre(); etterEndring?.invoke() }
    }

    /** Gjør ferdig det som står i angre-boblen: en sletting legges i køen. Også når appen legges bort. */
    fun fullforAngre() {
        val a = angre ?: return
        angre = null; angreJobb?.cancel()
        if (!a.handlet) iKo("slett", a.vare.id)
    }

    // ---------- nett ----------

    private fun q(vararg par: Pair<String, String>): String = par.joinToString("&") { it.first + "=" + URLEncoder.encode(it.second, "UTF-8") }

    private suspend fun rest(metode: String, sti: String, query: String = "", body: String? = null, prefer: String? = null): String =
        withContext(Dispatchers.IO) {
            val nokkel = (tilgang ?: throw HandleIkkeInnlogget()).invoke() ?: throw HandleIkkeInnlogget()
            val b = Request.Builder()
                .url("$URL/rest/v1/$sti" + if (query.isEmpty()) "" else "?$query")
                .header("apikey", KEY)
                .header("Authorization", "Bearer $nokkel")
            if (prefer != null) b.header("Prefer", prefer)
            b.method(metode, if (metode == "GET") null else (body ?: "").toRequestBody(JSON))
            http.newCall(b.build()).execute().use { r ->
                val t = r.body?.string() ?: ""
                if (r.code == 401) throw HandleIkkeInnlogget()
                if (!r.isSuccessful) throw HandleHttpFeil(r.code, t.take(200))
                t
            }
        }

    private fun midlertidig(kode: Int) = kode == 408 || kode == 429 || kode >= 500

    /** Sender det som venter, i rekkefølge. Stopper ved første feil som skyldes nett. */
    suspend fun sendVentende() {
        if (sender) return
        sender = true
        try {
            while (ko.isNotEmpty()) {
                val e = ko[0]
                e.put("forsokt", true); lagre()
                val id = e.optString("id")
                try {
                    when (e.optString("art")) {
                        "settInn" -> rest("POST", TABELL, q("on_conflict" to "id"), e.getJSONObject("felter").toString(), "resolution=ignore-duplicates,return=minimal")
                        "oppdater" -> rest("PATCH", TABELL, q("id" to "eq.$id"), e.getJSONObject("felter").toString(), "return=minimal")
                        else -> rest("DELETE", TABELL, q("id" to "eq.$id"), null, "return=minimal")
                    }
                    ko.remove(e)
                    // En henting som gikk samtidig, kan ha lest lista før denne endringen: da brukes ikke svaret, ellers
                    // dukket en avkrysset vare opp igjen til neste henting (kontroll 22.12.2026)
                    endringsNr++
                    lagre()
                    if (ko.isEmpty()) etterEndring?.invoke()
                } catch (x: HandleIkkeInnlogget) {
                    utlogget = true; return
                } catch (x: IOException) {
                    frakoblet = "Uten nett"; return
                } catch (x: HandleHttpFeil) {
                    // Nede et øyeblikk (408, 429, 5xx): behold endringen og prøv igjen. Andre koder: serveren har avvist den.
                    if (midlertidig(x.kode)) { frakoblet = "Får ikke kontakt med serveren"; return }
                    ko.remove(e); lagre()
                    // Angret eller slettet mens den ble sendt: det nyeste ligger i køen og sendes etterpå
                    if (ko.none { foreldet(e, it.optString("art"), it.optString("id")) }) {
                        feil = avvistFeil("HTTP ${x.kode}", (feil?.avvist ?: emptyList()) + e)
                    }
                }
            }
        } finally {
            sender = false
        }
    }

    /**
     * Henter lista. Det som venter på å bli sendt, blir stående på skjermen.
     * [alt]: hent også «Handlet» og tidligere kjøp nå (når lista åpnes eller dras ned). Ellers hentes de høyst hvert
     * tiende minutt – de endres sjelden – og bufferen skrives bare når noe faktisk er endret.
     */
    suspend fun last(alt: Boolean = false) {
        if (tilgang == null) return
        sendVentende()
        val nr = endringsNr
        val medAlt = alt || System.currentTimeMillis() - sistAlt > 600_000
        try {
            val felt = "id,tekst,done,done_at,laget_av,created_at"
            val siden = Instant.now().minusSeconds(30L * 24 * 3600).toString()
            val (a, f, k) = coroutineScope {
                val a = async { rest("GET", TABELL, q("select" to felt, "liste" to "eq.handle", "done" to "eq.false", "order" to "created_at")) }
                val f = if (medAlt) async { rest("GET", TABELL, q("select" to felt, "liste" to "eq.handle", "done" to "eq.true", "done_at" to "gte.$siden", "order" to "done_at.desc", "limit" to "100")) } else null
                val k = if (medAlt) async { rest("POST", "rpc/handle_varer", "", "{\"antall\":200}") } else null
                Triple(a.await(), f?.await(), k?.await())
            }
            if (utlogget) {
                if (nr != endringsNr) return   // logget ut mens hentingen gikk: innloggingen skal fortsatt vises (kontroll 22.12.2026)
                utlogget = false
            }
            if (frakoblet != null) frakoblet = null
            var endret = false
            if (nr == endringsNr && ko.isEmpty()) {
                val skjult = angre?.takeIf { !it.handlet }?.vare?.id
                val nye = liste(JSONArray(a)).map(HandleVare::fra).filter { it.id != skjult }
                if (nye != varer) { varer = nye; endret = true }
                if (f != null) { val h = liste(JSONArray(f)).map(HandleVare::fra); if (h != handlet) { handlet = h; endret = true } }
                if (k != null) { val kj = liste(JSONArray(k)).map { HandleKjent(it.optString("tekst"), it.optInt("ganger")) }; if (kj != kjente) { kjente = kj; endret = true } }
                if (medAlt) sistAlt = System.currentTimeMillis()
            }
            val forste = !lastet
            oppdatert = System.currentTimeMillis()
            if (forste) lastet = true
            if (endret || forste) { lagre(); etterEndring?.invoke() }
        } catch (x: HandleIkkeInnlogget) {
            utlogget = true
        } catch (x: IOException) {
            frakoblet = "Uten nett"
        } catch (x: HandleHttpFeil) {
            frakoblet = "Får ikke kontakt med serveren"
            if (!lastet) feil = HandleFeil("Henting av handlelista", "HTTP ${x.kode}", "Lista kunne ikke hentes.")
        } catch (x: org.json.JSONException) {
            frakoblet = "Får ikke kontakt med serveren"
        }
    }

    /** Hvor mange endringer som ikke er sendt (en sletting i angre-boblen er med) – til valgboksen før utlogging. */
    val antallVenter: Int get() = ventende + (if (angre?.handlet == false) 1 else 0)

    /** Sender det som venter (også en sletting i angre-boblen) og sier om køen ble tom. Brukes før utlogging i Hjem. */
    suspend fun sendForUtlogging(): Boolean {
        fullforAngre()
        while (sender) delay(100)
        sendVentende()
        return ko.isEmpty()
    }

    /** Tømmer alt på enheten (når appen logger ut). */
    fun tomAlt() {
        endringsNr++   // en henting som er underveis, skal ikke fylle lista igjen etterpå
        varer = emptyList(); kjente = emptyList(); handlet = emptyList(); ko.clear(); ventende = 0
        oppdatert = null; sistAlt = 0L; lastet = false; angre = null; feil = null; angreJobb?.cancel()
        prefs?.edit()?.remove("buffer")?.apply()
    }
}
