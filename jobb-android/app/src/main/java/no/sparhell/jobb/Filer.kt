package no.sparhell.jobb

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.webkit.CookieManager
import android.webkit.URLUtil
import android.widget.Toast
import androidx.core.content.FileProvider
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

/**
 * Filer fra sidene (vognopptak, telefonliste, sirkulærer): WebView kan ikke vise PDF,
 * så fila hentes med innloggingen (informasjonskapslene) og åpnes i Androids egen visning.
 */
object Filer {
    private val hoved = Handler(Looper.getMainLooper())
    private var henter = false

    fun hent(ctx: Context, url: String, ua: String?, disp: String?, mime: String?) {
        val app = ctx.applicationContext
        if (url.startsWith("blob:") || url.startsWith("data:")) {
            Toast.makeText(app, "Denne fila kan ikke åpnes i appen", Toast.LENGTH_LONG).show()
            return
        }
        if (henter) return   // sperre mot dobbelttrykk
        henter = true
        Toast.makeText(app, "Henter fila", Toast.LENGTH_SHORT).show()
        thread {
            val resultat = runCatching {
                val k = URL(url).openConnection() as HttpURLConnection
                k.connectTimeout = 20_000
                k.readTimeout = 20_000
                CookieManager.getInstance().getCookie(url)?.let { k.setRequestProperty("Cookie", it) }
                if (!ua.isNullOrEmpty()) k.setRequestProperty("User-Agent", ua)
                if (k.responseCode !in 200..299) error("svar ${k.responseCode}")
                val type = (k.contentType ?: mime ?: "application/octet-stream").substringBefore(';').trim()
                var navn = URLUtil.guessFileName(url, disp ?: k.getHeaderField("Content-Disposition"), type)
                    .replace(Regex("[^\\w.\\- æøåÆØÅ]"), "_")
                if (type == "application/pdf" && !navn.endsWith(".pdf", ignoreCase = true)) navn = navn.substringBeforeLast('.') + ".pdf"
                val mappe = File(app.cacheDir, "filer").apply { mkdirs() }
                mappe.listFiles()?.forEach { it.delete() }   // bare siste fil ligger igjen
                val fil = File(mappe, navn)
                k.inputStream.use { inn -> fil.outputStream().use { inn.copyTo(it) } }
                fil to type
            }
            hoved.post {
                henter = false
                resultat.onSuccess { (fil, type) ->
                    val uri = FileProvider.getUriForFile(app, "${app.packageName}.filer", fil)
                    val i = Intent(Intent.ACTION_VIEW).setDataAndType(uri, type)
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    apne(app, i)
                }.onFailure {
                    Toast.makeText(app, "Fikk ikke hentet fila. Sjekk at du er på nett og logget inn.", Toast.LENGTH_LONG).show()
                }
            }
        }
    }

    /** Åpner i en annen app; finnes ingen som kan vise det, sies det fra på norsk. */
    fun apne(ctx: Context, intent: Intent) {
        try {
            ctx.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: ActivityNotFoundException) {
            Toast.makeText(ctx.applicationContext, "Fant ingen app på telefonen som kan åpne dette", Toast.LENGTH_LONG).show()
        }
    }
}
