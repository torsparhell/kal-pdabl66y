package no.sparhell.loft

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.install.model.UpdateAvailability
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume
import org.json.JSONArray

/**
 * Ny versjon og hva som er nytt.
 * - Ved oppstart spør appen Google Play om en nyere versjon er klar. Da får Claude-knappen en prikk i aksentfargen (ikke rød),
 *   og et trykk viser en boble med «Din nye versjon av Løft er klar» som åpner Play Butikk.
 * - Første gang appen åpnes etter en oppdatering, vises en boble under Claude-knappen med hva som er nytt
 *   (fra assets/patchnotes.json). Den kan lukkes, sveipes bort, eller slås av helt («Ikke vis dette igjen»).
 */
object Oppdatering {
    data class Notat(val versjon: String, val dato: String, val punkter: List<String>)

    /** Versjonskoden Play har klar, eller null. */
    val nyVersjon = MutableStateFlow<Int?>(null)
    /** Sann når Play har en nyere versjon klar, også om hun har lukket boblen (for «Hent oppdateringen» i chatten). */
    val oppdateringKlar = MutableStateFlow(false)
    /** Notatene som skal vises i «ny versjon installert»-boblen. Tom = ingen boble. */
    val nytt = MutableStateFlow<List<Notat>>(emptyList())
    /** Sann når hun har lukket «Ny versjon installert»-boblen, så den ikke kommer tilbake før neste oppdatering. */
    val boblenLukket = MutableStateFlow(false)

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE)

    fun versjon(ctx: Context): String =
        runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull() ?: "0"

    fun alleNotater(ctx: Context): List<Notat> = runCatching {
        val a = JSONArray(ctx.assets.open("patchnotes.json").bufferedReader().use { it.readText() })
        (0 until a.length()).map { i ->
            val o = a.getJSONObject(i)
            val p = o.getJSONArray("punkter")
            Notat(o.getString("versjon"), o.optString("dato"), (0 until p.length()).map { p.getString(it) })
        }.sortedWith { x, y -> sammenlign(y.versjon, x.versjon) }
    }.getOrDefault(emptyList())

    /** Sammenligner versjoner som «0.10» og «0.9» tall for tall. */
    fun sammenlign(a: String, b: String): Int {
        val x = a.split('.').map { it.toIntOrNull() ?: 0 }
        val y = b.split('.').map { it.toIntOrNull() ?: 0 }
        for (i in 0 until maxOf(x.size, y.size)) {
            val c = (x.getOrElse(i) { 0 }).compareTo(y.getOrElse(i) { 0 })
            if (c != 0) return c
        }
        return 0
    }

    fun visHvaErNytt(ctx: Context) = !prefs(ctx).getBoolean("aldri_vis", false)
    fun settVisHvaErNytt(ctx: Context, vis: Boolean) {
        prefs(ctx).edit().putBoolean("aldri_vis", !vis).apply()
        if (!vis) nytt.value = emptyList()
    }

    /** Kalles ved oppstart: er dette første åpning etter en oppdatering, vises hva som er nytt. */
    fun sjekkInstallert(ctx: Context) {
        val p = prefs(ctx)
        val naa = versjon(ctx)
        // Har hun brukt appen før denne funksjonen kom , gjelder ikke Løft.
        val sist = p.getString("sist_sett", null) ?: naa
        p.edit().putString("sist_sett", naa).apply()
        if (sammenlign(naa, sist) <= 0 || !visHvaErNytt(ctx)) return
        nytt.value = alleNotater(ctx).filter { sammenlign(it.versjon, sist) > 0 && sammenlign(it.versjon, naa) <= 0 }
            .ifEmpty { listOf(Notat(naa, "", listOf("Små forbedringer og rettelser."))) }
    }

    /** Spør Google Play om en nyere versjon er klar. Virker bare når appen er installert fra Play. */
    fun sjekkPlay(ctx: Context) {
        runCatching {
            AppUpdateManagerFactory.create(ctx).appUpdateInfo.addOnSuccessListener { info ->
                val klar = info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE
                oppdateringKlar.value = klar
                nyVersjon.value = if (klar && info.availableVersionCode() != prefs(ctx).getInt("avvist", -1)) info.availableVersionCode() else null
            }
        }
    }

    /** Versjonskoden Play har klar, eller null. For bakgrunnssjekken (SvarSjekk), som ikke kan vente på en lytter. */
    suspend fun klarIPlay(ctx: Context): Int? = runCatching {
        // Svarer ikke Play innen 20 sekunder, prøver bakgrunnssjekken igjen om et kvarter.
        kotlinx.coroutines.withTimeoutOrNull(20_000) { suspendCancellableCoroutine<Int?> { k ->
            AppUpdateManagerFactory.create(ctx).appUpdateInfo
                .addOnSuccessListener { info ->
                    k.resume(if (info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE) info.availableVersionCode() else null)
                }
                .addOnFailureListener { k.resume(null) }
        } }
    }.getOrNull()

    /**
     * Varsel når en ny versjon er klar i Play (Tor 06.12.2026). Ett varsel per versjon, aldri det samme to ganger.
     * Sier bare at en ny versjon er klar – aldri hva som er nytt (det ser hun i boblen etter installasjonen).
     * Gir true hvis det skal varsles for denne versjonskoden, og husker at det er gjort.
     */
    fun skalVarsleNyVersjon(ctx: Context, versjonskode: Int?): Boolean {
        if (versjonskode == null) return false
        val p = prefs(ctx)
        if (p.getInt("varslet_versjon", -1) >= versjonskode) return false
        p.edit().putInt("varslet_versjon", versjonskode).apply()
        return true
    }

    /** Når et «ny versjon»-varsel sist ble vist (så samme versjon ikke varsles to ganger fra to kilder). */
    fun sistVersjonsvarsel(ctx: Context): Long = prefs(ctx).getLong("versjonsvarsel_tid", 0L)
    fun merkVersjonsvarsel(ctx: Context) = prefs(ctx).edit().putLong("versjonsvarsel_tid", System.currentTimeMillis()).apply()

    /** Hun lukket boblen: ingen prikk for denne versjonen før neste gang en ny er klar. */
    fun avvis(ctx: Context) {
        nyVersjon.value?.let { prefs(ctx).edit().putInt("avvist", it).apply() }
        nyVersjon.value = null
    }

    fun apnePlay(ctx: Context) {
        val pk = ctx.packageName
        val play = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$pk")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try { ctx.startActivity(play) } catch (_: ActivityNotFoundException) {
            ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$pk")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
}
