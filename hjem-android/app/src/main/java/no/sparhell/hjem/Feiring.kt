package no.sparhell.hjem

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.size
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.sin
import kotlin.random.Random

/** Ett trykk på en knapp hjemme (chore_log.feires er bare satt for fysiske knapper). */
data class Trykk(val id: String, val tekst: String, val poeng: Int)

/** Hører etter nye rader i chore_log. Samme feiring som felles/Sources/Felles/Feiring.swift (Tor 21.12.2026, skisse A). */
object FeiringLive {
    val ko = Channel<Trykk>(50)
    private val sett = ArrayDeque<String>()

    /** Kjøres mens appen er synlig. Kobler til på nytt når forbindelsen brytes. */
    suspend fun lytt(endret: () -> Unit) {
        var vent = 2_000L
        while (true) {
            val varKoblet = try { enGang(endret) } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) { false }
            vent = if (varKoblet) 2_000L else minOf(vent * 2, 60_000L)
            delay(vent)
        }
    }

    private suspend fun enGang(endret: () -> Unit): Boolean = coroutineScope {
        val nokkel = withContext(Dispatchers.IO) { Api.token() } ?: return@coroutineScope false
        val slutt = CompletableDeferred<Unit>()
        var koblet = false
        val emne = "realtime:feiring"
        val ws = Api.sanntid(object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                val config = JSONObject().put("postgres_changes", JSONArray().put(
                    JSONObject().put("event", "INSERT").put("schema", "public").put("table", "chore_log")))
                webSocket.send(JSONObject().put("topic", emne).put("event", "phx_join").put("ref", "1")
                    .put("payload", JSONObject().put("config", config).put("access_token", nokkel)).toString())
            }
            override fun onMessage(webSocket: WebSocket, text: String) {
                val o = try { JSONObject(text) } catch (e: Exception) { return }
                if (o.optString("topic") != emne) return
                val p = o.optJSONObject("payload") ?: JSONObject()
                when (o.optString("event")) {
                    "phx_reply" -> if (p.optString("status") == "ok") koblet = true else slutt.complete(Unit)
                    "phx_error", "phx_close" -> slutt.complete(Unit)
                    "system" -> if (p.optString("status") == "error") slutt.complete(Unit)
                    "postgres_changes" -> p.optJSONObject("data")?.optJSONObject("record")?.let { ny(it); endret() }
                }
            }
            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) { slutt.complete(Unit) }
            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) { slutt.complete(Unit) }
        })
        val hjerte = launch {
            var runde = 0
            while (true) {
                delay(25_000)
                runde++
                ws.send(JSONObject().put("topic", "phoenix").put("event", "heartbeat").put("ref", "h$runde").put("payload", JSONObject()).toString())
                // Innloggingen varer en time – gi forbindelsen en ny i god tid
                if (runde % 36 == 0) withContext(Dispatchers.IO) { Api.token() }?.let {
                    ws.send(JSONObject().put("topic", emne).put("event", "access_token").put("ref", "t$runde")
                        .put("payload", JSONObject().put("access_token", it)).toString())
                }
            }
        }
        try { slutt.await() } finally { hjerte.cancel(); ws.cancel() }
        koblet
    }

    @Synchronized
    private fun ny(r: JSONObject) {
        val p = r.optInt("feires", 0)
        val id = r.optString("id")
        if (p <= 0 || id.isEmpty() || id in sett) return
        sett.addLast(id)
        if (sett.size > 50) sett.removeFirst()
        ko.trySend(Trykk(id, (r.str("label") ?: "").ifEmpty { "Gjort" }, p))
    }
}

private class Bit {
    val vinkel = Random.nextDouble(0.0, 2 * PI)
    val fart = Random.nextDouble(0.25, 1.0)
    val snurr = Random.nextDouble(-700.0, 700.0)
    val bredde = Random.nextDouble(7.0, 13.0)
    val farge = listOf(Color(0xFFF4C542), Color.White, Color(0xFF7FD1AE), Color(0xFFF08A5D), Color(0xFF6EB5FF)).random()
}

/** Legges øverst i appen. Tar ikke imot trykk. E-ink får rolig svart uten konfetti. */
@Composable
fun FeiringVisning(eink: Boolean) {
    var naa by remember { mutableStateOf<Trykk?>(null) }
    val sirkel = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        while (true) {
            var t = FeiringLive.ko.receive()
            naa = t
            if (eink) sirkel.snapTo(1f) else launch { sirkel.snapTo(0f); sirkel.animateTo(1f, tween(260)) }
            while (true) {
                // Står i 1,2 sekund, men viker etter 0,45 når neste trykk alt er kommet
                var neste: Trykk? = null
                delay(450)
                for (i in 0 until 15) { neste = FeiringLive.ko.tryReceive().getOrNull(); if (neste != null) break; delay(50) }
                t = neste ?: break
                naa = t
            }
            naa = null
        }
    }
    val t = naa ?: return
    BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        val minst = minOf(maxWidth, maxHeight)
        val tetthet = LocalDensity.current
        Canvas(Modifier.fillMaxSize()) {
            drawCircle(if (eink) Color.Black else Color(0xFF1F6B54), radius = hypot(size.width, size.height) * 0.55f * sirkel.value)
        }
        androidx.compose.runtime.key(t.id) {
            val sprett = remember { Animatable(if (eink) 1f else 0.4f) }
            val tid = remember { Animatable(0f) }
            val biter = remember { List(70) { Bit() } }
            LaunchedEffect(Unit) {
                if (eink) return@LaunchedEffect
                launch { sprett.animateTo(1f, spring(dampingRatio = 0.55f, stiffness = Spring.StiffnessMedium)) }
                tid.animateTo(1.2f, tween(1200, easing = LinearEasing))
            }
            if (!eink) Canvas(Modifier.fillMaxSize()) {
                val s = tid.value
                val ut = 1 - (1 - minOf(1f, s / 0.9f)).pow(3)
                val radius = max(size.width, size.height) * 0.62f
                val synlig = (1 - max(0f, s - 0.6f) / 0.6f).coerceIn(0f, 1f)
                biter.forEach { b ->
                    val x = size.width / 2 + (cos(b.vinkel) * b.fart).toFloat() * radius * ut
                    val y = size.height / 2 + (sin(b.vinkel) * b.fart).toFloat() * radius * ut + 180.dp.toPx() * s * s
                    val w = b.bredde.toFloat().dp.toPx()
                    rotate((b.snurr * s).toFloat(), Offset(x, y)) {
                        drawRect(b.farge, Offset(x - w / 2, y - w * 0.75f), Size(w, w * 1.5f), alpha = synlig)
                    }
                }
            }
            Column(
                Modifier.padding(horizontal = 28.dp).graphicsLayer { scaleX = sprett.value; scaleY = sprett.value },
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
            ) {
                fun sp(d: androidx.compose.ui.unit.Dp) = with(tetthet) { d.toSp() }
                Icon(Icons.Filled.CheckCircle, null, Modifier.size(minst * 0.17f), tint = Color.White)
                Text("+${t.poeng}", color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = sp(minst * 0.27f), lineHeight = sp(minst * 0.31f))
                Text(t.tekst, color = Color.White, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center,
                    fontSize = sp(maxOf(20.dp, minst * 0.06f)), lineHeight = sp(maxOf(26.dp, minst * 0.075f)))
            }
        }
    }
}
