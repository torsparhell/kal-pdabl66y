package no.sparhell.hjem.rn

import android.content.SharedPreferences
import android.util.Base64
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.security.MessageDigest

/** React Native-biblioteket, slik koden trenger det (HjemRN i hjem-rn/android-bygg) */
interface RNVert {
    val motor: String
    /** Fila som kjøres. null: den som fulgte med appen. */
    var kode: String?
    fun start()
    fun riv(grunn: String, ferdig: () -> Unit)
}

/**
 * Hvilken React Native-kode som kjøres (Tor 28.12.2026: nye funksjoner uten nytt bygg). Samme kontroll som `RNKode` på iPhone:
 * riktig motor og bro, sha256, prøvestart, og tilbake til koden som fulgte med når noe feiler. Kode som ikke kom i gang to
 * ganger, brukes aldri igjen. Kalles bare på hovedtråden.
 *
 * Raden «hjem.prove.rn»: Android leser BARE {"v": {"android": {"utgaver": [{"plattform": "android", "kode", "sha", "motor",
 * "bro", "tilBro"}]}}}. Motoren på Android begynner alltid med «a», så de to plattformene kan aldri få hverandres fil.
 */
class RNKode(
    private val lager: SharedPreferences,
    private val mappe: File,
    private val vert: RNVert,
    private val scope: CoroutineScope,
    private val hent: suspend (String) -> ByteArray,
    private val logg: (String, String) -> Unit,
    private val hoved: CoroutineDispatcher = Dispatchers.Main,
) {
    data class Utgave(val kode: String, val sha: String, val motor: String, val bro: Int, val tilBro: Int)

    /** Øker når det er ny kode å vise */
    var runde by mutableIntStateOf(0); private set
    /** Startet ikke, heller ikke med koden som fulgte med appen */
    var stoppet by mutableStateOf(false); private set
    var startet by mutableStateOf(false); private set
    /** Den gamle koden rives, eller ingenting er startet ennå */
    var bytter by mutableStateOf(false); private set

    private var kjort = false
    /** Biblioteket er satt i gang */
    private var rnStartet = false
    private var bygg = ""
    private var feil = 0
    private var henter: String? = null
    private var onsket: String? = null
    var foerBytte: () -> Unit = {}

    private fun fil(sha: String) = File(mappe, "$sha.hbc")
    private val aktiv: String? get() = lager.getString(AKTIV, null)?.split(' ')?.takeIf { it.size == 3 && it[1] == vert.motor && it[2] == BRO.toString() }?.get(0)
    val iBruk: String get() = vert.kode?.let { File(it).nameWithoutExtension } ?: INNEBYGD
    val info: Kart get() = mapOf("sha" to iBruk, "motor" to vert.motor, "bro" to BRO, "valgt" to "nyeste")

    /** Kalles før siden tegnes. `bygg`: versjonen av appen. */
    fun start(bygg: String) {
        if (startet) return
        startet = true
        this.bygg = bygg
        // Ny utgave av appen: begynn med koden som fulgte med
        if (lager.getString("bygg", null) != "$bygg ${vert.motor}") {
            lager.edit().clear().putString("bygg", "$bygg ${vert.motor}").commit()
            mappe.listFiles()?.forEach { it.delete() }
        }
        val prover = lager.getString(PROVER, null)
        if (prover != null && lager.getInt(GANGER, 0) >= 2) {
            logg("vegg.rn.start", "Koden kom ikke i gang: ${prover.take(12)}")
            lager.edit().remove(PROVER).remove(GANGER).commit()
            if (prover == INNEBYGD) { stoppet = true; return }
            forkast(prover)
        }
        velg()
        rnStartet = true
        vert.start()
    }

    private fun forkast(sha: String) { lager.edit().putString(DARLIG, sha).remove(AKTIV).commit(); fil(sha).delete() }

    /** Peker biblioteket på koden som skal kjøres, og noterer forsøket til siden melder at den er oppe */
    private fun velg() {
        var sha = aktiv ?: INNEBYGD
        if (sha != INNEBYGD) {
            // Fila kontrolleres hver gang, ikke bare når den hentes
            val hel = runCatching { sum(fil(sha).readBytes()) == lager.getString(INNHOLD, null) }.getOrDefault(false)
            if (!hel) { logg("vegg.rn.start", "Koden som var hentet, mangler eller er skadet: ${sha.take(12)}"); lager.edit().remove(AKTIV).commit(); sha = INNEBYGD }
        }
        vert.kode = if (sha == INNEBYGD) null else fil(sha).path
        val ganger = if (lager.getString(PROVER, null) == sha) lager.getInt(GANGER, 0) else 0
        lager.edit().putString(PROVER, sha).putInt(GANGER, ganger + 1).commit()
    }

    /** Siden er tegnet uten feil: koden virker */
    fun oppe() { kjort = true; lager.edit().remove(PROVER).remove(GANGER).commit() }

    /** Siden ble lukket før den rakk å si at den virker. Det er ikke et mislykket forsøk. */
    fun lukket() { if (!kjort && startet && !stoppet && feil == 0) lager.edit().remove(PROVER).remove(GANGER).commit() }

    /** Koden kastet en feil. Før siden er tegnet: ett nytt forsøk, så tilbake til koden som fulgte med. */
    fun feilet(dod: Boolean) {
        if (!startet || stoppet) return
        if (kjort) { if (dod) { stoppet = true }; return }
        feil++
        val n = feil; val sha = iBruk
        if (n < 2) { bytt(); feil = n; return }
        if (sha == INNEBYGD) { if (dod) stoppet = true; return }
        logg("vegg.rn.byttet", "Koden feilet to ganger før siden var tegnet, og er tatt ut: ${sha.take(12)}")
        forkast(sha)
        bytt()
    }

    /** «Prøv igjen» på siden som sier at noe stoppet */
    fun provIgjen() {
        stoppet = false
        if (rnStartet) bytt() else { startet = false; start(bygg) }
    }

    private fun bytt() {
        bytter = true
        foerBytte()
        kjort = false; feil = 0
        velg()
        vert.riv("bytter kode") { scope.launch(hoved) { vert.start(); bytter = false; runde++ } }
    }

    /** Raden er slettet, eller har ikke noe for Android: tilbake til koden som fulgte med */
    fun tilInnebygd() {
        onsket = null
        if (aktiv == null) return
        lager.edit().remove(AKTIV).commit()
        logg("vegg.rn.byttet", "Tilbake til koden som fulgte med appen")
        if (startet && !stoppet && vert.kode != null) bytt()
    }

    private fun beste(v: Any?): Utgave? = utgaver(v).filter { u -> u.motor == vert.motor && BRO in u.bro..u.tilBro && u.sha != lager.getString(DARLIG, null) }.maxByOrNull { it.bro }

    /** Ny rad fra serveren (det som står i «data») */
    fun ta(data: Any?) {
        val v = Json.kart(data)?.get("v")
        if (utgaver(v).isEmpty()) { tilInnebygd(); return }
        val u = beste(v) ?: return
        if (henter == u.sha || aktiv == u.sha) return
        henter = u.sha; onsket = u.sha
        scope.launch {
            try {
                val raa = hent(u.kode)
                if (sum(raa) != u.sha) { logg("vegg.rn.henting", "Koden stemmer ikke med sha: ${u.sha.take(12)}"); return@launch }
                val hbc = withContext(Dispatchers.Default) { pakkUt(raa) } ?: run { logg("vegg.rn.henting", "Fila er ikke laget for Android: ${u.sha.take(12)}"); return@launch }
                if (onsket == u.sha) bruk(u.sha, hbc)
            } catch (e: CancellationException) { throw e } catch (e: Exception) {
                // Uten adressen. Prøves igjen neste gang raden leses, og om et minutt.
                logg("vegg.rn.henting", "${e.javaClass.simpleName} for ${u.sha.take(12)}")
                scope.launch { delay(60_000); if (onsket == u.sha && aktiv != u.sha) ta(data) }
            } finally { if (henter == u.sha) henter = null }
        }
    }

    private suspend fun bruk(sha: String, hbc: ByteArray) {
        withContext(Dispatchers.IO) {
            mappe.mkdirs()
            val ny = File(mappe, "$sha.ny"); ny.writeBytes(hbc)
            if (!ny.renameTo(fil(sha))) throw java.io.IOException("Fikk ikke lagret koden")
        }
        lager.edit().putString(AKTIV, "$sha ${vert.motor} $BRO").putString(INNHOLD, sum(hbc)).commit()
        val iBruk = iBruk
        mappe.listFiles()?.forEach { if (it.nameWithoutExtension != sha && it.nameWithoutExtension != iBruk) it.delete() }
        logg("vegg.rn.byttet", "Ny kode hentet: ${sha.take(12)}")
        // Er siden framme, byttes den med en gang. Ellers brukes den nye neste gang.
        if (startet && !stoppet) bytt()
    }

    companion object {
        /** Som `RNKode.bro` på iPhone, men eget løp: tallet gjelder bare broen i denne appen. Øk den når broen endres. */
        const val BRO = 1
        const val INNEBYGD = "innebygd"
        private const val AKTIV = "aktiv"
        private const val PROVER = "prover"
        private const val GANGER = "ganger"
        private const val DARLIG = "darlig"
        private const val INNHOLD = "innhold"
        /** Fila over nett er tekst, så den kan ligge i den samme tabellen som koden til iPhone: denne linja, så koden i base64 */
        const val HODE = "hjem-rn-android 1\n"

        /** Settes bare av testbygget (src/prove), så emulatoren kan hente fra prøveserveren */
        var proveadresse: String? = null

        fun sum(d: ByteArray): String = MessageDigest.getInstance("SHA-256").digest(d).joinToString("") { "%02x".format(it) }
        fun pakkUt(raa: ByteArray): ByteArray? {
            val h = HODE.toByteArray()
            if (raa.size < h.size || !raa.copyOf(h.size).contentEquals(h)) return null
            return runCatching { Base64.decode(raa, h.size, raa.size - h.size, Base64.DEFAULT) }.getOrNull()?.takeIf { it.size > 1000 }
        }
        /** Bare det som uttrykkelig er merket for Android. Alt annet i raden er iPhones og leses ikke. */
        fun utgaver(v: Any?): List<Utgave> = Json.kartliste(Json.kart(Json.kart(v)?.get("android"))?.get("utgaver")).orEmpty().mapNotNull { u ->
            val sha = u["sha"] as? String; val kode = u["kode"] as? String; val motor = u["motor"] as? String; val bro = (u["bro"] as? Double)?.toInt()
            if (u["plattform"] != "android" || sha == null || kode == null || motor == null || bro == null || !Regex("[0-9a-f]{64}").matches(sha) || !motor.startsWith("a") || !(kode.startsWith("https://") || proveadresse?.let(kode::startsWith) == true)) null
            else Utgave(kode, sha, motor, bro, (u["tilBro"] as? Double)?.toInt() ?: bro)
        }
    }
}
