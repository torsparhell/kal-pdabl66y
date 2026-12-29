package no.sparhell.hjem

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

/**
 * Krasjrapporter (01.12.2026): et krasj lagres som fil på telefonen og sendes til Supabase-tabellen
 * «krasjrapporter» neste gang appen starter. Bare stakkspor, appversjon og telefonmodell – ingen innhold fra appen.
 */
object Krasj {
    private val URL_ get() = Api.URL + "/rest/v1/krasjrapporter"
    private const val NOKKEL = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"

    @Volatile private var installert = false

    fun start(ctx: Context) {
        // Bare én håndterer, selv om aktiviteten lages på nytt (feiljakt gj-b22-11)
        synchronized(this) { if (installert) return; installert = true }
        val app = ctx.applicationContext
        val mappe = File(app.filesDir, "krasj").apply { mkdirs() }
        val forrige = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            runCatching {
                val pi = app.packageManager.getPackageInfo(app.packageName, 0)
                @Suppress("DEPRECATION") val bygg = if (Build.VERSION.SDK_INT >= 28) pi.longVersionCode else pi.versionCode.toLong()
                val versjon = "${pi.versionName} ($bygg)"
                val rad = JSONObject().put("app", "hjem").put("plattform", "android").put("versjon", versjon)
                    .put("enhet", "${Build.MANUFACTURER} ${Build.MODEL} (Android ${Build.VERSION.RELEASE})")
                    .put("data", JSONObject().put("trad", t.name).put("feil", e.toString()).put("stakk", e.stackTraceToString().take(60000)))
                File(mappe, "${System.currentTimeMillis()}.json").writeText(rad.toString())
            }
            forrige?.uncaughtException(t, e)
        }
        thread(name = "krasj-send") { runCatching { andreStopp(app, mappe) }; sendLagrede(mappe) }
    }

    /**
     * React Native er for det meste innebygd kode, og et krasj eller en frys der går forbi håndtereren over. Android husker hvorfor
     * appen stoppet; det leses neste gang den starter. Bare navnene på funksjonene tas med, aldri det som lå i minnet.
     */
    private fun andreStopp(app: Context, mappe: File) {
        if (Build.VERSION.SDK_INT < 30) return
        val p = app.getSharedPreferences("krasj", Context.MODE_PRIVATE)
        val fra = p.getLong("lest", 0L)
        val stopp = app.getSystemService(ActivityManager::class.java).getHistoricalProcessExitReasons(app.packageName, 0, 10)
        p.edit().putLong("lest", maxOf(fra, stopp.maxOfOrNull { it.timestamp } ?: 0L, if (fra == 0L) System.currentTimeMillis() else 0L)).commit()
        if (fra == 0L) return
        val pi = app.packageManager.getPackageInfo(app.packageName, 0)
        for (s in stopp) {
            if (s.timestamp <= fra) continue
            val hva = when (s.reason) { ApplicationExitInfo.REASON_CRASH_NATIVE -> "Innebygd kode stoppet"; ApplicationExitInfo.REASON_ANR -> "Appen svarte ikke"; else -> continue }
            val spor = runCatching { s.traceInputStream?.use { it.readBytes() } }.getOrNull()
            val tekst = spor?.let { runCatching { if (s.reason == ApplicationExitInfo.REASON_ANR) Stoppspor.frys(it.decodeToString()) else Stoppspor.krasj(it) }.getOrNull() } ?: "uten spor"
            val rad = JSONObject().put("app", "hjem").put("plattform", "android").put("versjon", "${pi.versionName} (${pi.longVersionCode})")
                .put("enhet", "${Build.MANUFACTURER} ${Build.MODEL} (Android ${Build.VERSION.RELEASE})")
                .put("data", JSONObject().put("trad", tekst.lineSequence().first().take(200)).put("feil", hva).put("stakk", tekst.take(60000)))
            File(mappe, "${s.timestamp}.json").writeText(rad.toString())
        }
    }

    private fun sendLagrede(mappe: File) {
        mappe.listFiles()?.sortedBy { it.name }?.forEach { f ->
            val ok = runCatching {
                val c = URL(URL_).openConnection() as HttpURLConnection
                c.requestMethod = "POST"; c.doOutput = true; c.connectTimeout = 15000; c.readTimeout = 15000
                c.setRequestProperty("apikey", NOKKEL); c.setRequestProperty("Content-Type", "application/json")
                c.setRequestProperty("Prefer", "return=minimal")
                c.outputStream.use { it.write(f.readBytes()) }
                val kode = c.responseCode; c.disconnect()
                kode in 200..499
            }.getOrDefault(false)
            if (ok) f.delete() else return
        }
    }
}
