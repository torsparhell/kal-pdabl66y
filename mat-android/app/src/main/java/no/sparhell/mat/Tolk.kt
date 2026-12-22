package no.sparhell.mat

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.util.Base64
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import no.sparhell.felles.Feillogg
import no.sparhell.felles.INGEN_NETT
import no.sparhell.felles.Konto
import no.sparhell.felles.http
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.LocalDate

/** Bildene av maten ligger bare på telefonen (aldri i kontoen). De sendes én gang til Claude for å kjennes igjen. */
object Bilder {
    private const val MAKS = 1024
    private fun mappe(ctx: Context) = File(ctx.filesDir, "bilder").apply { mkdirs() }
    fun fil(ctx: Context, id: String) = File(mappe(ctx), "$id.jpg")
    fun finnes(ctx: Context, id: String) = fil(ctx, id).exists()
    fun lagre(ctx: Context, id: String, jpeg: ByteArray) { runCatching { fil(ctx, id).writeBytes(jpeg) } }
    fun les(ctx: Context, id: String): Bitmap? = runCatching { BitmapFactory.decodeFile(fil(ctx, id).path) }.getOrNull()
    fun slettAlle(ctx: Context) { mappe(ctx).deleteRecursively(); File(ctx.cacheDir, "kamera").deleteRecursively() }

    /** Bilder til måltider som er slettet, og bilder eldre enn et halvt år, ryddes ved oppstart. */
    fun rydd(ctx: Context, d: Data) {
        val grense = Klokke.naa().minus(java.time.Duration.ofDays(183))
        val behold = d.logget.filter { it.tid.isAfter(grense) }.map { "${it.id}.jpg" }.toSet()
        // Et helt nytt bilde kan høre til et måltid som ikke er lagret ennå.
        mappe(ctx).listFiles()?.filter { it.name !in behold && System.currentTimeMillis() - it.lastModified() > 3_600_000 }?.forEach { it.delete() }
        File(ctx.cacheDir, "kamera").listFiles()?.filter { System.currentTimeMillis() - it.lastModified() > 3_600_000 }?.forEach { it.delete() }
    }

    fun kameraUri(ctx: Context): Uri {
        val f = File(File(ctx.cacheDir, "kamera").apply { mkdirs() }, "${nyId()}.jpg")
        return androidx.core.content.FileProvider.getUriForFile(ctx, "${ctx.packageName}.filer", f)
    }

    /** Leser bildet, snur det riktig vei og krymper det til høyst 1024 px. Null hvis det ikke kan leses. */
    fun krymp(ctx: Context, uri: Uri): ByteArray? = runCatching {
        val r = ctx.contentResolver
        val mal = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        r.openInputStream(uri).use { BitmapFactory.decodeStream(it, null, mal) }
        var steg = 1
        while (maxOf(mal.outWidth, mal.outHeight) / (steg * 2) >= MAKS) steg *= 2
        val raa = r.openInputStream(uri).use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = steg }) } ?: return null
        val grader = runCatching { r.openInputStream(uri)!!.use {
            when (android.media.ExifInterface(it).getAttributeInt(android.media.ExifInterface.TAG_ORIENTATION, 1)) {
                android.media.ExifInterface.ORIENTATION_ROTATE_90 -> 90f; android.media.ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                android.media.ExifInterface.ORIENTATION_ROTATE_270 -> 270f; else -> 0f
            } } }.getOrDefault(0f)
        tilJpeg(raa, grader)
    }.getOrNull()

    fun tilJpeg(b: Bitmap, grader: Float = 0f): ByteArray {
        val s = minOf(1f, MAKS.toFloat() / maxOf(b.width, b.height))
        val ny = Bitmap.createBitmap(b, 0, 0, b.width, b.height, Matrix().apply { postScale(s, s); postRotate(grader) }, true)
        return ByteArrayOutputStream().also { ny.compress(Bitmap.CompressFormat.JPEG, 80, it) }.toByteArray()
    }
}

/** Edge-funksjonen «mat»: Claude finner matvarene, Matvaretabellen og strekkodekildene gir tallene. */
object MatKlient {
    class Feil(val kode: Int, tekst: String) : Exception(tekst)
    data class Tolket(val tittel: String, val varer: List<Vare>, val sporsmal: Sporsmal?)
    /** [vare] er null når varen er ukjent. [navn] kan være kjent likevel. */
    data class Oppslag(val vare: Vare?, val navn: String?)

    private suspend fun kall(ctx: Context, body: JSONObject): JSONObject {
        val t = Konto.token(ctx) ?: throw Feil(-1, INGEN_NETT)
        val s = http("POST", "/functions/v1/mat", body.toString(), t, vent = 80_000)
        if (s.ok) return s.json()
        throw Feil(s.kode, s.json().optString("feil").ifBlank { if (s.kode <= 0) INGEN_NETT else "Mat-tjenesten svarte ikke. Prøv igjen om litt." })
    }
    private fun b64(b: ByteArray) = Base64.encodeToString(b, Base64.NO_WRAP)

    suspend fun tolk(ctx: Context, tekst: String?, bilde: ByteArray?): Tolket {
        val j = kall(ctx, JSONObject().put("handling", "tolk").apply { tekst?.let { put("tekst", it) }; bilde?.let { put("bilde", b64(it)) } })
        return Tolket(j.optString("tittel").ifBlank { "Måltid" }, Json.varer(j.optJSONArray("varer")), Json.sporsmal(j.optJSONObject("sporsmal")))
    }
    suspend fun sok(ctx: Context, tekst: String): List<Vare> = Json.varer(kall(ctx, JSONObject().put("handling", "sok").put("tekst", tekst)).optJSONArray("varer"))
    private fun oppslag(j: JSONObject) = Oppslag(if (j.optBoolean("funnet")) j.optJSONObject("vare")?.let { Json.vare(it) } else null, if (j.isNull("navn")) null else j.optString("navn").takeIf { it.isNotBlank() })
    suspend fun ean(ctx: Context, ean: String) = oppslag(kall(ctx, JSONObject().put("handling", "ean").put("ean", ean)))
    suspend fun etikett(ctx: Context, bilde: ByteArray, ean: String, navn: String?) =
        oppslag(kall(ctx, JSONObject().put("handling", "etikett").put("bilde", b64(bilde)).put("ean", ean).apply { navn?.let { put("navn", it) } }))
}

/**
 * Det Claude holder på med nå. Lever utenfor skjermene: går hun videre mens Claude jobber, lagres måltidet likevel når svaret kommer.
 */
object Tolker {
    sealed interface Tilstand {
        data object Ingen : Tilstand
        data class Venter(val tekst: String?, val bilde: ByteArray?) : Tilstand
        data class Ferdig(val id: String) : Tilstand
        data class Feilet(val melding: String, val tekst: String?, val bilde: ByteArray?, val dato: LocalDate?) : Tilstand
    }
    val tilstand = MutableStateFlow<Tilstand>(Tilstand.Ingen)
    private var jobb = 0

    fun start(ctx: Context, tekst: String?, bilde: ByteArray?, dato: LocalDate?) {
        val nr = ++jobb
        val konto = Konto.id(ctx)
        tilstand.value = Tilstand.Venter(tekst, bilde)
        Sky.scope.launch {
            val ny = try {
                val t = MatKlient.tolk(ctx, tekst, bilde)
                if (Konto.id(ctx) != konto) return@launch   // logget ut imens
                if (t.varer.isEmpty()) throw MatKlient.Feil(422, "Fant ingen mat. Prøv å skrive det i stedet.")
                val id = nyId()
                bilde?.let { Bilder.lagre(ctx, id, it) }
                if (tekst != null && bilde == null) Kladd.lagre(ctx, "")
                Tilstand.Ferdig(Handling.nytt(ctx, t.tittel, t.varer, t.sporsmal, dato, id))
            } catch (e: MatKlient.Feil) {
                if (e.kode >= 500) Feillogg.logg(ctx, "Tolker", "Mat-tjenesten: HTTP ${e.kode}")
                Tilstand.Feilet(e.message ?: INGEN_NETT, tekst, bilde, dato)
            } catch (e: org.json.JSONException) {
                Feillogg.logg(ctx, "Tolker", "Svaret kunne ikke leses")
                Tilstand.Feilet("Svaret kunne ikke leses. Prøv igjen.", tekst, bilde, dato)
            }
            if (nr == jobb) tilstand.value = ny
        }
    }
    fun nullstill() { jobb++; tilstand.value = Tilstand.Ingen }
}

/** Teksten hun skriver under «Skriv» huskes til den er logget, også om hun går ut av appen. */
object Kladd {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("kladd", Context.MODE_PRIVATE)
    fun les(ctx: Context) = prefs(ctx).getString("skriv", "") ?: ""
    fun lagre(ctx: Context, t: String) { prefs(ctx).edit().putString("skriv", t).apply() }
}
