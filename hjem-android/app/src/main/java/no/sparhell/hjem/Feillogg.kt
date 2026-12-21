package no.sparhell.hjem

import android.os.Build
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

/** Én feil i banneret øverst: tjenesten, feilkoden, en kort tekst og ev. «Prøv igjen» (Tors regel 13.12.2026). */
data class HjemFeil(val tjeneste: String, val kode: String, val tekst: String, val prov: (() -> Unit)? = null)

/**
 * Feil som vises Tor, lagres i app_feil (app «hjem», plattform «android»), så Claude finner dem igjen
 * (kodegjennomgang 21.12.2026, gk-hjem-09). Samme feil høyst én gang i timen.
 */
object Feillogg {
    private const val URL_ = "https://oqdjxiokzjepznvhbvkn.supabase.co/rest/v1/app_feil"
    private const val NOKKEL = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"
    private val sendt = mutableMapOf<String, Long>()

    fun kode(e: Throwable): String = when (e) {
        is ApiFeil -> "HTTP ${e.kode}"
        is java.io.IOException -> "uten nett"
        else -> e.javaClass.simpleName
    }

    fun logg(sted: String, melding: String, e: Throwable?) {
        val noek = "$sted|$melding"
        synchronized(sendt) {
            val naa = System.currentTimeMillis()
            if (naa - (sendt[noek] ?: 0) < 3_600_000) return
            sendt[noek] = naa
        }
        thread(name = "feillogg") {
            runCatching {
                val rad = JSONObject().put("app", "hjem").put("plattform", "android")
                    .put("sted", sted.take(300)).put("melding", melding.take(1000))
                    .put("detaljer", JSONObject().put("feil", e?.toString()?.take(2000) ?: "")
                        .put("enhet", "${Build.MANUFACTURER} ${Build.MODEL} (Android ${Build.VERSION.RELEASE})"))
                val c = URL(URL_).openConnection() as HttpURLConnection
                c.requestMethod = "POST"; c.doOutput = true; c.connectTimeout = 15000; c.readTimeout = 15000
                c.setRequestProperty("apikey", NOKKEL); c.setRequestProperty("Content-Type", "application/json")
                c.setRequestProperty("Prefer", "return=minimal")
                c.outputStream.use { it.write(rad.toString().toByteArray()) }
                c.responseCode; c.disconnect()
            }
        }
    }
}
