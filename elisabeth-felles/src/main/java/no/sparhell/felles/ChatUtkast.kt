package no.sparhell.felles

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * Det hun holder på å skrive til Claude (23.12.2026). Ligger på telefonen, per konto, til det er sendt: før forsvant det når hun gikk ut av chatten
 * eller appen ble sveipet bort. Sendingen hører heller ikke til skjermen: gikk hun ut rett etter «Send», ble Claude aldri bedt om å svare.
 */
object ChatUtkast {
    /** Så lang kan én melding være i databasen. Lengre ble avvist, og hun fikk beskjed om å sjekke nettet (23.12.2026). */
    const val MAKS = 10_000
    fun forLang(melding: String) = melding.length > MAKS

    var tekst by mutableStateOf("")
        private set
    /** Sann mens meldingen sendes. */
    var sender by mutableStateOf(false)
        private set
    private var svarer by mutableIntStateOf(0)
    /** Sann mens Claude skriver et svar, også når hun har vært ute av chatten imens. */
    val tenker get() = svarer > 0

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("chat_utkast", Context.MODE_PRIVATE)

    fun last(ctx: Context, konto: String?) { tekst = konto?.let { prefs(ctx).getString(it, null) } ?: "" }
    fun sett(ctx: Context, konto: String?, t: String) { tekst = t; if (konto != null) prefs(ctx).edit().putString(konto, t).apply() }
    /** Hun logget ut selv: ingenting av det hun skrev, blir liggende. */
    fun slett(ctx: Context, konto: String?) { tekst = ""; if (konto != null) prefs(ctx).edit().remove(konto).remove("$konto:id").remove("$konto:forsokt").apply() }

    /**
     * Samme id ved nytt forsøk, så en melding som kom fram tross tidsavbrudd, ikke lagres to ganger. Endret hun teksten, er det en ny melding.
     * Lagres før sendingen, så det gjelder også om appen stopper midt i.
     */
    private fun idFor(ctx: Context, konto: String?, melding: String): String {
        val k = konto ?: return UUID.randomUUID().toString(); val p = prefs(ctx)
        p.getString("$k:id", null)?.let { if (p.getString("$k:forsokt", null) == melding) return it }
        return UUID.randomUUID().toString().also { p.edit().putString("$k:id", it).putString("$k:forsokt", melding).commit() }
    }

    /** [melding] er det som sendes (med ikonvalget). Kom det fram, tømmes feltet, og [svar] ber Claude svare. Skrev hun mer imens, blir det stående. */
    fun send(ctx: Context, konto: String?, melding: String, sendMelding: suspend (id: String) -> Boolean, svar: suspend () -> Unit, framme: () -> Unit, feilet: () -> Unit) {
        if (sender) return
        if (forLang(melding)) { feilet(); return }
        sender = true
        val skrevet = tekst
        scope.launch {
            val ok = try { sendMelding(idFor(ctx, konto, melding)) } catch (e: CancellationException) { throw e } catch (_: Exception) { false }
            if (!ok) { sender = false; feilet(); return@launch }
            if (konto != null) prefs(ctx).edit().remove("$konto:id").remove("$konto:forsokt").commit()
            sett(ctx, konto, if (tekst.startsWith(skrevet)) tekst.removePrefix(skrevet).trimStart() else tekst)
            framme(); sender = false
            svarer++
            try { svar() } catch (e: CancellationException) { throw e } catch (_: Exception) { } finally { svarer-- }
        }
    }
}
