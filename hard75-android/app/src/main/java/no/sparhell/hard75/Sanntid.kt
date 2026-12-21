package no.sparhell.hard75

import android.content.Context
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit
import no.sparhell.felles.Konto
import no.sparhell.felles.SUPABASE_NOKKEL
import no.sparhell.felles.SUPABASE_URL

/**
 * Live synk (Tor 14.12.2026) med Supabase Realtime: abonnerer på endringer i vaner_data (vannet fra Vaner)
 * og trening_data (75 Hard fra en annen telefon). RLS gjelder, så hun får bare sine egne rader.
 * Bare mens appen er i forgrunnen: [start] ved ON_RESUME, [stopp] ved ON_PAUSE.
 */
object Sanntid {
    private val klient by lazy { OkHttpClient.Builder().pingInterval(30, TimeUnit.SECONDS).build() }
    private var ws: WebSocket? = null
    private var jobb: Job? = null
    private var ref = 0
    private var sendtToken: String? = null
    @Volatile private var aktiv = false
    private var vanerVent: Job? = null
    private var treningVent: Job? = null

    private val emner = listOf("vaner_data", "trening_data")

    fun start(ctx: Context, dato: () -> java.time.LocalDate) {
        if (aktiv) return
        aktiv = true
        jobb = Sky.scope.launch {
            var pause = 2_000L
            while (isActive && aktiv) {
                val token = Konto.token(ctx)
                if (token == null) { delay(30_000); continue }
                val lukket = kotlinx.coroutines.CompletableDeferred<Unit>()
                val url = SUPABASE_URL.replace("https://", "wss://") + "/realtime/v1/websocket?apikey=$SUPABASE_NOKKEL&vsn=1.0.0"
                ws = klient.newWebSocket(Request.Builder().url(url).build(), object : WebSocketListener() {
                    override fun onOpen(webSocket: WebSocket, response: Response) {
                        pause = 2_000L
                        sendtToken = token
                        emner.forEach { t ->
                            val config = JSONObject().put("postgres_changes", JSONArray().put(
                                JSONObject().put("event", "*").put("schema", "public").put("table", t)))
                            send(webSocket, "realtime:public:$t", "phx_join", JSONObject().put("config", config).put("access_token", token))
                        }
                    }
                    override fun onMessage(webSocket: WebSocket, text: String) = melding(ctx, text, dato)
                    override fun onClosed(webSocket: WebSocket, code: Int, reason: String) { lukket.complete(Unit) }
                    override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) { lukket.complete(Unit) }
                })
                // Hjerteslag hvert 25. sekund, og ny tilgangsnøkkel når den er fornyet.
                val slag = launch {
                    while (isActive) {
                        delay(25_000)
                        val w = ws ?: break
                        send(w, "phoenix", "heartbeat", JSONObject())
                        val ny = Konto.token(ctx)
                        if (ny != null && ny != sendtToken) {
                            emner.forEach { t -> send(w, "realtime:public:$t", "access_token", JSONObject().put("access_token", ny)) }
                            sendtToken = ny
                        }
                    }
                }
                lukket.await()
                slag.cancel()
                ws = null
                if (!aktiv) break
                delay(pause)
                pause = (pause * 2).coerceAtMost(60_000L)
            }
        }
    }

    fun stopp() {
        aktiv = false
        ws?.close(1000, "bakgrunn")
        ws = null
        jobb?.cancel(); jobb = null
    }

    private fun send(w: WebSocket, emne: String, hendelse: String, payload: JSONObject) {
        ref += 1
        w.send(JSONObject().put("topic", emne).put("event", hendelse).put("payload", payload).put("ref", ref.toString()).toString())
    }

    private fun melding(ctx: Context, tekst: String, dato: () -> java.time.LocalDate) {
        val m = runCatching { JSONObject(tekst) }.getOrNull() ?: return
        if (m.optString("event") != "postgres_changes") return
        val data = m.optJSONObject("payload")?.optJSONObject("data") ?: return
        when (data.optString("table")) {
            "vaner_data" -> {
                vanerVent?.cancel()
                vanerVent = Sky.scope.launch { delay(500); VanerVann.hent(ctx, dato()) }
            }
            "trening_data" -> {
                val app = data.optJSONObject("record")?.optString("app")
                if (app != null && app.isNotEmpty() && app != "hard75") return
                treningVent?.cancel()
                treningVent = Sky.scope.launch { delay(800); Sky.hent(ctx) }
            }
        }
    }
}
