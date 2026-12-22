package no.sparhell.hjem

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject

/** Der Huset og Sparing henter fra. Byttes ut i testene, så ingen test styrer noe i huset. */
interface HjemmeKilde {
    /** Rader (id, data) fra hjem_innstillinger. */
    suspend fun innstillinger(ider: List<String>): JSONArray
    suspend fun lagreInnstilling(id: String, data: JSONObject)
    suspend fun sparing(): JSONObject
    suspend fun haStatus(): JSONObject
    suspend fun haTjeneste(domene: String, tjeneste: String, data: JSONObject)
}

/** De samme kildene som iPhone: hjem_innstillinger, RPC-en hjem_sparing og Edge-funksjonen «hjem». */
object ServerKilde : HjemmeKilde {
    override suspend fun innstillinger(ider: List<String>) =
        JSONArray(Api.rest("GET", "hjem_innstillinger", Api.q("select" to "id,data", "id" to ider.joinToString(",", "in.(", ")"))))
    override suspend fun lagreInnstilling(id: String, data: JSONObject) {
        Api.rest("POST", "hjem_innstillinger", Api.q("on_conflict" to "id"),
            JSONObject().put("id", id).put("data", data).put("updated_at", Dato.iso()).toString(), "resolution=merge-duplicates,return=minimal")
    }
    override suspend fun sparing() = JSONObject(Api.rest("POST", "rpc/hjem_sparing", body = JSONObject().put("uker", 52).toString()))
    override suspend fun haStatus() = JSONObject(Api.funksjon("ha-status"))
    override suspend fun haTjeneste(domene: String, tjeneste: String, data: JSONObject) {
        Api.funksjon("ha-tjeneste", JSONObject().put("domene", domene).put("tjeneste", tjeneste).put("data", data))
    }
}

/** Utkastet i skjemaet for et sparemål. Overlever Tilbake, rotasjon og at arket sveipes ned; «Avbryt» kaster det. */
data class MalUtkast(val id: String, val ny: Boolean, val navn: String, val konto: String, val belop: String, val dato: String?)

/** Tilstanden bak «Huset» og «Sparing» (som MacData på iPhone og Mac). */
class HjemmeData(
    private val scope: CoroutineScope,
    private val kilde: HjemmeKilde,
    private val meldFeil: (tjeneste: String, e: Exception, sted: String, prov: () -> Unit) -> Unit,
    private val loggFeil: (tjeneste: String, e: Exception, sted: String) -> Unit = { _, _, _ -> },
    lesKo: () -> String? = { null },
    private val skrivKo: (String) -> Unit = {},
    private val naa: () -> Long = System::currentTimeMillis,
) {
    /** null = ikke hentet ennå. Siste kjente tilstand blir stående når en henting feiler. */
    var ha by mutableStateOf<List<HAEntitet>?>(null)
        private set
    var haIkkeOppsatt by mutableStateOf(false)
        private set
    var haFeil by mutableStateOf<String?>(null)
        private set
    var standard by mutableStateOf(HAStandard())
        private set
    var sparing by mutableStateOf<SparingData?>(null)
        private set
    var sparingFeil by mutableStateOf<String?>(null)
        private set
    var mal by mutableStateOf(listOf<Sparemal>())
        private set
    var malUtkast by mutableStateOf<MalUtkast?>(null)
    /** Dra for å oppdatere på sidene. */
    var drar by mutableStateOf(false)
        private set
    /** Støvsugeren eller musikken har fått en beskjed som ikke er besvart ennå: knappene er slått av så lenge. */
    var iGang by mutableStateOf(setOf<String>())
        private set

    val lys get() = lysene(ha.orEmpty(), standard)
    val stovsuger get() = stovsugeren(ha.orEmpty())
    val musikk get() = hoyttaleren(ha.orEmpty(), standard)

    val husetStatus: String get() = when {
        haIkkeOppsatt -> "Ikke koblet til"
        haFeil != null -> "Får ikke kontakt"
        ha == null -> ""
        else -> lysPaaTekst(lys)
    }
    val sparingStatus: String get() = if (sparing == null && sparingFeil != null) "Får ikke kontakt" else sparingTekst(sparing, mal)

    private var sistHA: Long? = null
    private var sistSparing: Long? = null
    /** Øker ved utlogging og brukerbytte: svar på hentinger som startet før det, brukes ikke. */
    private var okt = 0
    /** Øker for hver beskjed til huset: en status som ble lest før beskjeden, legges ikke over den. */
    private var haNr = 0

    // ---------- henting ----------

    /** Minuttrunden og dra-for-å-oppdatere på forsiden. Huset høyst hvert minutt og sparingen hvert 5., som på Mac. */
    suspend fun hent(trykk: Boolean = false) = coroutineScope {
        lastInnstillinger()
        if (trykk || forfalt(sistHA, 55_000)) launch { lastHA() }
        if (trykk || forfalt(sistSparing, 300_000)) launch { lastSparing() }
        Unit
    }
    private fun forfalt(sist: Long?, ms: Long) = sist == null || naa() - sist >= ms

    fun dra(side: String) {
        if (drar) return
        drar = true
        scope.launch { try { hentSide(side) } finally { drar = false } }
    }
    suspend fun hentSide(side: String) { lastInnstillinger(); if (side == SPARING) lastSparing() else lastHA() }

    suspend fun lastInnstillinger() {
        val o = okt
        if (ventende.isNotEmpty()) sendMal(stille = true)
        try {
            val rader = kilde.innstillinger(listOf("ha-standard", "sparemal"))
            if (o != okt) return
            var server = listOf<Sparemal>()
            for (i in 0 until rader.length()) {
                val r = rader.getJSONObject(i)
                val d = r.optJSONObject("data")
                when (r.getString("id")) {
                    "ha-standard" -> standard = HAStandard(
                        d?.optJSONArray("lys")?.let { a -> (0 until a.length()).map { a.getString(it) } }.orEmpty(), d?.str("musikk"))
                    "sparemal" -> server = tolkMal(d)
                }
            }
            serverMal = server
            mal = flettMal(serverMal, ventende)
        } catch (e: CancellationException) { throw e } catch (e: Exception) {
            loggFeil("Innstillingene", e, "hjemme.innstillinger")
        }
    }

    suspend fun lastHA() {
        val o = okt; val nr = haNr
        try {
            val j = kilde.haStatus()
            if (o != okt) return
            sistHA = naa()
            haFeil = null
            haIkkeOppsatt = j.optBoolean("ikkeOppsatt")
            if (nr == haNr) ha = tolkEntiteter(j.optJSONArray("entiteter") ?: JSONArray())
        } catch (e: CancellationException) { throw e } catch (e: Exception) {
            if (o != okt) return
            haFeil = feiltekst(e)
            loggFeil("Home Assistant", e, "ha.status")
        }
    }

    suspend fun lastSparing() {
        val o = okt
        try {
            val s = tolkSparing(kilde.sparing())
            if (o != okt) return
            sistSparing = naa()
            sparingFeil = null
            sparing = s
        } catch (e: CancellationException) { throw e } catch (e: Exception) {
            if (o != okt) return
            sparingFeil = feiltekst(e)
            loggFeil("Sparingen", e, "sparing.hent")
        }
    }

    private fun feiltekst(e: Exception) =
        if (e is java.io.IOException) "Ingen nett, eller tjenesten svarer ikke." else "Noe gikk galt (${Feillogg.kode(e)})."

    // ---------- Huset ----------

    /** Sier hva lyset skal bli, ikke «veksle»: var tilstanden på skjermen gammel, gikk lyset ellers motsatt vei. */
    fun veksleLys(x: HAEntitet) {
        if (x.utilgjengelig) return
        kall("light", if (x.pa) "turn_off" else "turn_on", JSONObject().put("entity_id", x.id), 800, listOf(x.id), if (x.pa) "off" else "on")
    }

    fun alleLysAv() {
        val ider = lys.filter { it.pa }.map { it.id }
        if (ider.isEmpty()) return
        kall("light", "turn_off", JSONObject().put("entity_id", JSONArray(ider)), 1200, ider, "off")
    }

    fun stovsuger(tjeneste: String) {
        val v = stovsuger ?: return
        kall("vacuum", tjeneste, JSONObject().put("entity_id", v.id), 1200)
    }

    fun musikk(tjeneste: String, volum: Double? = null) {
        val m = musikk ?: return
        kall("media_player", tjeneste, JSONObject().put("entity_id", m.id).apply { volum?.let { put("volume_level", it) } }, 800)
    }

    /** Viser et lys med en gang (`ider` blir `ny`), sender beskjeden og leser så hva huset faktisk står i. */
    private fun kall(domene: String, tjeneste: String, data: JSONObject, etter: Long, ider: List<String> = emptyList(), ny: String = ""): Job {
        val o = okt
        haNr++
        val forrige = ha.orEmpty().filter { it.id in ider }.associate { it.id to it.state }
        if (ider.isNotEmpty()) ha = ha?.map { if (it.id in ider) it.copy(state = ny) else it }
        if (domene != "light") iGang = iGang + domene
        return scope.launch {
            try {
                kilde.haTjeneste(domene, tjeneste, data)
                delay(etter)
                if (o == okt) lastHA()
            } catch (e: CancellationException) { throw e } catch (e: Exception) {
                if (o != okt) return@launch
                // Tilbake til slik det sto, og så det Home Assistant faktisk sier
                ha = ha?.map { x -> forrige[x.id]?.takeIf { x.state == ny }?.let { x.copy(state = it) } ?: x }
                meldFeil("Home Assistant", e, "ha.$domene.$tjeneste") { if (o == okt) kall(domene, tjeneste, data, etter, ider, ny) }
                lastHA()
            } finally { if (domene != "light") iGang = iGang - domene }
        }
    }

    // ---------- sparemål ----------

    private var serverMal = listOf<Sparemal>()
    /** Endringer som ikke er lagret på serveren ennå. Ligger på telefonen, så de overlever dårlig nett og at appen lukkes. */
    private var ventende: List<MalEndring> = runCatching {
        JSONArray(lesKo() ?: "[]").let { a -> (0 until a.length()).map { MalEndring(a.getJSONObject(it)) } }
    }.getOrDefault(emptyList())
    val antallVenter get() = ventende.size
    private val las = Mutex()

    private fun settVentende(v: List<MalEndring>) {
        ventende = v
        skrivKo(JSONArray(v.map { it.tilJson() }).toString())
    }

    private fun endre(e: MalEndring) {
        settVentende(ventende.filter { it.id != e.id } + e)
        mal = flettMal(serverMal, ventende)
        scope.launch { sendMal() }
    }

    fun lagreMal(m: Sparemal) = endre(MalEndring(m.id, m))

    /** Sletter med en gang. Returnerer det «Angre» skal gjøre. */
    fun slettMal(m: Sparemal): () -> Unit {
        val plass = mal.indexOfFirst { it.id == m.id }.coerceAtLeast(0)
        endre(MalEndring(m.id, null))
        return { endre(MalEndring(m.id, m, plass)) }
    }

    /** Leser det som ligger på serveren rett før lagring, så en endring fra en annen enhet ikke skrives over. */
    suspend fun sendMal(stille: Boolean = false): Unit = las.withLock {
        val sendes = ventende
        if (sendes.isEmpty()) return@withLock
        val o = okt
        try {
            val rader = kilde.innstillinger(listOf("sparemal"))
            val ut = flettMal(if (rader.length() > 0) tolkMal(rader.getJSONObject(0).optJSONObject("data")) else emptyList(), sendes)
            if (o != okt) return@withLock
            kilde.lagreInnstilling("sparemal", JSONObject().put("mal", JSONArray(ut.map { it.tilJson() })))
            settVentende(ventende.filterNot { it in sendes })
            if (o != okt) return@withLock
            serverMal = ut
            mal = flettMal(serverMal, ventende)
        } catch (e: CancellationException) { throw e } catch (e: Exception) {
            // Endringen blir liggende på telefonen og sendes ved neste henting
            if (stille) loggFeil("Lagring av sparemål", e, "sparemal.lagre")
            else meldFeil("Lagring av sparemål", e, "sparemal.lagre") { scope.launch { sendMal() } }
        }
    }

    // ---------- brukerbytte og utlogging ----------

    /** Tallene og huset skal ikke bli stående når telefonen settes til en annen eller logges ut. */
    fun tom() {
        okt++
        ha = null; haIkkeOppsatt = false; haFeil = null; standard = HAStandard()
        sparing = null; sparingFeil = null; serverMal = emptyList(); mal = emptyList(); malUtkast = null
        sistHA = null; sistSparing = null
    }

    fun tomAlt() { tom(); settVentende(emptyList()) }

    companion object { const val HUSET = "huset"; const val SPARING = "sparing" }
}
