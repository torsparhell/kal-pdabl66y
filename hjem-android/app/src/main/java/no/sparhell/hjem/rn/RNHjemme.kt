package no.sparhell.hjem.rn

import android.app.Application
import android.content.Context
import android.content.res.Configuration
import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import no.sparhell.handlefelles.HandleLager
import no.sparhell.hjem.Api
import no.sparhell.hjem.ApiFeil
import no.sparhell.hjem.BuildConfig
import no.sparhell.hjem.Dato
import no.sparhell.hjem.Feillogg
import no.sparhell.hjem.VaerTjeneste
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.ZoneId
import java.util.Collections
import java.util.concurrent.TimeUnit

/** Binder broen, koden og React Native-biblioteket til telefonen. Lages først når siden åpnes, så resten av appen er som før. */
class RNHjemme private constructor(private val app: Application) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val lager = app.getSharedPreferences("hjem-rn", Context.MODE_PRIVATE)
    /** Siden som er framme nå */
    var side: FlisActivity? = null

    val kode = RNKode(lager, File(app.filesDir, "hjem-rn"), object : RNVert {
        override val motor get() = HjemRN.MOTOR
        override var kode: String? get() = HjemRN.kode; set(v) { HjemRN.kode = v }
        override fun start() = HjemRN.start(app)
        override fun omstart() = OmstartActivity.start(side ?: app)
    }, scope, ::hentKode, ::logg)

    private val telefon = object : RNTelefon {
        override val profil get() = if (Api.prefs.getString("hvem", "Elisabeth") == "Tor") "Tor" else "Elisabeth"
        override val innlogget get() = Api.innlogget
        override val frakoblet get() = this@RNHjemme.frakoblet
        override val versjon get() = BuildConfig.VERSION_NAME
        override val kant get() = side?.kant ?: emptyMap()
        override val mork get() = (side ?: app).resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        override val kodeinfo get() = kode.info
        override fun husk(): Kart = Json.kart(Json.les(lager.getString("husk", null) ?: "{}")).orEmpty()
        override fun husk(navn: String, verdi: String?) {
            val m = LinkedHashMap(husk())
            if (verdi == null) m.remove(navn) else m[navn] = verdi
            lager.edit().putString("husk", Json.tekst(m)).apply()
        }
        override fun lukkSide() { side?.finish() }
        override suspend fun velgDato(ms: Double) = side?.velgDato(ms)
        override suspend fun rest(metode: String, tabell: String, valg: Map<String, String>): Any? = Json.les(Api.rest(metode, tabell, Api.q(*valg.toList().toTypedArray())))
        override fun logg(sted: String, melding: String) = this@RNHjemme.logg(sted, melding)
    }

    private var frakoblet: String? = null
    val bro = RNBro(scope, telefon, Nett, Lager(File(app.filesDir, FIL), scope), Kilder(), { HjemRN.send(it) }, Dato::iso, { feiltekst(it) },
        oppe = { kode.oppe() }, feilet = { kode.feilet(dod = false) })

    init {
        HjemRN.feil = { e -> scope.launch(Dispatchers.Main) { logg("vegg.rn.kode", "${e.javaClass.simpleName}: ${e.message}".take(1000)); kode.feilet(dod = true) } }
        HjemRN.lytt { json -> scope.launch(Dispatchers.Main) { bro.ta(json) } }
    }

    private fun logg(sted: String, melding: String) = Feillogg.logg(sted, melding, null)

    private suspend fun hentKode(adresse: String): ByteArray = withContext(Dispatchers.IO) {
        Api.http.newBuilder().callTimeout(120, TimeUnit.SECONDS).build().newCall(Request.Builder().url(adresse).build()).execute().use { r ->
            if (!r.isSuccessful) throw ApiFeil(r.code, "Fikk ikke hentet koden")
            r.body!!.bytes()
        }
    }

    /** Går så lenge siden er framme: radene i sanntid, og alt på nytt når forbindelsen har vært nede. */
    suspend fun folg() = coroutineScope {
        val endret = Channel<Unit>(Channel.CONFLATED)
        launch { sanntid(endret) }
        endret.trySend(Unit)
        while (true) {
            // Uten sanntid (treg telefon, dårlig nett) leses det oftere, så «Ligger på iPaden» kommer likevel
            withTimeoutOrNull(if (koblet) 300_000 else 20_000) { endret.receive() }
            try {
                bro.rader.hentAlle { andre -> kode.ta(andre[Rad.KODE]); bro.taAndre(andre) }
                settFrakoblet(null)
            } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) {
                settFrakoblet(if (e is java.io.IOException) "Uten nett" else "Får ikke kontakt")
                if (e !is java.io.IOException) logg("vegg.rn.rader", Feillogg.kode(e))
            }
        }
    }
    private fun settFrakoblet(v: String?) { if (v != frakoblet) { frakoblet = v; bro.meldTilstand() } }

    @Volatile private var koblet = false
    private suspend fun sanntid(endret: Channel<Unit>) {
        var vent = 2_000L
        while (true) {
            val var_ = try { enGang(endret) } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) { false } finally { koblet = false }
            vent = if (var_) 2_000L else minOf(vent * 2, 60_000L)
            delay(vent)
        }
    }
    private suspend fun enGang(endret: Channel<Unit>): Boolean = coroutineScope {
        val nokkel = withContext(Dispatchers.IO) { Api.token() } ?: return@coroutineScope false
        val slutt = CompletableDeferred<Unit>(); var varKoblet = false; val emne = "realtime:hjem-rn"
        val ws = Api.sanntid(object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                val config = JSONObject().put("postgres_changes", JSONArray().put(JSONObject().put("event", "*").put("schema", "public").put("table", "hjem_innstillinger")))
                webSocket.send(JSONObject().put("topic", emne).put("event", "phx_join").put("ref", "1").put("payload", JSONObject().put("config", config).put("access_token", nokkel)).toString())
            }
            override fun onMessage(webSocket: WebSocket, text: String) {
                val o = try { JSONObject(text) } catch (e: Exception) { return }
                if (o.optString("topic") != emne) return
                val p = o.optJSONObject("payload") ?: JSONObject()
                when (o.optString("event")) {
                    "phx_reply" -> if (p.optString("status") != "ok") slutt.complete(Unit) else if (!varKoblet) { varKoblet = true; koblet = true; endret.trySend(Unit) }
                    "phx_error", "phx_close" -> slutt.complete(Unit)
                    "system" -> if (p.optString("status") == "error") slutt.complete(Unit)
                    "postgres_changes" -> p.optJSONObject("data")?.let { d -> scope.launch(Dispatchers.Main) { rad(d, endret) } }
                }
            }
            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) { slutt.complete(Unit) }
            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) { slutt.complete(Unit) }
        })
        val hjerte = launch {
            var runde = 0
            while (true) {
                delay(25_000); runde++
                ws.send(JSONObject().put("topic", "phoenix").put("event", "heartbeat").put("ref", "h$runde").put("payload", JSONObject()).toString())
                if (runde % 36 == 0) withContext(Dispatchers.IO) { Api.token() }?.let { ws.send(JSONObject().put("topic", emne).put("event", "access_token").put("ref", "t$runde").put("payload", JSONObject().put("access_token", it)).toString()) }
            }
        }
        try { slutt.await() } finally { hjerte.cancel(); ws.cancel() }
        varKoblet
    }
    private fun rad(d: JSONObject, endret: Channel<Unit>) {
        if (d.optString("type") == "DELETE") { d.optJSONObject("old_record")?.optString("id")?.let { id -> if (Rad.egen(id)) bro.rader.borte(id) else if (gjelder(id)) endret.trySend(Unit) }; return }
        val r = d.optJSONObject("record") ?: return
        val id = r.optString("id")
        // En stor rad kommer uten innholdet. Da leses alt på nytt.
        if (Rad.egen(id) && r.optJSONObject("data") != null) bro.rader.ta(id, Json.inn(r.get("data")), r.optString("updated_at")) else if (gjelder(id)) endret.trySend(Unit)
    }

    /** Dataene til forhåndsvisningene, i formene fra hjem-rn/fliser/data.ts */
    private class Kilder : RNKilder {
        private suspend fun liste(tabell: String, vararg q: Pair<String, String>): List<Kart> = Json.kartliste(Json.les(Api.rest("GET", tabell, Api.q(*q)))).orEmpty()
        private fun ms(s: Any?): Double = (s as? String)?.let { runCatching { java.time.OffsetDateTime.parse(it).toInstant().toEpochMilli().toDouble() }.getOrNull() } ?: 0.0

        override suspend fun hent(navn: String): Any? = when (navn) {
            "handleliste" -> { handle(); HandleLager.varer.map { mapOf("id" to it.id, "tekst" to it.tekst, "ferdig" to false) } }
            "handleliste.pleier" -> { handle(); HandleLager.kjente.map { mapOf("tekst" to it.tekst, "ganger" to it.ganger.toDouble()) } }
            "huskeliste" -> liste("hjem_liste", "select" to "id,tekst,done,frist,laget_av", "liste" to "eq.huske", "or" to "(done.eq.false,done_at.gte.${Instant.now().minusSeconds(6 * 3600)})", "order" to "created_at")
                .map { mapOf("id" to it["id"], "tekst" to it["tekst"], "ferdig" to (it["done"] == true), "frist" to it["frist"], "av" to it["laget_av"]) }
            "beskjeder" -> liste("hjem_beskjed", "select" to "*", "arkivert" to "eq.false", "order" to "created_at.desc", "limit" to "20").map {
                mapOf("id" to it["id"], "fra" to (it["fra"] as? String ?: ""), "til" to it["til"], "tekst" to it["tekst"], "tegning" to it["tegning"], "hjerte" to it["hjerte"], "sett" to (it["sett_at"] is String), "tid" to ms(it["created_at"]))
            }
            "hus" -> {
                val s = Json.kart(Json.les(Api.funksjon("ha-status", JSONObject().put("v", 2)))).orEmpty()
                if (s["ikkeOppsatt"] == true) null else Json.kartliste(s["entiteter"]).orEmpty().map { e ->
                    mapOf("id" to e["id"], "navn" to e["navn"], "slag" to (e["slag"] as? String ?: "maler"), "tilstand" to (e["state"] ?: ""), "attr" to (Json.kart(e["attr"]) ?: emptyMap<String, Any>()), "kan" to (e["kan"] as? List<*> ?: emptyList<String>()), "rom" to e["rom"])
                }
            }
            "vaer" -> vaer()
            "skjerm" -> mapOf("profil" to (Api.prefs.getString("hvem", "Elisabeth") ?: "Elisabeth"), "naer" to false, "besok" to false, "sistRort" to System.currentTimeMillis().toDouble(), "nett" to true)
            else -> null
        }
        private suspend fun handle() {
            if (HandleLager.lastet) return
            HandleLager.last()
            withTimeoutOrNull(8000) { snapshotFlow { HandleLager.lastet }.first { it } } ?: throw java.io.IOException("Fikk ikke hentet handlelista")
        }

        private suspend fun vaer(): Any? {
            val d = Json.kart(liste("hjem_innstillinger", "select" to "data", "id" to "eq.sted").firstOrNull()?.get("data")) ?: return null
            val lat = d["lat"] as? Double ?: return null; val lon = d["lon"] as? Double ?: return null
            val timer = VaerTjeneste.hent(lat, lon).timer.filter { it.tid.isAfter(Instant.now().minusSeconds(3600)) }
            val sone = ZoneId.systemDefault()
            fun t(x: no.sparhell.hjem.VaerTime) = mapOf("tid" to x.tid.toEpochMilli().toDouble(), "temp" to x.temp, "nedbor" to (x.nedbor?.takeIf { !it.isNaN() } ?: 0.0), "vind" to x.vind, "symbol" to (x.symbol ?: "cloudy"))
            val dager = timer.groupBy { it.tid.atZone(sone).toLocalDate() }.toSortedMap().map { (dato, l) ->
                mapOf("dato" to dato.toString(), "min" to l.minOf { it.temp }, "maks" to l.maxOf { it.temp }, "nedbor" to l.sumOf { x -> x.nedbor?.takeIf { !it.isNaN() } ?: 0.0 },
                    "symbol" to (l.minByOrNull { Math.abs(it.tid.atZone(sone).hour - 13) }?.symbol ?: "cloudy"))
            }
            return listOf(mapOf("sted" to (d["navn"] as? String ?: "Hjemme"), "timer" to timer.map(::t), "dager" to dager, "naa" to timer.firstOrNull()?.let(::t)))
        }
        override suspend fun tabell(k: Tillatt.Kilde): Any? = Json.les(Api.rest("GET", k.tabell, Api.q(*k.valg.toList().toTypedArray())))
    }

    private object Nett : RadNett {
        private const val T = "hjem_innstillinger"
        override val innlogget get() = Api.innlogget
        /** Et svar som ikke er en liste, er en feil. Lest som «ingen rader» ville hele veggen sett slettet ut. */
        private fun svar(s: String) = Json.kartliste(Json.les(s)) ?: throw ApiFeil(502, "Uventet svar fra serveren")
        override suspend fun hent(id: String) = svar(Api.rest("GET", T, Api.q("select" to "id,data,updated_at", "id" to id)))
        override suspend fun hentAlle() = svar(Api.rest("GET", T, Api.q("select" to "id,data", "or" to "(id.like.hjem.prove*,id.like.hjem.rn.valg.*,id.like.hjem.vegg*,id.eq.hjem.tillatt)")))
        private fun kropp(v: Any, tid: String) = JSONObject().put("data", JSONObject().put("v", Json.ut(v))).put("updated_at", tid)
        override suspend fun skriv(id: String, v: Any, tid: String) { Api.rest("POST", T, Api.q("on_conflict" to "id"), kropp(v, tid).put("id", id).toString(), "resolution=merge-duplicates,return=minimal") }
        override suspend fun skrivHvis(id: String, v: Any, tid: String, lest: String?): Boolean = svar(
            if (lest != null) Api.rest("PATCH", T, Api.q("id" to "eq.$id", "updated_at" to "eq." + lest.replace("+00:00", "Z"), "select" to "id"), kropp(v, tid).toString(), "return=representation")
            else Api.rest("POST", T, Api.q("on_conflict" to "id", "select" to "id"), kropp(v, tid).put("id", id).toString(), "resolution=ignore-duplicates,return=representation"),
        ).isNotEmpty()
        override suspend fun slett(id: String) = Api.slett(T, id)
    }

    /** Skrives i rekkefølge utenfor hovedtråden, og aldri halvferdig */
    private class Lager(private val fil: File, scope: CoroutineScope) : RadLager {
        private val nye = Channel<Kart>(Channel.CONFLATED)
        private var sist: Kart? = null
        init {
            scope.launch(Dispatchers.IO) {
                for (v in nye) runCatching { val n = File(fil.path + ".ny"); n.writeText(Json.tekst(v)); n.renameTo(fil) }
            }
        }
        override fun les(): Kart? = sist ?: runCatching { Json.kart(Json.les(fil.readText())) }.getOrNull().also { sist = it }
        override fun skriv(v: Kart) { sist = v; nye.trySend(v) }
    }

    companion object {
        private var den: RNHjemme? = null
        fun hent(c: Context): RNHjemme = den ?: RNHjemme(c.applicationContext as Application).also { den = it }

        private var lett = false
        /** Endringer fra siden som ikke er sendt ennå, sendes også når forsiden er framme, og etter at appen har vært lukket. Uten det
         *  siste ble de borte uten et ord når noen logget ut. Lager ingenting når det ikke ligger noe og venter. */
        suspend fun sendVentende() {
            val c = Api.app
            if (den == null && !lett && c != null) { lett = true; if (withContext(Dispatchers.IO) { harUsendt(File(c.filesDir, FIL)) }) hent(c) }
            den?.bro?.rader?.send()
        }
        internal fun harUsendt(f: File) = runCatching { (Json.kart(Json.les(f.readText()))?.get("usendt") as? List<*>)?.isNotEmpty() == true }.getOrDefault(false)
        val antallVenter get() = den?.bro?.rader?.antallVenter ?: 0
        /** Logget ut: ingenting av det siden har hentet, ligger igjen */
        fun tomAlt() {
            den?.bro?.tomAlt()
            val c = (den?.app ?: Api.app) ?: return
            File(c.filesDir, FIL).delete()
            c.getSharedPreferences("hjem-rn", Context.MODE_PRIVATE).edit().remove("husk").apply()
        }
        private const val FIL = "hjem-rn-rader.json"
        private fun gjelder(id: String) = id == Rad.KODE || id == Rad.TILLATT || id.startsWith(Rad.VEGGER) || id.startsWith("hjem.vegg.") || id.startsWith(Rad.EGNE) || id.startsWith(Rad.VALG)
        fun feiltekst(e: Exception): Pair<String, String> = when {
            e is java.io.IOException -> "Ingen nett. Prøv igjen når du er på nett."
            e is ApiFeil && e.kode == 401 -> "Du er ikke logget inn."
            else -> "Noe gikk galt. Prøv igjen."
        } to Feillogg.kode(e)
    }
}
