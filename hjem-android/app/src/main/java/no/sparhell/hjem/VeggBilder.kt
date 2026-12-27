package no.sparhell.hjem

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.util.Locale
import java.util.concurrent.TimeUnit

/**
 * «Album til veggen»: bildene i ett album på telefonen vises på veggskjermen (iPaden, «Telefonen» i bildeflisa).
 * Bare albumet som er valgt leses og sendes. Bildene skaleres ned til høyst 2048 × 1536 og pakkes på nytt som JPEG,
 * så ingen posisjon eller andre opplysninger følger med. De ligger i den private bøtta «hjem-veggbilder», i en mappe
 * per person. Det som tas ut av albumet, slettes der. Feilloggen får aldri albumnavn eller noe om bildene.
 */
object VeggBilder {
    private const val BOTTE = "hjem-veggbilder"
    private const val MAKS = 500
    private const val NAA = "vegg-naa"
    private const val TIMEVIS = "vegg-timevis"
    private const val VAKT = "vegg-vakt"
    private val las = Mutex()

    enum class Tilgang { ALLE, UTVALGTE, INGEN }

    data class Album(val id: String, val navn: String, val antall: Int)

    /** Det som står i Innstillinger. `tommes`: valget er tatt bort, men bildene ligger ennå på veggen. */
    data class Status(
        val albumId: String? = null, val albumNavn: String = "", val antall: Int = 0, val iAlbum: Int = 0,
        val sist: Long = 0, val feil: String? = null, val kode: String? = null, val tommes: Boolean = false,
    )

    var status by mutableStateOf(Status())
        private set
    /** «Sender 3 av 24» mens det pågår */
    var framdrift by mutableStateOf<String?>(null)
        private set

    private fun album(): String? = Api.prefs.getString("veggAlbum", null)

    fun oppfrisk() {
        val p = Api.prefs
        status = Status(
            album(), p.getString("veggAlbumNavn", "") ?: "", p.getInt("veggAntall", 0), p.getInt("veggIAlbum", 0),
            p.getLong("veggSist", 0), p.getString("veggFeil", null), p.getString("veggKode", null),
            tommes = album() == null && p.getString("veggMappe", null) != null,
        )
    }

    // ---------- tilgang ----------

    fun tillatelser(): Array<String> = when {
        Build.VERSION.SDK_INT >= 34 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        Build.VERSION.SDK_INT >= 33 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES)
        else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    fun tilgang(ctx: Context): Tilgang {
        fun har(t: String) = ContextCompat.checkSelfPermission(ctx, t) == PackageManager.PERMISSION_GRANTED
        return when {
            Build.VERSION.SDK_INT < 33 -> if (har(Manifest.permission.READ_EXTERNAL_STORAGE)) Tilgang.ALLE else Tilgang.INGEN
            har(Manifest.permission.READ_MEDIA_IMAGES) -> Tilgang.ALLE
            // Android 14: «Velg bilder». Da ser appen ikke nye bilder i albumet, så vi synker ikke.
            Build.VERSION.SDK_INT >= 34 && har(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED) -> Tilgang.UTVALGTE
            else -> Tilgang.INGEN
        }
    }

    // ---------- valget ----------

    fun velg(ctx: Context, a: Album, hvem: String) {
        // Mappa står fast når den først er valgt, så ingenting blir liggende igjen om «Hvem» byttes
        val mappe = Api.prefs.getString("veggMappe", null) ?: hvem
        Api.prefs.edit().putString("veggAlbum", a.id).putString("veggAlbumNavn", a.navn).putString("veggMappe", mappe)
            .putInt("veggIAlbum", a.antall).remove("veggSist").remove("veggFeil").remove("veggKode").apply()
        planlegg(ctx)
    }

    /** Ingen album: bildene tas av veggen */
    fun taBort(ctx: Context) {
        Api.prefs.edit().remove("veggAlbum").remove("veggAlbumNavn").remove("veggFeil").remove("veggKode").apply()
        planlegg(ctx)
    }

    // ---------- når det synkes ----------

    private val nett get() = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()

    /** Med en gang, hver time, og når bildene på telefonen endres. Kalles hver gang appen kommer fram. */
    fun planlegg(ctx: Context) {
        val wm = WorkManager.getInstance(ctx)
        oppfrisk()
        if (album() == null) {
            wm.cancelUniqueWork(TIMEVIS)
            wm.cancelUniqueWork(VAKT)
            if (status.tommes) kjorNaa(ctx) else wm.cancelUniqueWork(NAA)
            return
        }
        wm.enqueueUniquePeriodicWork(TIMEVIS, ExistingPeriodicWorkPolicy.KEEP,
            PeriodicWorkRequestBuilder<VeggJobb>(1, TimeUnit.HOURS).setConstraints(nett).build())
        planleggVakt(ctx, ExistingWorkPolicy.KEEP)
        kjorNaa(ctx)
    }

    fun kjorNaa(ctx: Context) {
        WorkManager.getInstance(ctx).enqueueUniqueWork(NAA, ExistingWorkPolicy.REPLACE,
            OneTimeWorkRequestBuilder<VeggJobb>().setConstraints(nett)
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 1, TimeUnit.MINUTES).build())
    }

    fun planleggVakt(ctx: Context, hvis: ExistingWorkPolicy) {
        val naarBilderEndres = Constraints.Builder()
            .addContentUriTrigger(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, true)
            .setTriggerContentUpdateDelay(10, TimeUnit.SECONDS)
            .setTriggerContentMaxDelay(2, TimeUnit.MINUTES)
            .build()
        WorkManager.getInstance(ctx).enqueueUniqueWork(VAKT, hvis,
            OneTimeWorkRequestBuilder<VeggVakt>().setConstraints(naarBilderEndres).build())
    }

    fun harValg(): Boolean = album() != null

    // ---------- albumene på telefonen ----------

    fun albumer(ctx: Context): List<Album> {
        val navn = HashMap<String, String>()
        val antall = HashMap<String, Int>()
        val kolonner = arrayOf(MediaStore.Images.Media.BUCKET_ID, MediaStore.Images.Media.BUCKET_DISPLAY_NAME)
        ctx.contentResolver.query(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, kolonner, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val id = c.getString(0) ?: continue
                navn[id] = c.getString(1) ?: "Uten navn"
                antall[id] = (antall[id] ?: 0) + 1
            }
        }
        return navn.map { Album(it.key, it.value, antall[it.key] ?: 0) }.sortedBy { it.navn.lowercase() }
    }

    private class Bilde(val navn: String, val tatt: Long, val uri: Uri)

    /** Bildene i albumet, nyeste først. Navnet sier når bildet er tatt, så iPaden får dem i riktig rekkefølge. */
    private fun les(ctx: Context, albumId: String): List<Bilde> {
        val kolonner = arrayOf(MediaStore.Images.Media._ID, MediaStore.Images.Media.DATE_TAKEN,
            MediaStore.Images.Media.DATE_ADDED, MediaStore.Images.Media.DATE_MODIFIED)
        val ut = mutableListOf<Bilde>()
        val c = ctx.contentResolver.query(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, kolonner,
            "${MediaStore.Images.Media.BUCKET_ID} = ?", arrayOf(albumId), null)
            // Uten svar vet vi ikke hva som er i albumet: da slettes ingenting
            ?: throw IllegalStateException("MediaStore svarte ikke")
        c.use {
            while (it.moveToNext()) {
                val id = it.getLong(0)
                val tatt = it.getLong(1).takeIf { t -> t > 0 } ?: (it.getLong(2) * 1000)
                ut += Bilde(String.format(Locale.ROOT, "%013d-%d-%d.jpg", tatt, id, it.getLong(3)), tatt,
                    ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id))
            }
        }
        return ut.sortedByDescending { it.tatt }
    }

    // ---------- synken ----------

    /** false = prøv igjen senere */
    suspend fun synk(ctx: Context): Boolean = las.withLock {
        withContext(Dispatchers.IO) {
            val mappe = Api.prefs.getString("veggMappe", null) ?: return@withContext true
            val valgt = album()
            try {
                if (valgt != null && tilgang(ctx) != Tilgang.ALLE) return@withContext true   // Innstillinger sier fra
                val alle = if (valgt == null) emptyList() else les(ctx, valgt)
                val onsket = alle.take(MAKS)
                val navnene = onsket.map { it.navn }.toSet()
                val paaServer = liste(mappe)
                val bort = paaServer - navnene
                if (bort.isNotEmpty()) slett(mappe, bort)
                var antall = paaServer.size - bort.size
                val nye = onsket.filter { it.navn !in paaServer }
                var hoppet = 0
                nye.forEachIndexed { i, b ->
                    ensureActive()
                    if (album() != valgt) return@withContext true   // valget er byttet: den nye jobben tar over
                    framdrift = "Sender ${i + 1} av ${nye.size}"
                    // Ett ødelagt bilde skal ikke stoppe resten
                    val jpg = try { krymp(ctx, b.uri) } catch (e: Exception) { hoppet++; null } catch (e: OutOfMemoryError) { hoppet++; null }
                    if (jpg != null) {
                        Api.lagring("POST", "object/$BOTTE/$mappe/${b.navn}", jpg.toRequestBody("image/jpeg".toMediaType()), erstatt = true)
                        antall++
                        Api.prefs.edit().putInt("veggAntall", antall).apply()
                    }
                }
                if (album() != valgt) return@withContext true
                val e = Api.prefs.edit().putInt("veggAntall", antall).putInt("veggIAlbum", alle.size)
                    .putLong("veggSist", System.currentTimeMillis()).remove("veggFeil").remove("veggKode")
                if (valgt == null) e.remove("veggMappe")
                if (hoppet > 0) {
                    val tekst = if (hoppet == 1) "1 bilde kunne ikke leses." else "$hoppet bilder kunne ikke leses."
                    e.putString("veggFeil", tekst).putString("veggKode", "bildefil")
                    Feillogg.logg("vegg.bilder", "Bilder til veggen: $tekst", null)
                }
                e.apply()
                true
            } catch (e: CancellationException) {
                throw e
            } catch (e: java.io.IOException) {
                feilet("uten nett", "Ingen kontakt. Sendes når nettet er tilbake.")
                false
            } catch (e: ApiFeil) {
                feilet("HTTP ${e.kode}", "Serveren tok ikke imot bildene.")
                Feillogg.logg("vegg.bilder", "Bilder til veggen feilet (HTTP ${e.kode})", e)
                !(e.kode >= 500 || e.kode == 408 || e.kode == 429)
            } catch (e: Exception) {
                feilet(e.javaClass.simpleName, "Kunne ikke lese eller sende albumet.")
                // Uten selve feilteksten: den kan inneholde noe om bildene
                Feillogg.logg("vegg.bilder", "Bilder til veggen feilet (${e.javaClass.simpleName})", null)
                true
            } finally {
                framdrift = null
                oppfrisk()
            }
        }
    }

    private fun feilet(kode: String, tekst: String) {
        Api.prefs.edit().putString("veggFeil", tekst).putString("veggKode", kode).apply()
    }

    private suspend fun liste(mappe: String): Set<String> {
        val svar = JSONArray(Api.lagring("POST", "object/list/$BOTTE",
            JSONObject().put("prefix", mappe).put("limit", 1000).put("offset", 0).toString()
                .toRequestBody("application/json".toMediaType())))
        return (0 until svar.length()).map { svar.getJSONObject(it).getString("name") }.filter { it.endsWith(".jpg") }.toSet()
    }

    private suspend fun slett(mappe: String, navn: Set<String>) {
        Api.lagring("DELETE", "object/$BOTTE",
            JSONObject().put("prefixes", JSONArray(navn.map { "$mappe/$it" })).toString()
                .toRequestBody("application/json".toMediaType()))
    }

    // ---------- nedskalering ----------

    /** Lengste side høyst 2048 og korteste høyst 1536, stående som liggende */
    private fun skala(b: Int, h: Int): Float = minOf(1f, 2048f / maxOf(b, h), 1536f / minOf(b, h))

    /** En ny JPEG av bare bildepunktene: ingen EXIF, ingen posisjon */
    private fun krymp(ctx: Context, uri: Uri): ByteArray {
        val bilde = if (Build.VERSION.SDK_INT >= 28) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(ctx.contentResolver, uri)) { d, info, _ ->
                val s = skala(info.size.width, info.size.height)
                d.setTargetSize(maxOf(1, (info.size.width * s).toInt()), maxOf(1, (info.size.height * s).toInt()))
                d.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                d.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.SRGB))
            }
        } else eldre(ctx, uri)
        val ut = ByteArrayOutputStream()
        check(bilde.compress(Bitmap.CompressFormat.JPEG, 82, ut))
        bilde.recycle()
        return ut.toByteArray()
    }

    /** Android 8: rotasjonen i EXIF må legges på for hånd */
    private fun eldre(ctx: Context, uri: Uri): Bitmap {
        fun strom() = ctx.contentResolver.openInputStream(uri) ?: throw java.io.FileNotFoundException()
        val mal = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        strom().use { BitmapFactory.decodeStream(it, null, mal) }
        var del = 1
        while (maxOf(mal.outWidth, mal.outHeight) / (del * 2) >= 2048) del *= 2
        val stort = strom().use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = del }) }
            ?: throw IllegalStateException("ukjent bildefil")
        val vridd = strom().use { ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) }
        val s = skala(stort.width, stort.height)
        val m = Matrix().apply {
            postScale(s, s)
            postRotate(when (vridd) { 3 -> 180f; 6 -> 90f; 8 -> 270f; else -> 0f })
        }
        return Bitmap.createBitmap(stort, 0, 0, stort.width, stort.height, m, true)
    }
}

/** Selve synken: med en gang, hver time og etter en feil */
class VeggJobb(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result {
        Api.init(applicationContext)
        if (!Api.innlogget) return Result.success()
        return if (VeggBilder.synk(applicationContext)) Result.success() else Result.retry()
    }
}

/** Vekkes når bildene på telefonen endres. Et slikt varsel gjelder bare én gang, så den legger seg inn på nytt. */
class VeggVakt(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result {
        Api.init(applicationContext)
        if (VeggBilder.harValg()) {
            VeggBilder.kjorNaa(applicationContext)
            VeggBilder.planleggVakt(applicationContext, ExistingWorkPolicy.APPEND_OR_REPLACE)
        }
        return Result.success()
    }
}
