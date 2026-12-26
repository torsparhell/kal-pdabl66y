package no.sparhell.hjem

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.dp

fun farge(hex: String): Color = try {
    Color(android.graphics.Color.parseColor(if (hex.startsWith("#")) hex else "#$hex"))
} catch (e: Exception) {
    Color(0xFFFF2D55)
}

/** Fargen en strek tegnes med. Svart på mørk flate syntes nesten ikke: i mørk modus vises den hvit, som på iPhone, Mac og
 *  nettsiden (kontroll 26.12.2026). Det som er lagret, endres ikke. */
fun strekFarge(hex: String, mork: Boolean): Color {
    val c = farge(hex)
    return if (mork && maxOf(c.red, c.green, c.blue) < 0x50 / 255f) Color.White else c
}

/** Tegner strekene i en tegning (samme beregning som iPhone-appen og nettsiden). `mork`: flaten bak er mørk. */
fun DrawScope.tegnStreker(streker: List<Strek>, eink: Boolean, mork: Boolean = false) {
    val w = size.width
    val h = size.height
    for (s in streker) {
        if (s.p.isEmpty()) continue
        val pts = s.p.map { Offset((it[0] * w).toFloat(), (it[1] * h).toFloat()) }
        val path = Path()
        path.moveTo(pts[0].x, pts[0].y)
        if (pts.size == 1) path.lineTo(pts[0].x + 0.1f, pts[0].y)
        for (i in 1 until pts.size - 1) {
            val mx = (pts[i].x + pts[i + 1].x) / 2
            val my = (pts[i].y + pts[i + 1].y) / 2
            path.quadraticBezierTo(pts[i].x, pts[i].y, mx, my)
        }
        if (pts.size > 1) path.lineTo(pts.last().x, pts.last().y)
        val snitt = s.p.sumOf { it[2] } / s.p.size
        val bredde = (s.w * (0.6 + snitt) * 1.6 * w / 1000).toFloat()
        drawPath(path, if (eink) Color.Black else strekFarge(s.c, mork), style = Stroke(width = bredde, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

@Composable
fun TegningVisning(t: Tegning, eink: Boolean, modifier: Modifier = Modifier) {
    val mork = MaterialTheme.colorScheme.surfaceVariant.luminance() < 0.5f
    Canvas(
        modifier
            .fillMaxWidth()
            .aspectRatio((t.w / maxOf(t.h, 0.1)).toFloat())
            .clip(RoundedCornerShape(12.dp))
            .background(MaterialTheme.colorScheme.surfaceVariant)
    ) { tegnStreker(t.strokes, eink, mork) }
}

/** Tegneflate med finger eller penn (trykkfølsom med penn). */
@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@Composable
fun Tegneflate(streker: SnapshotStateList<Strek>, valgtFarge: () -> String, eink: Boolean, modifier: Modifier = Modifier) {
    val tikk = androidx.compose.runtime.remember { androidx.compose.runtime.mutableIntStateOf(0) }
    // Streken under fingeren ligger i et eget lag, så de ferdige strekene ikke tegnes på nytt for hver bevegelse (yt-hjem-6)
    val aktiv = androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf<Strek?>(null) }
    val mork = MaterialTheme.colorScheme.surfaceVariant.luminance() < 0.5f
    Box(
        modifier
            .fillMaxWidth()
            .aspectRatio(4f / 3f)
            .clip(RoundedCornerShape(12.dp))
            .background(MaterialTheme.colorScheme.surfaceVariant)
            .pointerInput(Unit) {
                fun pt(c: PointerInputChange) = doubleArrayOf(
                    (c.position.x / size.width).toDouble().coerceIn(0.0, 1.0),
                    (c.position.y / size.height).toDouble().coerceIn(0.0, 1.0),
                    if (c.type == PointerType.Stylus) c.pressure.toDouble().coerceIn(0.1, 1.0) else 0.5,
                )
                awaitEachGesture {
                    val ned = awaitFirstDown()
                    ned.consume()
                    val punkter = mutableStateListOf(pt(ned))
                    val strek = Strek(valgtFarge(), 6.0, punkter)
                    aktiv.value = strek
                    streker.add(strek)
                    try { while (true) {
                        val ev = awaitPointerEvent()
                        val c = ev.changes.firstOrNull { it.id == ned.id } ?: break
                        if (!c.pressed) break
                        c.historical.forEach { hp ->
                            punkter.add(doubleArrayOf(
                                (hp.position.x / size.width).toDouble().coerceIn(0.0, 1.0),
                                (hp.position.y / size.height).toDouble().coerceIn(0.0, 1.0),
                                punkter.last()[2],
                            ))
                        }
                        punkter.add(pt(c))
                        c.consume()
                        tikk.intValue++
                    } } finally { aktiv.value = null }
                }
            }
    ) {
        Canvas(Modifier.fillMaxSize().graphicsLayer()) {
            val naa = aktiv.value
            tegnStreker(streker.filter { it !== naa }, eink, mork)
        }
        Canvas(Modifier.fillMaxSize().graphicsLayer()) {
            tikk.intValue
            aktiv.value?.let { tegnStreker(listOf(it), eink, mork) }
        }
    }
}

