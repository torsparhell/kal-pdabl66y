package no.sparhell.e3
// balanse-ok: [ står i tekststrenger (søk i nettsider); bygget på GitHub kompilerte

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.util.Base64
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import no.sparhell.felles.Feillogg
import no.sparhell.felles.Konto
import no.sparhell.felles.iTest
import no.sparhell.felles.nettKall
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant

/**
 * Bildene av ønskene. De ligger på telefonen og i den private bøtta «e3-bilder» i kontoen (bare hennes mappe), så den andre telefonen også
 * får dem. Et bilde endres aldri: et nytt bilde får ny id. Bilder ingen ønsker bruker lenger, ryddes etter et døgn (så Angre virker).
 */
object Bilder {
    private const val MAKS = 1024
    private const val BOTTE = "e3-bilder"
    private const val DOGN = 24 * 3_600_000L
    private val laas = Mutex()
    private val prefsLaas = Any()
    private val minne = object : android.util.LruCache<String, Bitmap>(24 * 1024) { override fun sizeOf(k: String, b: Bitmap) = maxOf(1, b.byteCount / 1024) }

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("bilder", Context.MODE_PRIVATE)
    private fun mappe(ctx: Context, konto: String) = File(ctx.filesDir, "bilder-$konto").apply { mkdirs() }
    fun fil(ctx: Context, id: String): File = File(mappe(ctx, Konto.id(ctx) ?: "lokal"), "$id.jpg")
    private fun gyldig(id: String) = Regex("[0-9a-fA-F-]{36}").matches(id)

    /** Bilder som ikke er kommet til kontoen ennå. */
    fun venter(ctx: Context, konto: String): Set<String> = prefs(ctx).getStringSet("venter-$konto", null)?.toSet() ?: emptySet()
    private fun endreVenter(ctx: Context, konto: String, f: (Set<String>) -> Set<String>) = synchronized(prefsLaas) {
        prefs(ctx).edit().putStringSet("venter-$konto", f(venter(ctx, konto))).commit()
    }

    /** Leser et bilde, snur det riktig vei og krymper det. Null når det ikke er et bilde. */
    fun krymp(maks: Int = MAKS, apne: () -> InputStream?): ByteArray? = runCatching {
        val mal = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        apne()?.use { BitmapFactory.decodeStream(it, null, mal) } ?: Unit
        var steg = 1
        while (maxOf(mal.outWidth, mal.outHeight) / (steg * 2) >= maks) steg *= 2
        val raa = apne()?.use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = steg }) } ?: return null
        val grader = runCatching { apne()!!.use {
            when (android.media.ExifInterface(it).getAttributeInt(android.media.ExifInterface.TAG_ORIENTATION, 1)) {
                android.media.ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                android.media.ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                android.media.ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
        } }.getOrDefault(0f)
        val s = minOf(1f, maks.toFloat() / maxOf(raa.width, raa.height))
        val dreid = Bitmap.createBitmap(raa, 0, 0, raa.width, raa.height, Matrix().apply { postScale(s, s); postRotate(grader) }, true)
        // JPEG har ikke gjennomsiktighet: varebilder med gjennomsiktig bakgrunn fikk ellers svart bakgrunn.
        val flate = if (dreid.hasAlpha()) Bitmap.createBitmap(dreid.width, dreid.height, Bitmap.Config.ARGB_8888).also {
            android.graphics.Canvas(it).apply { drawColor(android.graphics.Color.WHITE); drawBitmap(dreid, 0f, 0f, null) }
        } else dreid
        ByteArrayOutputStream().also { flate.compress(Bitmap.CompressFormat.JPEG, 80, it) }.toByteArray()
    }.getOrNull()

    fun kameraFil(ctx: Context): File = File(File(ctx.cacheDir, "kamera").apply { mkdirs() }, "${nyId()}.jpg")
    /** Adressen kameraappen får skrive til. Byttes i testene: FileProvider kjenner ikke igjen filstier på Windows, der testene kjøres. */
    var uri: (Context, File) -> Uri = { ctx, f -> androidx.core.content.FileProvider.getUriForFile(ctx, "${ctx.packageName}.filer", f) }

    /** Lagrer et ferdig krympet bilde og gir id-en. Null når telefonen ikke fikk lagret det. */
    fun lagre(ctx: Context, jpeg: ByteArray): String? {
        val konto = Konto.id(ctx) ?: return null
        val id = nyId()
        return runCatching { fil(ctx, id).writeBytes(jpeg); endreVenter(ctx, konto) { it + id }; id }
            .onFailure { Feillogg.logg(ctx, "Bilder.lagre", "Bildet ble ikke lagret: ${it.javaClass.simpleName}") }.getOrNull()
    }

    /** Bildet fra minnet eller telefonen, ellers fra kontoen. */
    suspend fun last(ctx: Context, id: String): Bitmap? {
        if (!gyldig(id)) return null
        minne.get(id)?.let { return it }
        return withContext(Dispatchers.IO) {
            val f = fil(ctx, id)
            if (!f.exists()) {
                val konto = Konto.id(ctx) ?: return@withContext null
                val s = nettKall(ctx, "GET", "/storage/v1/object/authenticated/$BOTTE/$konto/$id") ?: return@withContext null
                if (!s.ok || Konto.id(ctx) != konto) return@withContext null
                val b = runCatching { Base64.decode(s.tekst, Base64.DEFAULT) }.getOrNull()?.takeIf { it.isNotEmpty() } ?: return@withContext null
                runCatching { File(f.path + ".tmp").let { it.writeBytes(b); it.renameTo(f) } }
            }
            BitmapFactory.decodeFile(f.path)?.also { minne.put(id, it) }
        }
    }

    suspend fun sendVentende(ctx: Context): Boolean = laas.withLock {
        val konto = Konto.id(ctx) ?: return@withLock false
        for (id in venter(ctx, konto)) {
            val f = fil(ctx, id)
            if (f.exists()) {
                val s = nettKall(ctx, "POST", "/storage/v1/object/$BOTTE/$konto/$id", Base64.encodeToString(f.readBytes(), Base64.NO_WRAP), mapOf("Content-Type" to "text/plain")) ?: return@withLock false
                // Finnes det alt, kom det fram forrige gang uten at telefonen fikk svar.
                val finnes = s.kode == 409 || (s.kode == 400 && ("Duplicate" in s.tekst || "already exists" in s.tekst))
                if (!s.ok && !finnes) {
                    if (s.kode > 0) Feillogg.logg(ctx, "Bilder.send", "Bildet kom ikke til kontoen (HTTP ${s.kode})")
                    return@withLock false
                }
            }
            endreVenter(ctx, konto) { it - id }
        }
        true
    }

    /** Navnene i mappa hennes, med tidspunktet de ble lagt inn. Null når kontoen ikke svarte. */
    private suspend fun iKontoen(ctx: Context, konto: String): List<Pair<String, Instant>>? {
        val s = nettKall(ctx, "POST", "/storage/v1/object/list/$BOTTE", JSONObject().put("prefix", konto).put("limit", 1000).toString()) ?: return null
        if (!s.ok) return null
        val a = runCatching { JSONArray(s.tekst) }.getOrNull() ?: return null
        return (0 until a.length()).mapNotNull { a.optJSONObject(it) }.filter { gyldig(it.optString("name")) }
            .map { it.getString("name") to (no.sparhell.felles.lesTid(it.optString("created_at")) ?: Instant.now()) }
    }

    private suspend fun slettIKontoen(ctx: Context, konto: String, ider: List<String>): Boolean = ider.isEmpty() ||
        nettKall(ctx, "DELETE", "/storage/v1/object/$BOTTE", JSONObject().put("prefixes", JSONArray(ider.map { "$konto/$it" })).toString())?.ok == true

    suspend fun slettAlleIKontoen(ctx: Context): Boolean {
        val konto = Konto.id(ctx) ?: return false
        repeat(20) {
            val alle = iKontoen(ctx, konto) ?: return false
            if (alle.isEmpty()) return true
            if (!slettIKontoen(ctx, konto, alle.map { it.first })) return false
        }
        return false
    }

    fun slettPaaTelefonen(ctx: Context, konto: String) {
        minne.evictAll()
        mappe(ctx, konto).deleteRecursively()
        File(ctx.cacheDir, "kamera").deleteRecursively()
        synchronized(prefsLaas) { prefs(ctx).edit().remove("venter-$konto").remove("ryddet-$konto").commit() }
    }

    /** Høyst én gang i døgnet: tar bort bilder ingen ønsker bruker, når de er mer enn et døgn gamle. */
    suspend fun rydd(ctx: Context, d: Data) {
        val konto = Konto.id(ctx) ?: return
        val naa = System.currentTimeMillis()
        if (naa - prefs(ctx).getLong("ryddet-$konto", 0) < DOGN) return
        val brukes = d.aktive.map { it.bilde }.toSet()
        fun gammel(f: File) = naa - f.lastModified() > DOGN
        mappe(ctx, konto).listFiles()?.filter { it.nameWithoutExtension !in brukes && gammel(it) }?.forEach { it.delete() }
        File(ctx.cacheDir, "kamera").listFiles()?.filter(::gammel)?.forEach { it.delete() }
        val alle = iKontoen(ctx, konto) ?: return
        val borte = alle.filter { (id, tid) -> id !in brukes && naa - tid.toEpochMilli() > DOGN }.map { it.first }
        if (slettIKontoen(ctx, konto, borte)) prefs(ctx).edit().putLong("ryddet-$konto", naa).apply()
    }
}

// ---------- Bilder fra nettet ----------

class NettFil(val type: String, val innhold: ByteArray, val adresse: String)

/** Bare for testene: svarer i stedet for nettet. */
@Volatile var webForTest: ((String) -> NettFil?)? = null

/** Finner bilder på en nettside. Alt skjer på telefonen, uten nøkler eller noe om henne. */
object Nettbilder {
    class Funn(val adresse: String, val jpeg: ByteArray)

    private suspend fun hent(adresse: String, maks: Int): NettFil? = withContext(Dispatchers.IO) {
        webForTest?.let { return@withContext it(adresse) }
        if (iTest) return@withContext null
        runCatching {
            val c = URL(adresse).openConnection() as HttpURLConnection
            try {
                c.connectTimeout = 10_000; c.readTimeout = 15_000
                // Mange nettbutikker svarer ikke uten en vanlig nettleser som avsender.
                c.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 15; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36")
                c.setRequestProperty("Accept", "text/html,image/webp,image/jpeg,image/png,*/*;q=0.8")
                c.setRequestProperty("Accept-Language", "nb-NO,nb;q=0.9,en;q=0.6")
                if (c.responseCode !in 200..299) return@runCatching null
                val ut = ByteArrayOutputStream(); val b = ByteArray(16 * 1024)
                c.inputStream.use { inn -> while (ut.size() < maks) { val n = inn.read(b); if (n < 0) break; ut.write(b, 0, n) } }
                NettFil(c.contentType ?: "", ut.toByteArray(), c.url.toString())
            } finally { c.disconnect() }
        }.getOrNull()
    }

    private fun attributt(tagg: String, navn: String): String? =
        Regex("""(?<![\w-])${Regex.escape(navn)}\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>"']+))""", RegexOption.IGNORE_CASE).find(tagg)
            ?.let { m -> m.groupValues.drop(1).firstOrNull { it.isNotEmpty() } }?.replace("&amp;", "&")?.trim()

    private fun bildeILd(x: Any?, ut: MutableList<String>) {
        when (x) {
            is JSONObject -> for (k in x.keys()) {
                val v = x.opt(k)
                if (k == "image" || k == "contentUrl") when (v) {
                    is String -> ut += v
                    is JSONArray -> for (i in 0 until v.length()) (v.opt(i) as? String)?.let { ut += it } ?: bildeILd(v.opt(i), ut)
                    is JSONObject -> v.optString("url").takeIf { it.isNotEmpty() }?.let { ut += it } ?: bildeILd(v, ut)
                } else bildeILd(v, ut)
            }
            is JSONArray -> for (i in 0 until x.length()) bildeILd(x.opt(i), ut)
        }
    }

    /** Bildeadressene på siden, de butikken selv peker på først. */
    fun finn(html: String, side: String): List<String> {
        val ut = mutableListOf<String>()
        val i = RegexOption.IGNORE_CASE
        for (m in Regex("<meta\\b[^>]*>", i).findAll(html)) {
            val navn = (attributt(m.value, "property") ?: attributt(m.value, "name") ?: "").lowercase()
            if (navn in setOf("og:image", "og:image:url", "og:image:secure_url", "twitter:image", "twitter:image:src")) attributt(m.value, "content")?.let { ut += it }
        }
        for (m in Regex("<script\\b[^>]*ld\\+json[^>]*>(.*?)</script>", setOf(i, RegexOption.DOT_MATCHES_ALL)).findAll(html)) {
            val t = m.groupValues[1].trim()
            runCatching { bildeILd(if (t.startsWith("[")) JSONArray(t) else JSONObject(t), ut) }
        }
        for (m in Regex("<img\\b[^>]*>", i).findAll(html)) {
            val storst = (attributt(m.value, "srcset") ?: attributt(m.value, "data-srcset"))?.split(Regex(",\\s+"))?.lastOrNull()?.trim()?.substringBefore(' ')
            (storst ?: attributt(m.value, "data-src") ?: attributt(m.value, "src"))?.let { ut += it }
        }
        return ut.filter { it.isNotBlank() && !it.startsWith("data:") && !it.substringBefore('?').endsWith(".svg", true) }
            .mapNotNull { a -> runCatching { URL(URL(side), a.replace(" ", "%20")).toString() }.getOrNull() }
            .map { if (it.startsWith("http://")) "https://" + it.substring(7) else it }
            .filter { it.startsWith("https://") }.distinct().take(16)
    }

    /** Bildene på adressen, ferdig krympet. Er adressen selv et bilde, er det det ene funnet. Null når siden ikke svarte. */
    suspend fun sok(lenke: String): List<Funn>? {
        val adresse = helLenke(lenke) ?: return null
        val side = hent(adresse, 4_000_000) ?: return null
        if (side.type.startsWith("image/")) {
            // Et stort bilde kan være kuttet av grensen for nettsider: hentes på nytt med plass nok.
            val hele = if (side.innhold.size >= 4_000_000) hent(adresse, 15_000_000) ?: side else side
            return listOfNotNull(tilFunn(hele))
        }
        val tegnsett = Regex("charset=([\\w-]+)", RegexOption.IGNORE_CASE).find(side.type)?.groupValues?.get(1)
        val html = String(side.innhold, runCatching { charset(tegnsett ?: "UTF-8") }.getOrDefault(Charsets.UTF_8))
        // Fire om gangen, så mange store bilder ikke fyller minnet.
        return finn(html, side.adresse).chunked(4).flatMap { fire ->
            coroutineScope { fire.map { a -> async(Dispatchers.Default) { hent(a, 15_000_000)?.let { f -> tilFunn(NettFil(f.type, f.innhold, a)) } } }.awaitAll().filterNotNull() }
        }.distinctBy { it.jpeg.contentHashCode() }
    }

    /** Knapper, logoer og sporingsbilder er små, og tas ikke med. */
    private fun tilFunn(f: NettFil): Funn? {
        val m = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(f.innhold, 0, f.innhold.size, m)
        if (m.outWidth < 120 || m.outHeight < 120) return null
        return Bilder.krymp { ByteArrayInputStream(f.innhold) }?.let { Funn(f.adresse, it) }
    }
}
