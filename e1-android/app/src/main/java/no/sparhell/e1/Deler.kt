package no.sparhell.e1

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** Gjørys egne farger: plomme og rosa. Ingen rødfarge – det som haster, er mørk plomme. */
data class Drakt(val papir: Color, val blekk: Color, val dus: Color, val linje: Color, val plomme: Color, val rose: Color, val kort: Color, val liste: Color, val listeBunn: Color)

val LysDrakt = Drakt(Color(0xFFFFF6F0), Color(0xFF4B1D3A), Color(0xFF7A4A68), Color(0xFFE3CCD6), Color(0xFF7A3563), Color(0xFFA8506F), Color(0xFFFBE8E8), Color(0xFF5B3A86), Color(0xFF472B6C))
val MorkDrakt = Drakt(Color(0xFF1D1726), Color(0xFFF7E9F2), Color(0xFFC9AFC4), Color(0xFF453653), Color(0xFFB868A0), Color(0xFFC46C8B), Color(0xFF2C2238), Color(0xFF3B2659), Color(0xFF2C1B45))
val LocalDrakt = staticCompositionLocalOf { LysDrakt }

/** Bladformen går igjen på fliser, knapper og kort. */
val Blad = RoundedCornerShape(topStart = 5.dp, topEnd = 24.dp, bottomEnd = 5.dp, bottomStart = 24.dp)
val LiteBlad = RoundedCornerShape(topStart = 3.dp, topEnd = 14.dp, bottomEnd = 3.dp, bottomStart = 14.dp)
val Lapp = RoundedCornerShape(6.dp)

private val romFarger = listOf(0xFFA8506F, 0xFF96477A, 0xFF7F4488, 0xFF6A4C93, 0xFF574285, 0xFF4E3A6E).map { Color(it) }
/** To og to rom får samme farge, fra rose øverst til natt nederst. */
fun romFarge(nr: Int): Color = romFarger[(nr / 2) % romFarger.size]
fun mork(c: Color, f: Float = 0.84f) = Color(c.red * f, c.green * f, c.blue * f)
fun hexFarge(s: String): Color = runCatching { Color(android.graphics.Color.parseColor(s)) }.getOrDefault(Color(0xFFF0B99F))

private fun sti(d: String) = PathParser().parsePathString(d).toPath()

// ---------- Figurene ----------
private val hjerteSti by lazy { sti("M12 21C5 15 1 11 1 6.600C1 3 4 1 6.800 1C9 1 11 2.300 12 4.300C13 2.300 15 1 17.200 1C20 1 23 3 23 6.600C23 11 19 15 12 21Z") }
private val flaggermusSti by lazy { sti("M0 3Q7 0 11 6L13 2.500L15 4.500L17 2.500L19 6Q23 0 30 3Q26 6 26 11Q21 8 18.500 13L15 17L11.500 13Q9 8 4 11Q4 6 0 3Z") }

@Composable
fun Hjerter(antall: Int, farge: Color, modifier: Modifier = Modifier, av: Int = antall, storrelse: Dp = 13.dp) {
    Row(modifier.semantics { contentDescription = if (antall == 0) "Ingen innsats" else "Innsats $antall" }, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        for (i in 1..av) Canvas(Modifier.size(storrelse)) {
            val s = size.width / 24f
            withTransform({ scale(s, s, Offset.Zero) }) { if (i <= antall) drawPath(hjerteSti, farge) else drawPath(hjerteSti, farge, style = Stroke(1.8f)) }
        }
    }
}

fun DrawScope.flaggermus(x: Float, y: Float, bredde: Float, farge: Color) =
    withTransform({ translate(x, y); scale(bredde / 30f, bredde / 30f, Offset.Zero) }) { drawPath(flaggermusSti, farge) }

/** Figurene en person kan velge mellom. Tegnet for Gjøry. */
val Figurer: Map<String, Pair<String, String>> = linkedMapOf(
    "maane" to ("Måne" to "M15 3A10 10 0 1 0 21 15A8 8 0 0 1 15 3M18 5V9M16 7H20"),
    "flaggermus" to ("Flaggermus" to "M2 8Q7 5 9.500 9.500L10.500 7L12 8.500L13.500 7L14.500 9.500Q17 5 22 8Q19 10 19 14Q16 12 14.500 15L12 18L9.500 15Q8 12 5 14Q5 10 2 8Z"),
    "lys" to ("Stearinlys" to "M8 11H16V21H8ZM12 11V8M12 8Q9 6 12 2Q15 6 12 8M5 21H19"),
    "sopp" to ("Sopp" to "M3 12Q3 4 12 4Q21 4 21 12ZM10 12L9 20H15L14 12M8 8H8.200M13 7.500H13.200M17 9.500H17.200"),
    "fjaer" to ("Fjær" to "M4 20Q8 6 20 4Q19 15 8 16M4 20L14 10M10 14H14"),
    "krukke" to ("Krukke" to "M8 3H16M9 3V7Q5 10 5 14Q5 21 12 21Q19 21 19 14Q19 10 15 7V3M6 13H18"),
)

@Composable
fun Figur(figur: String, farge: Color, storrelse: Dp, beskrivelse: String? = null) {
    val vei = remember(figur) { sti((Figurer[figur] ?: Figurer.getValue("maane")).second) }
    Canvas(Modifier.size(storrelse).then(if (beskrivelse != null) Modifier.semantics { contentDescription = beskrivelse } else Modifier)) {
        val s = size.width / 24f
        withTransform({ scale(s, s, Offset.Zero) }) { drawPath(vei, farge, style = Stroke(1.7f, cap = StrokeCap.Round, join = StrokeJoin.Round)) }
    }
}

@Composable
fun PersonLapp(p: Person, modifier: Modifier = Modifier, medNavn: Boolean = true) {
    Row(modifier.clip(LiteBlad).background(hexFarge(p.farge)).padding(horizontal = 9.dp, vertical = 5.dp), verticalAlignment = Alignment.CenterVertically) {
        Figur(p.figur, Color(0xFF3A1730), 18.dp, if (medNavn) null else p.navn)
        if (medNavn) Text(p.navn, Modifier.padding(start = 5.dp), color = Color(0xFF3A1730), fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
    }
}

// ---------- Romtegningene: ett enkelt nattmotiv per type rom, tegnet på et felt på 120 × 60 ----------
val RomTyper: Map<String, Pair<String, String>> = linkedMapOf(
    "kjokken" to ("Kjøkken" to "M8 40H112M14 40V58H106V40M45 40V58M76 40V58M22 40Q19 26 31 26Q43 26 40 40M31 26V22M42 31L48 28M84 40V30H104V40M87 30Q87 24 90 26M94 30Q94 22 98 25M100 30Q100 25 103 27"),
    "stue" to ("Stue" to "M12 44Q12 34 22 34V28Q22 22 30 22H62Q70 22 70 28V34Q80 34 80 44V54H12ZM22 34V44H70V34M46 22V44M96 58V30M88 58H104M88 30L92 16H100L104 30Z"),
    "spisestue" to ("Spisestue" to "M24 34H96M32 34V58M88 34V58M60 34V28M54 28H66M60 28V20M54 28V22M66 28V22M8 26V58M8 42H20V58M112 26V58M112 42H100V58"),
    "bibliotek" to ("Bibliotek" to "M18 6H102V58H18ZM18 23H102M18 40H102M26 23V10M32 23V12M38 23V9M58 23L66 10M80 23V11M86 23V9M28 40V28M34 40V26M54 40V29H68V40M88 40L82 27M26 58V45M32 58V44M46 58V46M78 58V45M84 58V43M90 58V46"),
    "soverom" to ("Soverom" to "M14 58V20M14 30Q24 22 34 30H14M14 38H98Q106 38 106 46V58M14 50H106M34 38Q50 28 70 34T98 38M84 16A7 7 0 1 0 92 24A6 6 0 0 1 84 16"),
    "spillrom" to ("Spillrom" to "M28 8H92V38H28ZM60 38V46M44 46H76M38 58Q30 58 32 50Q34 46 40 48H52Q58 46 60 50Q62 58 54 58L50 55H42ZM42 18L52 24L42 30M58 30H72"),
    "bad" to ("Bad" to "M12 34H84Q84 54 68 54H28Q12 54 12 34ZM22 54L18 59M74 54L78 59M20 34V16Q20 10 27 10Q33 10 33 16M29 16H37M46 26A3 3 0 1 0 46.100 26M56 20A4 4 0 1 0 56.100 20M66 27A2 2 0 1 0 66.100 27M98 20A9 11 0 1 0 98.100 20"),
    "gang" to ("Gang" to "M16 12H72M24 12V20M40 12V22M56 12V18M36 22Q30 26 32 46H48Q50 26 44 22ZM86 58V30M82 58H100V36Q91 30 82 36M94 36L104 10M92 34L98 8"),
    "inngang" to ("Inngang" to "M40 58V20Q40 4 60 4Q80 4 80 20V58ZM48 26Q48 12 60 12Q72 12 72 26ZM74 38H74.200M28 58H92M14 58Q10 46 18 40Q26 46 22 58M102 58V44M96 44H108L106 34H98Z"),
    "vaskerom" to ("Vaskerom" to "M14 14H56V58H14ZM14 24H56M35 31A10 10 0 1 0 35.100 31M20 19H26M28 42Q32 38 35 42T42 42M68 12H112M76 12V34H88V12M96 12Q94 24 98 34M96 12H104Q106 24 102 34H98"),
    "kjeller" to ("Kjeller" to "M10 58V46H28V36H46V26H64V16H82M10 58H110M76 58V38H104V58M76 48H104M88 38V32H98V38M96 10V16M92 16H100L98 24H94Z"),
    "hage" to ("Hage" to "M8 58H112M26 58V38M26 38Q10 36 14 22Q18 8 28 10Q42 12 38 26Q40 38 26 38M62 58V44M62 50Q54 48 54 40M62 46Q70 44 70 36M84 58L88 40H108L112 58M88 40V30M108 40V30M86 48H110"),
    "hus" to ("Hele huset" to "M20 28L60 6L100 28M28 24V58H92V24M50 58V40Q50 34 58 34Q66 34 66 40V58M36 32H46V42H36ZM74 32H84V42H74ZM78 15V6H86V20"),
    "annet" to ("Annet rom" to "M34 58V22Q34 6 60 6Q86 6 86 22V58ZM60 6V58M34 34H86M22 58H98"),
)

/** Flaggermusene samler seg i rommet jo mer som bør gjøres. Er alt gjort, er rommet tomt og stille. */
@Composable
fun RomTegning(type: String, flaggermus: Int, modifier: Modifier = Modifier, farge: Color = Color.White) {
    val vei = remember(type) { sti((RomTyper[type] ?: RomTyper.getValue("annet")).second) }
    val steder = remember { listOf(Triple(88f, 2f, 20f), Triple(4f, 6f, 15f), Triple(66f, 24f, 16f), Triple(30f, 44f, 17f), Triple(98f, 34f, 15f), Triple(46f, 2f, 13f), Triple(8f, 28f, 13f), Triple(72f, 46f, 14f)) }
    Canvas(modifier.semantics { contentDescription = if (flaggermus == 0) "Rommet er i orden" else "$flaggermus flaggermus" }) {
        val s = minOf(size.width / 122f, size.height / 62f)
        withTransform({ translate((size.width - 120f * s) / 2, size.height - 61f * s); scale(s, s, Offset.Zero) }) {
            drawPath(vei, farge, style = Stroke(1.5f, cap = StrokeCap.Round, join = StrokeJoin.Round))
            steder.take(flaggermus.coerceAtMost(steder.size)).forEach { (x, y, b) -> flaggermus(x, y, b, farge.copy(alpha = 0.62f)) }
        }
    }
}

// ---------- Måleren: ti ruter. De to understrekede er tiden da oppgaven bør gjøres ----------
@Composable
fun Maler(s: Status, modifier: Modifier = Modifier, hoyde: Dp = 17.dp) {
    val fyll = when { s.ruter > 7 -> Color(0xFF4A0E28); s.ruter > 5 -> Color(0xFFF6A985); else -> Color(0xFFF7E3A6) }
    Canvas(modifier.height(hoyde + 5.dp).semantics { contentDescription = "Måler ${s.ruter} av 10" }) {
        val luft = 2.dp.toPx(); val b = (size.width - luft * 9) / 10; val h = hoyde.toPx()
        for (i in 0 until 10) {
            val x = i * (b + luft)
            drawRect(Color.White.copy(alpha = 0.24f), Offset(x, 0f), Size(b, h))
            if (i < s.ruter) drawRect(fyll, Offset(x, 0f), Size(b, h))
            if (i == 5 || i == 6) drawRect(Color.White, Offset(x, h + 2.dp.toPx()), Size(b, 3.dp.toPx()))
        }
    }
}

// ---------- Små byggeklosser ----------
@Composable
fun Topp(tittel: String, farge: Color, blekk: Color, d: Data, skjerm: String, onTilbake: (() -> Unit)?, onPerson: (() -> Unit)?, ekstra: @Composable RowScope.() -> Unit = {}) {
    Row(Modifier.fillMaxWidth().background(farge).statusBarsPadding().padding(start = if (onTilbake == null) 16.dp else 4.dp, end = 10.dp, top = 6.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        if (onTilbake != null) IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake", tint = blekk) }
        Text(tittel, Modifier.weight(1f), color = blekk, fontSize = 23.sp, lineHeight = 27.sp, fontWeight = FontWeight.SemiBold)
        ekstra()
        no.sparhell.felles.ClaudeKnapp(skjerm)
        if (onPerson != null) d.person(Valg.hvem(d))?.let { PersonLapp(it, Modifier.padding(start = 6.dp).clickable(onClickLabel = "Bytt person", role = Role.Button, onClick = onPerson)) }
    }
}

@Composable
fun IkonKnapp(ikon: ImageVector, tekst: String, farge: Color, onKlikk: () -> Unit) = IconButton(onClick = onKlikk) { Icon(ikon, tekst, tint = farge) }

@Composable
fun Valgknapp(tekst: String, valgt: Boolean, modifier: Modifier = Modifier, onKlikk: () -> Unit) {
    val k = LocalDrakt.current
    Box(modifier.heightIn(min = 38.dp).clip(Lapp).background(if (valgt) k.plomme else Color.Transparent).border(1.dp, k.plomme.copy(alpha = if (valgt) 1f else 0.55f), Lapp)
        .clickable(role = Role.Button, onClick = onKlikk).semantics { selected = valgt }.padding(horizontal = 12.dp, vertical = 8.dp), contentAlignment = Alignment.Center) {
        Text(tekst, color = if (valgt) Color.White else k.blekk, fontSize = 14.sp, textAlign = TextAlign.Center)
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun Rekke(modifier: Modifier = Modifier, innhold: @Composable () -> Unit) =
    FlowRow(modifier, horizontalArrangement = Arrangement.spacedBy(7.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) { innhold() }

@Composable
fun Etikett(tekst: String) = Text(tekst, Modifier.padding(top = 18.dp, bottom = 7.dp), color = LocalDrakt.current.dus, fontSize = 14.sp, fontWeight = FontWeight.Medium)

/** Et felt som lagrer seg selv: kort tid etter siste tastetrykk, og alltid når skjermen forlates. */
@Composable
fun AutoFelt(nokkel: String, verdi: String, etikett: String, flereLinjer: Boolean = false, maks: Int = 120, tillatTom: Boolean = false, lagre: (String) -> Unit) {
    val k = LocalDrakt.current
    var tekst by rememberSaveable(nokkel) { mutableStateOf(verdi) }
    var lagret by rememberSaveable("$nokkel-lagret") { mutableStateOf(verdi) }
    val naaLagre by rememberUpdatedState(lagre)
    fun ta() { val t = if (flereLinjer) tekst else tekst.trim(); if (t != lagret && (tillatTom || t.isNotBlank())) { lagret = t; naaLagre(t) } }
    // Endret på den andre telefonen, og ikke her: vis det nye.
    LaunchedEffect(verdi) { if (verdi != lagret) { if (tekst == lagret) tekst = verdi; lagret = verdi } }
    LaunchedEffect(tekst) { kotlinx.coroutines.delay(500); ta() }
    DisposableEffect(nokkel) { onDispose { ta() } }
    androidx.lifecycle.compose.LifecycleEventEffect(androidx.lifecycle.Lifecycle.Event.ON_STOP) { ta() }
    BasicTextField(tekst, { tekst = it.take(maks) }, Modifier.fillMaxWidth().semantics { contentDescription = etikett }, singleLine = !flereLinjer, minLines = if (flereLinjer) 6 else 1,
        textStyle = TextStyle(color = k.blekk, fontSize = if (flereLinjer) 17.sp else 20.sp, lineHeight = 25.sp), cursorBrush = SolidColor(k.rose),
        decorationBox = { felt ->
            Column {
                Box(Modifier.fillMaxWidth().background(k.kort, RoundedCornerShape(topStart = 6.dp, topEnd = 6.dp)).padding(12.dp)) { if (tekst.isEmpty()) Text(etikett, color = k.dus, fontSize = 17.sp); felt() }
                Box(Modifier.fillMaxWidth().height(2.dp).background(k.rose))
            }
        })
}

/** Hvor mye som er gjort i dag, og hvor mye som gjenstår, i hjerter. */
@Composable
fun Sum(d: Data, gjort: Int, igjen: Int, farge: Color, ekstra: @Composable () -> Unit = {}) {
    Row(Modifier.fillMaxWidth().background(farge).navigationBarsPadding().heightIn(min = 54.dp).padding(horizontal = 20.dp), horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.CenterVertically) {
        Tall(d, gjort, "gjort"); Tall(d, igjen, "igjen"); ekstra()
    }
}

@Composable
fun Tall(d: Data, n: Int, ord: String) = Row(verticalAlignment = Alignment.CenterVertically) {
    Text("$n ", color = Color.White, fontSize = 21.sp, fontWeight = FontWeight.SemiBold)
    if (d.oppsett.innsatsPa) Hjerter(1, Color.White, storrelse = 15.dp)
    Text(" $ord", color = Color.White, fontSize = 15.sp)
}
