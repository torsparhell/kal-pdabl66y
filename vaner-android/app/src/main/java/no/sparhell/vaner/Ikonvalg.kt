package no.sparhell.vaner

// Tre tegnede forslag til app-ikon i Claude-chatten (23.12.2026). Vaner har sin egen kopi av denne fila (alt under package-linja er likt,
// trening/tester/ikon_test.py passer på det). Forslagene hentes fra elisabeth_ikoner, og bare når et svar har knappen «ikoner».
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.json.JSONArray

/** Ett forslag. [apen]: kan velges nå. [valgt]: ble ikonet til appen. */
data class IkonForslag(val nr: Int, val navn: String, val bakgrunn: Color, val lag: List<Pair<Path, Color>>, val mono: Path, val apen: Boolean, val valgt: Boolean)

object Ikonvalg {
    /** Under hvilke svar skal forslagene vises? Knappen kan ha flere deler («ikoner+oppdater»). */
    fun harIkoner(knapp: String?) = "ikoner" in knapp.orEmpty().split("+")
    fun harOppdater(knapp: String?) = "oppdater" in knapp.orEmpty().split("+")
    fun sti(melding: String) = "/rest/v1/elisabeth_ikoner?select=nr,navn,bakgrunn,lag,mono,app,lukket&melding=eq.$melding&order=nr"
    /** Det som sendes når hun har valgt: tallet først, så Claude alltid vet hvilket det er. */
    fun melding(nr: Int?, tekst: String) = if (nr == null) tekst else if (tekst.isBlank()) "Ikon $nr" else "Ikon $nr. $tekst"

    private fun farge(s: String): Color { require(Regex("#[0-9A-F]{6}").matches(s)); return Color(("FF" + s.drop(1)).toLong(16)) }
    private fun form(d: String) = PathParser().parsePathString(d).toPath()
    /** Null når svaret ikke er nøyaktig tre hele forslag. Da vises «Prøv igjen», aldri halve tegninger. */
    fun les(json: String?): List<IkonForslag>? = runCatching {
        val a = JSONArray(json!!)
        (0 until a.length()).map { i ->
            val o = a.getJSONObject(i); val l = o.getJSONArray("lag"); val valgt = !o.isNull("app")
            IkonForslag(o.getInt("nr"), o.getString("navn"), farge(o.getString("bakgrunn")),
                (0 until l.length()).map { l.getJSONObject(it).let { x -> form(x.getString("d")) to farge(x.getString("farge")) } },
                form(o.getString("mono")).apply { fillType = PathFillType.EvenOdd }, !valgt && o.isNull("lukket"), valgt)
        }.takeIf { it.size == 3 }
    }.getOrNull()
}

/** Ikonet slik det ser ut på telefonen. Android viser de midterste 72 av 108 rutene. [ensfarget]: silhuetten i temaets farger. */
@Composable
fun IkonBilde(ikon: IkonForslag, storrelse: Dp, ensfarget: Boolean = false, modifier: Modifier = Modifier) {
    val bak = if (ensfarget) MaterialTheme.colorScheme.surfaceContainerHighest else ikon.bakgrunn
    val foran = MaterialTheme.colorScheme.primary
    Canvas(modifier.size(storrelse).clip(RoundedCornerShape(28))) {
        drawRect(bak)
        val s = size.minDimension / 72f
        withTransform({ scale(s, s, androidx.compose.ui.geometry.Offset.Zero); translate(-18f, -18f) }) {
            if (ensfarget) drawPath(ikon.mono, foran) else ikon.lag.forEach { (p, f) -> drawPath(p, f) }
        }
    }
}

/** De tre forslagene under svaret fra Claude: i farger, og ensfarget under. Et trykk velger, og ingenting sendes før hun trykker send. */
@Composable
fun IkonForslagene(melding: String, valgtNr: Int?, oppfrisk: Any?, hent: suspend (String) -> String?, onVelg: (IkonForslag) -> Unit) {
    var ikoner by remember(melding) { mutableStateOf<List<IkonForslag>?>(null) }
    var henter by remember(melding) { mutableStateOf(true) }
    val scope = rememberCoroutineScope()
    suspend fun last() { henter = true; Ikonvalg.les(hent(Ikonvalg.sti(melding)))?.let { ikoner = it }; henter = false }
    // [oppfrisk]: når samtalen går videre, kan forslagene være brukt.
    LaunchedEffect(melding, oppfrisk) { if (ikoner == null || ikoner!!.any { it.apen }) last() }
    val vis = ikoner
    if (vis == null) {
        if (henter) CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp)
        else Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Ikonene ble ikke hentet.", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            TextButton(onClick = { scope.launch { last() } }) { Text("Hent ikonene") }
        }
        return
    }
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        vis.forEach { i ->
            val merket = i.valgt || (i.apen && i.nr == valgtNr)
            Surface(
                onClick = { onVelg(i) }, enabled = i.apen, shape = RoundedCornerShape(18.dp), color = MaterialTheme.colorScheme.surfaceContainer,
                border = if (merket) BorderStroke(2.dp, MaterialTheme.colorScheme.primary) else null,
                modifier = Modifier.weight(1f).fillMaxHeight().semantics { selected = merket; contentDescription = "Ikon ${i.nr}: ${i.navn}" + if (i.valgt) ", valgt" else "" },
            ) {
                Column(Modifier.padding(horizontal = 6.dp, vertical = 12.dp).clearAndSetSemantics {}, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Box {
                        IkonBilde(i, 76.dp)
                        if (merket) Surface(shape = CircleShape, color = MaterialTheme.colorScheme.surfaceContainer, modifier = Modifier.align(Alignment.TopEnd).offset(7.dp, (-7).dp)) {
                            Icon(Icons.Filled.CheckCircle, null, Modifier.size(24.dp), tint = MaterialTheme.colorScheme.primary)
                        }
                    }
                    IkonBilde(i, 44.dp, ensfarget = true)
                    Text("${i.nr} ${i.navn}", style = MaterialTheme.typography.labelLarge, textAlign = TextAlign.Center)
                }
            }
        }
    }
    Text("Øverst i farger. Under slik det blir når telefonen viser ikonene ensfarget.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

/** Det valgte ikonet over skrivefeltet, til det sendes eller tas bort. */
@Composable
fun ValgtIkon(nr: Int, onFjern: () -> Unit) {
    InputChip(
        selected = true, onClick = onFjern, label = { Text("Ikon $nr er valgt") }, modifier = Modifier.padding(start = 6.dp, bottom = 4.dp),
        trailingIcon = { Icon(Icons.Filled.Close, "Fjern valget", Modifier.size(18.dp)) },
    )
}
// prøve
