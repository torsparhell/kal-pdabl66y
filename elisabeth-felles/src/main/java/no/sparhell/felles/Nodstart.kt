package no.sparhell.felles

import android.app.Activity
import android.content.Context
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

/**
 * Nødstart (23.12.2026): krasjer appen to ganger rett etter at den er åpnet, åpnes bare chatten og veien til Google Play. Ellers var hun stengt ute fra
 * begge deler. Gjelder bare versjonen som krasjet, så den neste alltid får prøve.
 */
object Nodstart {
    private const val RETT_ETTER = 20_000L
    @Volatile private var apnet = 0L
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("nodstart", Context.MODE_PRIVATE)
    private fun versjon(ctx: Context) = runCatching {
        ctx.packageManager.getPackageInfo(ctx.packageName, 0).let { "${it.versionName} (${androidx.core.content.pm.PackageInfoCompat.getLongVersionCode(it)})" }
    }.getOrDefault("")

    fun aktiv(ctx: Context) = prefs(ctx).getString("versjon", null) == versjon(ctx) && prefs(ctx).getInt("krasj", 0) >= 2
    /** Kalles først når skjermen åpnes, før noe leses fra telefonen. */
    fun apner() { apnet = android.os.SystemClock.elapsedRealtime().coerceAtLeast(1) }
    /** Fra krasjrapporten. Et krasj i bakgrunnen, uten at appen er åpnet, teller ikke. */
    fun krasjet(ctx: Context) {
        if (apnet == 0L || android.os.SystemClock.elapsedRealtime() - apnet > RETT_ETTER) return
        val n = if (prefs(ctx).getString("versjon", null) == versjon(ctx)) prefs(ctx).getInt("krasj", 0) else 0
        prefs(ctx).edit().putString("versjon", versjon(ctx)).putInt("krasj", n + 1).commit() // commit: appen stopper rett etter
    }
    /** Appen har stått en stund uten å krasje. */
    suspend fun ventTilTrygg(ctx: Context) { kotlinx.coroutines.delay(RETT_ETTER); if (prefs(ctx).contains("krasj")) prefs(ctx).edit().remove("krasj").apply() }
    /** Hun vil prøve igjen. Krasjer den én gang til, er nødstarten tilbake. */
    fun provIgjen(ctx: Context) { prefs(ctx).edit().putInt("krasj", 1).commit() }
}

/** Pakker inn hele appen. [chat] og [apnePlay] gis inn, for Løft har sine egne. */
@Composable
fun MedNodstart(apnePlay: (Context) -> Unit = { Oppdatering.apnePlay(it) }, chat: @Composable (onTilbake: () -> Unit) -> Unit = { ClaudeChatSkjerm(null, "Nødstart", it) }, innhold: @Composable () -> Unit) {
    val ctx = LocalContext.current; val app = ctx.applicationContext
    val paa = remember { Nodstart.aktiv(app) }
    if (!paa) { LaunchedEffect(Unit) { Nodstart.ventTilTrygg(app) }; innhold(); return }
    var iChat by remember { mutableStateOf(false) }
    androidx.activity.compose.BackHandler(enabled = iChat) { iChat = false }
    if (iChat) { chat { iChat = false }; return }
    Scaffold { innrykk ->
        Column(
            Modifier.padding(innrykk).fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
        ) {
            Text("${AppInfo.navn} stoppet da den åpnet", style = MaterialTheme.typography.headlineSmall, textAlign = TextAlign.Center)
            Text("Det du har lagret, er trygt. Se om det har kommet en ny versjon, eller skriv til Claude.",
                style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
            Button(onClick = { iChat = true }, Modifier.fillMaxWidth().heightIn(min = 52.dp)) { Text("Skriv til Claude") }
            OutlinedButton(onClick = { apnePlay(app) }, Modifier.fillMaxWidth().heightIn(min = 52.dp)) { Text("Åpne Google Play") }
            TextButton(onClick = { Nodstart.provIgjen(app); (ctx as? Activity)?.recreate() }, Modifier.fillMaxWidth().heightIn(min = 48.dp)) { Text("Prøv å åpne appen igjen") }
        }
    }
}
