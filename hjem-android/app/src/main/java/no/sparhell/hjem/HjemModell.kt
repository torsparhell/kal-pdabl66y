package no.sparhell.hjem

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import no.sparhell.hjem.rn.RNHjemme
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant

/** Siste kjente lister og beskjeder på enheten. Leses utenfor hovedtråden når appen starter (yt-hjem-6, se MainActivity). */
class Kopi(val liste: List<ListeRad>?, val beskjeder: List<Beskjed>?, val sted: Sted?) {
    companion object {
        @Volatile var forhand: Kopi? = null

        fun les(): Kopi {
            fun <T> del(n: String, tolk: (String) -> T): T? = Api.prefs.getString(n, null)?.let { t -> runCatching { tolk(t) }.getOrNull() }
            return Kopi(
                del("cache-liste") { t -> val a = JSONArray(t); (0 until a.length()).map { ListeRad(a.getJSONObject(it)) } },
                del("cache-beskjed") { t -> val a = JSONArray(t); (0 until a.length()).map { Beskjed(a.getJSONObject(it)) } },
                del("cache-sted") { t -> val d = JSONObject(t); Sted(d.getDouble("lat"), d.getDouble("lon"), d.str("navn")) },
            )
        }
    }
}

class HjemModell : ViewModel() {
    var innlogget by mutableStateOf(Api.innlogget)
    var liste by mutableStateOf(listOf<ListeRad>())
    var beskjeder by mutableStateOf(listOf<Beskjed>())
    var sted by mutableStateOf<Sted?>(null)
    var vaer by mutableStateOf<Vaer?>(null)
    /** Utkastet til «Ny beskjed» (gk-hjem-14). */
    var utkastTekst by mutableStateOf("")
    val utkastStreker = androidx.compose.runtime.mutableStateListOf<Strek>()

    /** Banneret øverst (gk-hjem-09: før en «Noe gikk galt»-popup med OK). */
    var feil by mutableStateOf<HjemFeil?>(null)

    fun visFeil(tjeneste: String, e: Exception, sted: String, prov: (() -> Unit)? = null) {
        val f = HjemFeil(tjeneste, Feillogg.kode(e), feiltekst(e), prov)
        feil = f
        Feillogg.logg(sted, "$tjeneste feilet (${f.kode}): ${f.tekst}", e)
    }
    var lastet by mutableStateOf(false)
    /** Satt når siste henting feilet: «Uten nett» eller «Får ikke kontakt». */
    var frakoblet by mutableStateOf<String?>(null)
    /** Når siste vellykkede henting var (millisekunder). */
    var oppdatert by mutableStateOf(Api.prefs.getLong("cache-tid", 0L))
    var antallVentende by mutableStateOf(0)
    /// Dagens dato som tilstand: skjermen tegnes på nytt ved midnatt (veggskjermen sto med gårsdagens dato og
    /// «Husk i dag» – feiljakt 13.12.2026)
    var dag by mutableStateOf(Dato.idag)
    /// Teller lokale endringer, så en henting som startet før endringen ikke legger gammel liste over den
    private var endringsNr = 0

    /** Huset og Sparing (samme kilder og regler som iPhone og Mac). */
    val hjemme = HjemmeData(
        viewModelScope, ServerKilde,
        meldFeil = { tjeneste, e, sted, prov -> visFeil(tjeneste, e, sted, prov) },
        // Uten nett er ikke en feil i appen, som ellers i Hjem
        loggFeil = { tjeneste, e, sted -> if (e !is java.io.IOException) Feillogg.logg(sted, "$tjeneste feilet (${Feillogg.kode(e)})", e) },
        lesKo = { Api.prefs.getString("sparemal-venter", null) },
        skrivKo = { Api.prefs.edit().putString("sparemal-venter", it).apply() },
    )

    init { lesCache() }

    // ---------- uten nett (30.11.2026) ----------
    // Siste kjente lister og beskjeder ligger på enheten. Endringer uten nett legges i en kø og sendes når nettet er tilbake.

    private fun lesCache() {
        val k = Kopi.forhand ?: Kopi.les()
        Kopi.forhand = null
        k.liste?.let { liste = it; lastet = true }
        k.beskjeder?.let { beskjeder = it }
        k.sted?.let { sted = it }
        antallVentende = ventende().length()
    }

    private fun lagreCache() {
        val e = Api.prefs.edit()
            .putString("cache-liste", JSONArray(liste.map { it.tilJson() }).toString())
            .putString("cache-beskjed", JSONArray(beskjeder.map { it.tilJson() }).toString())
            .putLong("cache-tid", oppdatert)
        sted?.let { e.putString("cache-sted", JSONObject().put("lat", it.lat).put("lon", it.lon).put("navn", it.navn ?: JSONObject.NULL).toString()) }
        e.apply()
    }

    private fun ventende(): JSONArray = runCatching { JSONArray(Api.prefs.getString("ventende", "[]")) }.getOrElse { JSONArray() }
    private fun lagreVentende(a: JSONArray) { Api.prefs.edit().putString("ventende", a.toString()).apply(); antallVentende = a.length() }

    private fun iKo(art: String, tabell: String, id: String, felter: JSONObject? = null) = viewModelScope.launch {
        endringsNr++
        val a = ventende()
        a.put(JSONObject().put("art", art).put("tabell", tabell).put("id", id).put("felter", felter ?: JSONObject.NULL))
        lagreVentende(a)
        lagreCache()
        sendVentende()
    }

    private var sender = false

    /** Sender køen i rekkefølge. Stopper ved første nettfeil; andre feil hoppes over så køen ikke låser seg. */
    suspend fun sendVentende() {
        if (sender) return
        sender = true
        try {
            while (true) {
                val a = ventende()
                if (a.length() == 0) break
                val e = a.getJSONObject(0)
                val tabell = e.getString("tabell"); val id = e.getString("id")
                try {
                    when (e.getString("art")) {
                        "settInn" -> Api.rest("POST", tabell, Api.q("on_conflict" to "id"), e.getJSONObject("felter").toString(), "resolution=ignore-duplicates,return=minimal")
                        "oppdater" -> Api.oppdater(tabell, id, e.getJSONObject("felter"))
                        "slett" -> Api.slett(tabell, id)
                    }
                } catch (x: ApiFeil) {
                    // Innloggingen mangler (eller koden): endringen ligger i køen til man er inne igjen
                    if (x.kode == 401 || !Api.innlogget) { innlogget = false; return }
                    if (x.kode == 403 && Api.trengerKode()) { if (!Api.innlogget) innlogget = false; return }
                    // Supabase nede et øyeblikk: behold endringen og prøv igjen (gjennomgangen 7.12.2026)
                    if (x.kode == 408 || x.kode == 429 || x.kode >= 500) {
                        frakoblet = "Får ikke kontakt med serveren. Endringene sendes når den svarer igjen."; return
                    }
                    visFeil("Lagring på serveren", x, "sending") { viewModelScope.launch { sendVentende() } }
                } catch (x: java.io.IOException) {
                    frakoblet = frakobletTekst(x); return
                } catch (x: Exception) {
                    visFeil("Lagring på serveren", x, "sending")
                }
                val ny = ventende(); val rest = JSONArray()
                for (n in 0 until ny.length()) if (n > 0 || ny.getJSONObject(0).getString("id") != id) rest.put(ny.getJSONObject(n))
                lagreVentende(rest)
                endringsNr++   // en henting som gikk samtidig, kan ha lest før denne endringen: svaret brukes ikke (kontroll 22.12.2026)
            }
        } finally { sender = false }
    }

    /** Kort norsk feiltekst til skjermen; den rå teksten går bare til loggen (feiljakt gj-b22-10). */
    private fun feiltekst(e: Exception): String {
        android.util.Log.w("Hjem", "Feil", e)
        return when {
            e is java.io.IOException -> "Ingen nett. Prøv igjen når du er på nett."
            e is ApiFeil && e.kode == 401 -> "Du er ikke logget inn."
            else -> "Noe gikk galt. Prøv igjen."
        }
    }

    private fun frakobletTekst(e: Exception): String =
        if (e is java.net.UnknownHostException || e is java.net.ConnectException || e is java.net.NoRouteToHostException) "Uten nett" else "Får ikke kontakt"

    /** Det som fortsatt venter på å bli sendt, skal ikke forsvinne fra skjermen når listene hentes på nytt. */
    private fun medVentende(l0: List<ListeRad>, b0: List<Beskjed>): Pair<List<ListeRad>, List<Beskjed>> {
        var l = l0; var b = b0
        val a = ventende()
        for (n in 0 until a.length()) {
            val e = a.getJSONObject(n); val id = e.getString("id")
            when (e.getString("art") + ":" + e.getString("tabell")) {
                "settInn:hjem_liste" -> if (l.none { it.id == id }) liste.firstOrNull { it.id == id }?.let { l = l + it }
                "settInn:hjem_beskjed" -> if (b.none { it.id == id }) beskjeder.firstOrNull { it.id == id }?.let { b = listOf(it) + b }
                "oppdater:hjem_liste" -> liste.firstOrNull { it.id == id }?.let { r -> l = l.map { if (it.id == id) r else it } }
                "slett:hjem_liste" -> l = l.filter { it.id != id }
                "oppdater:hjem_beskjed" -> b = b.filter { it.id != id }
            }
        }
        return l to b
    }

    /** Hvem som bruker enheten: «Tor» eller «Elisabeth». */
    var hvem by mutableStateOf(Api.prefs.getString("hvem", "Elisabeth") ?: "Elisabeth")
        private set
    /** «auto», «vegg» eller «eink». */
    var visning by mutableStateOf(Api.prefs.getString("visning", "auto") ?: "auto")
        private set

    val erVegg get() = visning != "auto"
    val erEink get() = visning == "eink"

    fun settHvem(v: String) { hvem = v; Api.prefs.edit().putString("hvem", v).apply(); hjemmeByttet() }
    fun settVisning(v: String) { visning = v; Api.prefs.edit().putString("visning", v).apply(); hjemmeByttet(); kalender.oppdater() }

    /** «Hjemme» nederst på forsiden: bare når telefonen står på Tor, aldri på veggskjerm eller e-ink. */
    val visHjemme get() = visesHjemme(hvem, visning)
    private fun hjemmeByttet() {
        if (!visHjemme) { hjemme.tom(); return }
        if (innlogget && hjemme.ha == null) viewModelScope.launch { hjemme.hent() }
    }
    /** «Kalenderen»: kalenderne på telefonen, bare lest og bare i minnet (Kalender.kt). */
    val kalender = Kalender(
        viewModelScope, TelefonKalender, aktiv = { innlogget && !erVegg },
        lesValg = { Api.prefs.getString(it, null) }, skrivValg = { k, v -> Api.prefs.edit().putString(k, v).apply() },
    )

    /** Dra ned for å oppdatere på forsiden. */
    var drar by mutableStateOf(false)
        private set
    fun dra() {
        if (drar) return
        drar = true
        viewModelScope.launch {
            // Huset og Sparing fyller radene sine når de svarer; hjulet venter ikke på dem
            if (visHjemme) viewModelScope.launch { hjemme.hent(trykk = true) }
            kalender.oppdater()
            try { last(trykk = true) } finally { drar = false }
            if (innlogget) markerSett()
        }
    }
    var varsler by mutableStateOf(Varsler.pa)
    fun settVarsler(ctx: android.content.Context, på: Boolean) { varsler = på; Varsler.sett(ctx, på) }

    /** `trykk`: Tor dro selv. Da henter dra() Huset og Sparing, og merker beskjedene som sett etterpå. */
    suspend fun last(trykk: Boolean = false) {
        if (dag != Dato.idag) dag = Dato.idag
        if (!innlogget) return
        if (visHjemme && !trykk) viewModelScope.launch { hjemme.hent() }
        sendVentende()
        RNHjemme.sendVentende()
        no.sparhell.handlefelles.HandleLager.last()   // handlelista hentes av den felles koden
        val nr = endringsNr
        try {
            val seksTimer = Instant.now().minusSeconds(6 * 3600).toString()
            val l = viewModelScope.async {
                Api.rest("GET", "hjem_liste", Api.q("select" to "*", "liste" to "neq.handle", "or" to "(done.eq.false,done_at.gte.$seksTimer)", "order" to "created_at"))
            }
            val b = viewModelScope.async {
                Api.rest("GET", "hjem_beskjed", Api.q("select" to "*", "arkivert" to "eq.false", "order" to "created_at.desc", "limit" to "20"))
            }
            val i = viewModelScope.async { Api.rest("GET", "hjem_innstillinger", Api.q("select" to "*", "id" to "eq.sted")) }
            val la = JSONArray(l.await())
            val ba = JSONArray(b.await())
            // Endret noe mens hentingen gikk: svaret er eldre enn skjermen – vent på neste runde (raden hoppet tilbake)
            if (nr != endringsNr) { i.await(); return }
            val (nyL, nyB) = medVentende((0 until la.length()).map { ListeRad(la.getJSONObject(it)) }, (0 until ba.length()).map { Beskjed(ba.getJSONObject(it)) })
            val skjult = angre?.id   // det som står i angre-boblen, skal ikke komme tilbake ved henting
            // Bare det som er nytt settes og lagres: før ble alt tegnet på nytt og hele kopien skrevet hver runde (yt-hjem-6)
            var endret = !lastet
            val l2 = nyL.filter { it.id != skjult }
            val b2 = nyB.filter { it.id != skjult }
            if (l2 != liste) { liste = l2; endret = true }
            if (b2 != beskjeder) { beskjeder = b2; endret = true }
            val ia = JSONArray(i.await())
            for (n in 0 until ia.length()) {
                val o = ia.getJSONObject(n)
                if (o.getString("id") == "sted") {
                    val d = o.getJSONObject("data")
                    val s2 = Sted(d.getDouble("lat"), d.getDouble("lon"), d.str("navn"))
                    if (s2 != sted) { sted = s2; endret = true }
                }
            }
            lastet = true
            frakoblet = null
            oppdatert = System.currentTimeMillis()
            if (endret) lagreCache() else Api.prefs.edit().putLong("cache-tid", oppdatert).apply()
            hentVaer()
            if (!trykk) markerSett()
        } catch (e: ApiFeil) {
            if (e.kode == 401 || !Api.innlogget) innlogget = false else {
                frakoblet = "Får ikke kontakt (HTTP ${e.kode})"
                if (!lastet) visFeil("Henting fra serveren", e, "henting") { viewModelScope.launch { last() } }
                else Feillogg.logg("henting", "Henting fra serveren feilet (HTTP ${e.kode})", e)
            }
        } catch (e: java.io.IOException) {
            frakoblet = frakobletTekst(e)
        } catch (e: Exception) {
            frakoblet = "Får ikke kontakt"
            if (!lastet) visFeil("Henting fra serveren", e, "henting") { viewModelScope.launch { last() } }
        }
    }

    private suspend fun hentVaer() {
        val s = sted ?: return
        val v = vaer
        if (v != null && v.lat == s.lat && v.lon == s.lon && System.currentTimeMillis() - v.hentet < 15 * 60_000) return
        runCatching { VaerTjeneste.hent(s.lat, s.lon) }.onSuccess { vaer = it }
    }

    fun erTilMeg(b: Beskjed): Boolean =
        !erVegg && (b.til == hvem || (b.til == "Alle" && b.fra != hvem))

    /** Beskjedene som er på skjermen nå. Bare de merkes som sett – ikke de som ligger lenger ned (som iPhone og Mac).
     *  Før ble alle uleste merket fire sekunder etter henting, også de som aldri hadde vært på skjermen (kontroll 26.12.2026). */
    private val synlige = mutableSetOf<String>()
    private val merketSett = mutableSetOf<String>()
    private var merker = false

    fun beskjedSynes(id: String, synes: Boolean) {
        if (!synes) { synlige.remove(id); return }
        if (synlige.add(id) && innlogget) viewModelScope.launch { markerSett() }
    }

    /** Merker beskjeder til meg som sett etter noen sekunder på skjermen. */
    private suspend fun markerSett() {
        if (merker || skalMerkesSett(beskjeder, synlige, merketSett, ::erTilMeg).isEmpty()) return
        merker = true
        try {
            delay(4000)
            val ids = skalMerkesSett(beskjeder, synlige, merketSett, ::erTilMeg)
            if (ids.isEmpty()) return
            val naa = Dato.iso()
            // Ett kall for alle (yt-hjem-6)
            runCatching {
                Api.rest("PATCH", "hjem_beskjed", Api.q("id" to ids.joinToString(",", "in.(", ")") { "\"$it\"" }),
                    JSONObject().put("sett_at", naa).put("updated_at", naa).toString(), "return=minimal")
            }.onSuccess { merketSett.addAll(ids) }
        } finally { merker = false }
    }

    fun loggInn(epost: String, passord: String, ferdig: (String?) -> Unit) = viewModelScope.launch {
        try {
            Api.loggInn(epost.trim().lowercase(), passord)
            innlogget = true
            ferdig(null)
            kalender.oppdater()
            last()
        } catch (e: KreverKode) {
            ferdig(null)   // innloggingen viser «Skriv koden»
        } catch (e: Exception) {
            android.util.Log.w("Hjem", "Innlogging feilet", e)
            ferdig(when {
                e is java.io.IOException -> "Ingen nett. Prøv igjen når du er på nett."
                e is ApiFeil && (e.kode == 400 || e.kode == 401) -> "Kunne ikke logge inn. Sjekk e-post og passord."
                else -> "Kunne ikke logge inn. Prøv igjen."
            })
        }
    }

    /** Fullfører innloggingen med koden. Kaster KodeFeil eller IOException. Går ferdig selv om skjermen snus imens. */
    suspend fun bekreftKode(kode: String) = viewModelScope.async {
        Api.bekreftKode(kode)
        innlogget = true
        viewModelScope.launch { kalender.oppdater(); last() }
        Unit
    }.await()

    /** Sender køen før utlogging og sier om den ble tom (valgboksen før «Logg ut», samme mønster som Gjøreliste). */
    fun sendForUtlogging(ferdig: (Boolean) -> Unit) = viewModelScope.launch {
        while (sender) delay(200)
        sendVentende()
        val handleSendt = no.sparhell.handlefelles.HandleLager.sendForUtlogging()
        hjemme.sendMal(stille = true)
        RNHjemme.sendVentende()
        ferdig(ventende().length() == 0 && handleSendt && hjemme.antallVenter == 0 && RNHjemme.antallVenter == 0)
    }

    /** «1 endring» / «3 endringer» – til knappene i valgboksen */
    val ventendeTekst get() = if (venterVedUtlogging == 1) "1 endring" else "$venterVedUtlogging endringer"
    /** Handlelista har sin egen kø (felles/HandleAndroid), som også tømmes ved utlogging (kontroll 22.12.2026) */
    val venterVedUtlogging get() = antallVentende + no.sparhell.handlefelles.HandleLager.antallVenter + hjemme.antallVenter + RNHjemme.antallVenter

    fun loggUt() {
        Api.loggUt()
        innlogget = false
        RNHjemme.tomAlt()
        kalender.oppdater()   // tømmer hendelsene i minnet
        angreJobb?.cancel(); angre = null
        liste = emptyList(); beskjeder = emptyList()
        synlige.clear(); merketSett.clear()
        no.sparhell.handlefelles.HandleLager.tomAlt()
        hjemme.tomAlt()
        Api.prefs.edit().remove("cache-liste").remove("cache-beskjed").remove("cache-sted").remove("cache-tid").remove("ventende").apply()
        antallVentende = 0
    }

    // Lister

    fun leggTil(tekst: String, type: String, frist: String?) {
        val t = tekst.trim()
        if (t.isEmpty()) return
        if (type == "handle") { no.sparhell.handlefelles.HandleLager.leggTil(t); return }   // den felles handlelista
        val id = java.util.UUID.randomUUID().toString()
        val body = JSONObject().put("id", id).put("liste", type).put("tekst", t).put("laget_av", hvem)
            .put("frist", if (type == "huske" && frist != null) frist else JSONObject.NULL)
        liste = liste + ListeRad(JSONObject(body.toString()).put("done", false).put("created_at", Dato.iso()))
        iKo("settInn", "hjem_liste", id, body)
    }

    fun veksle(r: ListeRad) {
        val ny = !r.done
        val tid = if (ny) Dato.iso() else null
        liste = liste.map { if (it.id == r.id) it.copy(done = ny, doneAt = tid) else it }
        iKo("oppdater", "hjem_liste", r.id, JSONObject().put("done", ny).put("done_at", tid ?: JSONObject.NULL).put("updated_at", Dato.iso()))
    }

    /** Angre-boblen nederst: tekst og hva Angre gjør. Slettingen sendes først når boblen går bort (gk-hjem-10). */
    var angre by mutableStateOf<HjemAngre?>(null)
    private var angreJobb: kotlinx.coroutines.Job? = null

    private fun medAngre(id: String, tekst: String, utfor: () -> Unit, tilbake: () -> Unit) {
        angre?.let { forrige -> angreJobb?.cancel(); forrige.utfor() }   // en ny sletting tar over: den forrige sendes nå
        val a = HjemAngre(id, tekst, utfor, tilbake)
        angre = a
        angreJobb = viewModelScope.launch {
            kotlinx.coroutines.delay(6000)
            if (angre === a) { angre = null; a.utfor() }
        }
    }

    fun angreSiste() {
        val a = angre ?: return
        angreJobb?.cancel()
        angre = null
        a.tilbake()
    }

    fun slett(r: ListeRad) {
        liste = liste.filter { it.id != r.id }
        medAngre(r.id, "«${r.tekst}» er slettet", { iKo("slett", "hjem_liste", r.id) }) {
            if (liste.none { it.id == r.id }) liste = liste + r
        }
    }

    /** Sletter sparemålet med en gang; «Angre» i boblen legger det tilbake på samme plass, som på iPhone. */
    fun slettSparemal(s: Sparemal) {
        val tilbake = hjemme.slettMal(s)
        medAngre("mal-" + s.id, "Sparemålet «${s.visNavn}» er slettet", {}, tilbake)
    }

    // Beskjeder

    fun send(fra: String, til: String, tekst: String?, tegning: Tegning?, ferdig: (Boolean) -> Unit) {
        val id = java.util.UUID.randomUUID().toString()
        val body = JSONObject().put("id", id).put("fra", fra).put("til", til)
            .put("tekst", tekst ?: JSONObject.NULL)
            .put("tegning", tegning?.tilJson() ?: JSONObject.NULL)
        beskjeder = listOf(Beskjed(JSONObject(body.toString()).put("created_at", Dato.iso()))) + beskjeder
        iKo("settInn", "hjem_beskjed", id, body)
        ferdig(true)
    }

    fun fjern(b: Beskjed) {
        val plass = beskjeder.indexOfFirst { it.id == b.id }
        beskjeder = beskjeder.filter { it.id != b.id }
        medAngre(b.id, "Beskjeden er fjernet", {
            iKo("oppdater", "hjem_beskjed", b.id, JSONObject().put("arkivert", true).put("updated_at", Dato.iso()))
        }) {
            if (beskjeder.none { it.id == b.id }) beskjeder = beskjeder.toMutableList().apply { add(plass.coerceIn(0, size), b) }
        }
    }

    /** Appen går i bakgrunnen mens boblen står: send slettingen nå, så den ikke går tapt. */
    fun fullforAngre() {
        val a = angre ?: return
        angreJobb?.cancel(); angre = null; a.utfor()
    }
}

/** Det som står i angre-boblen nederst. */
class HjemAngre(val id: String, val tekst: String, val utfor: () -> Unit, val tilbake: () -> Unit)

/** Uleste beskjeder til meg som står på skjermen og ikke alt er merket. Egen funksjon, så regelen kan prøves. */
fun skalMerkesSett(beskjeder: List<Beskjed>, synlige: Set<String>, merket: Set<String>, tilMeg: (Beskjed) -> Boolean): List<String> =
    beskjeder.filter { it.settAt == null && tilMeg(it) && it.id in synlige && it.id !in merket }.map { it.id }
