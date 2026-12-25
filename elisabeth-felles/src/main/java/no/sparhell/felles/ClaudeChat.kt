@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.felles

import android.app.Activity
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.view.PixelCopy
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.Image
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.ui.draw.blur
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.delay
import java.io.ByteArrayOutputStream
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** Åpner chatten med Claude, med skjermbilde av skjermen med dette navnet. Gis fra appen. */
val LocalClaude = staticCompositionLocalOf<(String) -> Unit> { {} }

/** Tar et bilde av skjermen slik den ser ut akkurat nå. */
fun taSkjermbilde(activity: Activity, ferdig: (Bitmap?) -> Unit) {
    // Helseapper (Symptomer): tallene gjøres uskarpe før bildet tas, og vises igjen rett etter (Tor 21.12.2026).
    if (Skjul.iDenneAppen) {
        Skjul.aktiv.value = true
        Handler(Looper.getMainLooper()).postDelayed({
            taSkjermbildeNaa(activity) { b -> Skjul.aktiv.value = false; ferdig(b) }
        }, 250)
        return
    }
    taSkjermbildeNaa(activity, ferdig)
}

private fun taSkjermbildeNaa(activity: Activity, ferdig: (Bitmap?) -> Unit) {
    val v = activity.window.decorView
    if (v.width == 0 || v.height == 0) { ferdig(null); return }
    val bmp = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888)
    runCatching {
        PixelCopy.request(activity.window, bmp, { r -> ferdig(if (r == PixelCopy.SUCCESS) bmp else null) }, Handler(Looper.getMainLooper()))
    }.onFailure { ferdig(null) }
}

/** Skalerer ned til 600 px bredde og lager JPEG som base64-tekst. */
fun tilBase64(bmp: Bitmap): String {
    val bredde = 600
    val liten = if (bmp.width > bredde) Bitmap.createScaledBitmap(bmp, bredde, (bmp.height * bredde.toFloat() / bmp.width).toInt(), true) else bmp
    val ut = ByteArrayOutputStream()
    liten.compress(Bitmap.CompressFormat.JPEG, 72, ut)
    return Base64.encodeToString(ut.toByteArray(), Base64.NO_WRAP)
}

/** Knappen «Claude» øverst på hovedskjermene. Rød prikk når Claude har svart eller en ny versjon er klar. */
@Composable
fun ClaudeKnapp(skjerm: String, modifier: Modifier = Modifier) {
    val ctx = LocalContext.current.applicationContext
    val apne = LocalClaude.current
    val meldinger by Chat.meldinger.collectAsStateWithLifecycle()
    val nyVersjon by Oppdatering.nyVersjon.collectAsStateWithLifecycle()
    val ulest = meldinger.any { it.fraClaude && !it.lest }
    var boble by remember { mutableStateOf(false) }
    val avstand = with(androidx.compose.ui.platform.LocalDensity.current) { 52.dp.roundToPx() }
    Box(modifier) {
        BadgedBox(badge = { if (ulest || nyVersjon != null) Badge(containerColor = MaterialTheme.colorScheme.primary) }) {
            FilledTonalButton(
                onClick = { if (nyVersjon != null) boble = true else apne(skjerm) },
                contentPadding = PaddingValues(horizontal = 14.dp, vertical = 8.dp),
                modifier = Modifier.heightIn(min = 40.dp),
            ) {
                Icon(Icons.Filled.AutoAwesome, null, Modifier.size(18.dp))
                Spacer(Modifier.width(6.dp))
                Text("Claude")
            }
        }
        if (boble && nyVersjon != null) {
            androidx.compose.ui.window.Popup(
                alignment = Alignment.TopEnd,
                offset = androidx.compose.ui.unit.IntOffset(0, avstand),
                onDismissRequest = { boble = false },
                properties = androidx.compose.ui.window.PopupProperties(focusable = true),
            ) {
                NyVersjonBoble(
                    onLastNed = { boble = false; Oppdatering.apnePlay(ctx) },
                    onLukk = { boble = false; Oppdatering.avvis(ctx) },
                    onChat = { boble = false; apne(skjerm) },
                )
            }
        }
    }
}

/** Boblen som vises når Claude-knappen trykkes og en ny versjon er klar i Play Butikk. */
@Composable
fun NyVersjonBoble(onLastNed: () -> Unit, onLukk: () -> Unit, onChat: () -> Unit) {
    Surface(
        onClick = onLastNed,
        shape = RoundedCornerShape(18.dp),
        color = MaterialTheme.colorScheme.inverseSurface,
        contentColor = MaterialTheme.colorScheme.inverseOnSurface,
        shadowElevation = 6.dp,
        modifier = Modifier.widthIn(max = 290.dp),
    ) {
        Column(Modifier.padding(start = 16.dp, end = 4.dp, top = 4.dp, bottom = 4.dp)) {
            Row(verticalAlignment = Alignment.Top) {
                Icon(Icons.Filled.AutoAwesome, null, Modifier.padding(top = 14.dp).size(18.dp), tint = MaterialTheme.colorScheme.inversePrimary)
                Spacer(Modifier.width(10.dp))
                Text(
                    "Din nye versjon av ${AppInfo.navn} er klar! Trykk her for å laste den ned.",
                    style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f).padding(top = 12.dp),
                )
                IconButton(onClick = onLukk) { Icon(Icons.Filled.Close, "Lukk", tint = MaterialTheme.colorScheme.inverseOnSurface) }
            }
            Row {
                TextButton(onClick = onLastNed) { Text("Last ned", color = MaterialTheme.colorScheme.inversePrimary) }
                TextButton(onClick = onChat) { Text("Åpne chatten", color = MaterialTheme.colorScheme.inverseOnSurface) }
            }
        }
    }
}

@Composable
fun ClaudeIkon(skjerm: String) {
    val apne = LocalClaude.current
    IconButton(onClick = { apne(skjerm) }) { Icon(Icons.Filled.AutoAwesome, "Skriv til Claude") }
}

private val ChatKlokke = DateTimeFormatter.ofPattern("HH:mm")
private val DagKlokke = DateTimeFormatter.ofPattern("d. MMM HH:mm", Norsk)

/** Chatten: hennes meldinger til høyre i bobler, Claudes svar til venstre som vanlig tekst, skrivefelt nederst. */
@Composable
fun ClaudeChatSkjerm(skjermbilde: Bitmap?, skjerm: String, onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val konto = Konto.id(ctx)
    remember(konto) { ChatUtkast.last(ctx, konto) }
    val meldinger by Chat.meldinger.collectAsStateWithLifecycle()
    val tekst = ChatUtkast.tekst
    var vedlegg by remember { mutableStateOf(skjermbilde) }
    val sender = ChatUtkast.sender
    // Ikonet hun har trykket på, men ikke sendt ennå. Beholdes om hun er innom et annet sted.
    var ikonNr by rememberSaveable { mutableStateOf<Int?>(null) }
    val skriver = ChatUtkast.tenker
    // Svar som kom mens chatten var åpen, får en liten sprett (KI-venting skal være gøy).
    val forsteSett = remember { mutableStateOf<Set<String>?>(null) }
    LaunchedEffect(meldinger) { if (forsteSett.value == null && meldinger.isNotEmpty()) forsteSett.value = meldinger.map { it.id }.toSet() }
    val liste = rememberLazyListState()

    // Hent nytt mens chatten er åpen og synlig (ikke i bakgrunnen), og marker svarene som lest.
    val livslop = androidx.lifecycle.compose.LocalLifecycleOwner.current
    LaunchedEffect(livslop) {
        livslop.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) { Chat.hentMeldinger(ctx); Chat.markerLest(ctx); delay(20_000) }
        }
    }
    // Et nytt svar er lest med en gang hun ser det, men ikke når hun har lagt bort appen.
    LaunchedEffect(meldinger) { if (livslop.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) Chat.markerLest(ctx) }
    LaunchedEffect(meldinger.size, skriver) { if (meldinger.isNotEmpty()) liste.animateScrollToItem(meldinger.size) }

    val venter = meldinger.lastOrNull()?.let { !it.fraClaude } ?: false

    Scaffold(
        topBar = {
            CenterAlignedTopAppBar(
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Filled.AutoAwesome, null, Modifier.size(20.dp), tint = MaterialTheme.colorScheme.primary)
                        Spacer(Modifier.width(8.dp))
                        Text("Claude")
                    }
                },
                navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") } },
            )
        },
        bottomBar = {
            Surface(color = MaterialTheme.colorScheme.surface) {
                Column(Modifier.fillMaxWidth().navigationBarsPadding().imePadding().padding(horizontal = 12.dp, vertical = 8.dp)) {
                    Surface(shape = RoundedCornerShape(24.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh) {
                        Column(Modifier.fillMaxWidth().padding(8.dp)) {
                            vedlegg?.let { b ->
                                Box(Modifier.padding(start = 6.dp, top = 4.dp, bottom = 6.dp)) {
                                    Image(b.asImageBitmap(), "Skjermbilde av $skjerm", contentScale = ContentScale.Crop,
                                        modifier = Modifier.width(56.dp).height(100.dp).clip(RoundedCornerShape(10.dp)))
                                    // Synlig 24 dp rundt kryss, men 48 dp å trykke på (samme midtpunkt som før).
                                    IconButton(
                                        onClick = { vedlegg = null },
                                        modifier = Modifier.align(Alignment.TopEnd).offset(x = 20.dp, y = (-20).dp).size(48.dp),
                                    ) {
                                        Box(
                                            Modifier.size(24.dp).clip(CircleShape).background(MaterialTheme.colorScheme.inverseSurface),
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            Icon(Icons.Filled.Close, "Fjern skjermbildet", Modifier.size(14.dp), tint = MaterialTheme.colorScheme.inverseOnSurface)
                                        }
                                    }
                                }
                            }
                            ikonNr?.let { n -> ValgtIkon(n) { ikonNr = null } }
                            Row(verticalAlignment = Alignment.Bottom) {
                                TextField(
                                    value = tekst, onValueChange = { ChatUtkast.sett(ctx, konto, it) },
                                    placeholder = { Text(if (ikonNr == null) "Skriv til Claude" else "Skriv mer, eller bare send") },
                                    maxLines = 6, modifier = Modifier.weight(1f),
                                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                                    colors = TextFieldDefaults.colors(
                                        focusedContainerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                                        unfocusedContainerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                                        focusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                                        unfocusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                                    ),
                                )
                                FilledIconButton(
                                    enabled = (tekst.isNotBlank() || ikonNr != null) && !sender,
                                    onClick = {
                                        FeilBanner.lukk()
                                        val t = Ikonvalg.melding(ikonNr, tekst.trim()); val b = vedlegg
                                        ChatUtkast.send(ctx, konto, t,
                                            sendMelding = { id -> Chat.sendMelding(ctx, t, b, b?.let { tilBase64(it) }, skjerm, id) }, svar = { Chat.liveSvar(ctx) },
                                            framme = { ikonNr = null; vedlegg = null },
                                            feilet = { FeilBanner.vis(ctx, "Claude-chatten", "send", if (ChatUtkast.forLang(t)) "Meldingen er for lang til å sendes. Teksten står der fortsatt – del den i to." else "Meldingen ble ikke sendt. Teksten står der fortsatt – trykk send igjen når du er på nett.", "ClaudeChat.send") })
                                    },
                                    modifier = Modifier.padding(start = 4.dp, bottom = 4.dp).size(44.dp),
                                ) {
                                    if (sender) KiVenter(Modifier.size(22.dp))
                                    else Icon(Icons.Filled.ArrowUpward, "Send")
                                }
                            }
                        }
                    }
                }
            }
        },
    ) { innrykk ->
        LazyColumn(
            state = liste,
            modifier = Modifier.padding(innrykk).fillMaxSize(),
            contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            if (meldinger.isEmpty()) item {
                Column(Modifier.fillMaxWidth().padding(top = 48.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(Icons.Filled.AutoAwesome, null, Modifier.size(40.dp), tint = MaterialTheme.colorScheme.primary)
                    Text("Hva vil du endre i appen?", style = MaterialTheme.typography.headlineSmall)
                    Text(
                        AppInfo.chatTom,
                        style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
            items(meldinger, key = { it.id }) { m -> MeldingRad(m, ny = forsteSett.value?.let { m.fraClaude && m.id !in it } ?: false, ikonNr = ikonNr, antall = meldinger.size) { ikonNr = if (ikonNr == it) null else it } }
            if (skriver) item {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    KiVenter(Modifier.size(30.dp))
                    Text("Claude tenker", style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.primary)
                }
            }
            if (venter && !skriver) item {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(Icons.Filled.AutoAwesome, null, Modifier.size(16.dp), tint = MaterialTheme.colorScheme.primary)
                    Text(
                        "Claude har fått meldingen og svarer her.",
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }
}

/** Lenker til Google Play i svarene fra Claude kan trykkes (23.12.2026). Andre adresser vises bare som tekst. */
internal fun medLenker(tekst: String): androidx.compose.ui.text.AnnotatedString = androidx.compose.ui.text.buildAnnotatedString {
    append(tekst)
    Regex("https://play\\.google\\.com/[A-Za-z0-9/?=&._-]+").findAll(tekst).forEach { t ->
        addLink(
            androidx.compose.ui.text.LinkAnnotation.Url(t.value, androidx.compose.ui.text.TextLinkStyles(
                androidx.compose.ui.text.SpanStyle(textDecoration = androidx.compose.ui.text.style.TextDecoration.Underline))),
            t.range.first, t.range.last + 1,
        )
    }
}

/** Et bilde Claude har sendt: vises i svaret, og fyller skjermen når hun trykker på det. */
@Composable
private fun ClaudeBilde(id: String) {
    val ctx = LocalContext.current.applicationContext
    var bilde by remember(id) { mutableStateOf(Chat.hentetBilde(id)) }
    var forsok by remember(id) { mutableIntStateOf(0) }
    var feilet by remember(id) { mutableStateOf(false) }
    var stort by remember(id) { mutableStateOf(false) }
    LaunchedEffect(id, forsok) { if (bilde == null) { feilet = false; bilde = Chat.hentBilde(ctx, id); feilet = bilde == null } }
    val b = bilde
    when {
        b != null -> {
            val form = b.width.toFloat() / b.height.coerceAtLeast(1)
            Image(b.asImageBitmap(), "Bilde fra Claude", contentScale = ContentScale.Fit,
                modifier = Modifier.heightIn(max = 420.dp).aspectRatio(form, matchHeightConstraintsFirst = form < 0.8f)
                    .clip(RoundedCornerShape(16.dp)).clickable(onClickLabel = "Vis stort") { stort = true })
            if (stort) androidx.compose.ui.window.Dialog(
                onDismissRequest = { stort = false }, properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false),
            ) {
                Box(Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Color.Black).clickable(onClickLabel = "Lukk") { stort = false }, contentAlignment = Alignment.Center) {
                    Image(b.asImageBitmap(), "Bilde fra Claude, stort", contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize().padding(8.dp))
                }
            }
        }
        feilet -> OutlinedButton(onClick = { forsok++ }) { Text("Hent bildet") }
        else -> KiVenter(Modifier.size(30.dp))
    }
}

@Composable
private fun MeldingRad(m: Melding, ny: Boolean = false, ikonNr: Int? = null, antall: Int = 0, onIkon: (Int) -> Unit = {}) {
    val tid = m.opprettet.atZone(ZoneId.systemDefault())
    val tidTekst = if (tid.toLocalDate() == java.time.LocalDate.now()) tid.format(ChatKlokke) else tid.format(DagKlokke)
    if (m.fraClaude) {
        Column(Modifier.fillMaxWidth(0.92f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            if (ny) KiFerdig(Modifier.size(18.dp)) else Icon(Icons.Filled.AutoAwesome, null, Modifier.size(18.dp), tint = MaterialTheme.colorScheme.primary)
            Text(remember(m.tekst) { medLenker(m.tekst) }, style = MaterialTheme.typography.bodyLarge)
            if (m.harBilde) ClaudeBilde(m.id)
            // «Hent oppdateringen» (Tor 03.12.2026): vises bare så lenge Play har en nyere versjon klar.
            val klar by Oppdatering.oppdateringKlar.collectAsStateWithLifecycle()
            if (Ikonvalg.harIkoner(m.knapp)) {
                val ictx = LocalContext.current.applicationContext
                IkonForslagene(m.id, ikonNr, antall, hent = { sti -> nettKall(ictx, "GET", sti)?.takeIf { it.ok }?.tekst }) { onIkon(it.nr) }
            }
            if (Ikonvalg.harOppdater(m.knapp) && klar) {
                val ctx = androidx.compose.ui.platform.LocalContext.current
                FilledTonalButton(onClick = { Oppdatering.apnePlay(ctx) }) { Text("Hent oppdateringen") }
            }
            Text(tidTekst, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    } else {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            val lokal = Chat.lokaleBilder[m.id]
            if (lokal != null) Image(lokal.asImageBitmap(), "Skjermbilde", contentScale = ContentScale.Crop,
                modifier = Modifier.width(90.dp).height(160.dp).clip(RoundedCornerShape(12.dp)))
            else if (m.harBilde) AssistChip(onClick = {}, label = { Text("Skjermbilde") }, leadingIcon = { Icon(Icons.Outlined.Image, null, Modifier.size(18.dp)) })
            Surface(shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh, modifier = Modifier.widthIn(max = 320.dp)) {
                Text(m.tekst, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp))
            }
            Text(tidTekst, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}


/**
 * Pakker inn appens innhold. Mens [Skjul.aktiv] er sann (skjermbilde til Claude i en helseapp), tegnes innholdet
 * uskarpt med en lås og «Tallene dine er skjult» over, så Claude ser hvor hun var, men ikke det hun har logget.
 */
@Composable
fun SkjulForSkjermbilde(innhold: @Composable () -> Unit) {
    val skjul by Skjul.aktiv.collectAsStateWithLifecycle()
    Box(Modifier.fillMaxSize()) {
        Box(if (skjul) Modifier.fillMaxSize().then(
            if (android.os.Build.VERSION.SDK_INT >= 31) Modifier.blur(28.dp) else Modifier,
        ) else Modifier.fillMaxSize()) { innhold() }
        if (skjul) Box(
            Modifier.fillMaxSize().background(
                if (android.os.Build.VERSION.SDK_INT >= 31) MaterialTheme.colorScheme.background.copy(alpha = 0.35f)
                else MaterialTheme.colorScheme.background,
            ),
            contentAlignment = Alignment.Center,
        ) {
            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh) {
                Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Icon(Icons.Outlined.Lock, null)
                    Text("Tallene dine er skjult", style = MaterialTheme.typography.titleMedium)
                }
            }
        }
    }
}
