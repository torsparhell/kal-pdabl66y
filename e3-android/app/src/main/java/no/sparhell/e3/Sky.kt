package no.sparhell.e3

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import no.sparhell.felles.FeilBanner
import no.sparhell.felles.Feillogg
import no.sparhell.felles.Konto
import no.sparhell.felles.Ukjent
import no.sparhell.felles.http
import org.json.JSONArray
import org.json.JSONObject
import java.net.URLEncoder
import java.time.Instant

/**
 * Lagrer i kontoen hennes (trening_data, app = e3, låst til henne med radtilgang), som i Symptomer. Telefonen har en kopi, så appen virker
 * uten nett. Ved hver lagring slås telefonen og kontoen sammen (Flett), så to telefoner ikke overskriver hverandre.
 */
object Sky {
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var ventende: Job? = null
    private val laas = Mutex()

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("synk", Context.MODE_PRIVATE)
    private fun ulagret(ctx: Context, id: String) = prefs(ctx).getBoolean("ulagret-$id", false)
    private fun settUlagret(ctx: Context, id: String, v: Boolean) { prefs(ctx).edit().putBoolean("ulagret-$id", v).commit() }
    /** Ønsker, bilder og brukte poeng som ikke er kommet fram ennå. */
    fun harUlagret(ctx: Context, id: String) = ulagret(ctx, id) || Bilder.venter(ctx, id).isNotEmpty() || Vaner.venterNoe(ctx, id)
    fun glem(ctx: Context, id: String) { prefs(ctx).edit().remove("ulagret-$id").commit() }

    fun planleggPush(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        settUlagret(ctx, id, true)
        SkySynk.planlegg(ctx)
        ventende?.cancel()
        // Bare ventetiden avbrytes, aldri en lagring som alt er på vei.
        ventende = scope.launch { delay(1500); scope.launch { sendAlt(ctx) } }
    }

    /** Alt som venter: ønskene, bildene og poengene i Vaner. Sann når alt er framme. */
    suspend fun sendAlt(ctx: Context): Boolean {
        val id = Konto.id(ctx) ?: return false
        val a = !ulagret(ctx, id) || push(ctx)
        val b = Bilder.sendVentende(ctx)
        val c = Vaner.sendVentende(ctx)
        return a && b && c
    }

    private class Rad(val ok: Boolean, val data: Data?, val oppdatert: String?, val kode: Int, val raa: JSONObject? = null)

    private suspend fun hentFraKonto(t: String): Rad {
        val s = http("GET", "/rest/v1/trening_data?select=data,oppdatert&app=eq.e3", token = t)
        if (!s.ok) return Rad(false, null, null, s.kode)
        // Kan ikke svaret leses, regnes det som feil: ellers ble kontoen skrevet over med det telefonen har.
        val rader = runCatching { JSONArray(s.tekst) }.getOrNull() ?: return Rad(false, null, null, 0)
        if (rader.length() == 0) return Rad(true, null, null, s.kode)
        return runCatching {
            val rad = rader.getJSONObject(0); val raa = rad.getJSONObject("data")
            Rad(true, Json.fraJson(raa), rad.getString("oppdatert"), s.kode, raa)
        }.getOrElse { Rad(false, null, null, 0) }
    }

    /** Lagringen gjelder bare hvis kontoen ikke er endret siden vi hentet, ellers hentes og flettes det på nytt. */
    suspend fun push(ctx: Context): Boolean = laas.withLock {
        val id = Konto.id(ctx) ?: return@withLock false
        repeat(3) {
            val t = Konto.token(ctx) ?: return@withLock false
            val fjern = hentFraKonto(t)
            if (!fjern.ok) { feil(ctx, fjern.kode); return@withLock false }
            if (Konto.id(ctx) != id) return@withLock false // logget ut imens
            val d = if (fjern.data != null) Lager.flettInn(ctx) { Flett.flett(it, fjern.data) } else Lager.last(ctx)
            val naa = Instant.now().toString()
            val retur = mapOf("Prefer" to "return=representation")
            val s = if (fjern.oppdatert == null) {
                // Bare ny rad: rakk en annen telefon det først, gir det 409 og et nytt forsøk.
                http("POST", "/rest/v1/trening_data?select=oppdatert", JSONObject().put("user_id", id).put("app", "e3").put("data", Json.tilJson(d)).put("oppdatert", naa).toString(), t, retur)
            } else {
                val data = Json.tilJson(d).let { if (fjern.raa != null && fjern.data != null) Ukjent.behold(fjern.raa, Json.tilJson(fjern.data), it) else it }
                http("PATCH", "/rest/v1/trening_data?select=oppdatert&app=eq.e3&user_id=eq.$id&oppdatert=eq." + URLEncoder.encode(fjern.oppdatert, "UTF-8"),
                    JSONObject().put("data", data).put("oppdatert", naa).toString(), t, retur)
            }
            if (s.ok && runCatching { JSONArray(s.tekst).length() > 0 }.getOrDefault(false)) {
                if (Konto.id(ctx) == id && Lager.data.value === d) settUlagret(ctx, id, false)
                return@withLock true
            }
            if (!s.ok && s.kode != 409) { feil(ctx, s.kode); return@withLock false }
        }
        false
    }

    /** Tømmer raden i kontoen og sletter bildene. Tidspunktet blir stående, så en annen telefon ikke sender alt opp igjen. Poeng i Vaner røres ikke. */
    suspend fun slettAlt(ctx: Context): Boolean = laas.withLock {
        val id = Konto.id(ctx) ?: return@withLock false
        val t = Konto.token(ctx) ?: return@withLock false
        if (!Bilder.slettAlleIKontoen(ctx)) return@withLock false
        val tom = Data(slettetAlt = stempel())
        val body = JSONObject().put("user_id", id).put("app", "e3").put("data", Json.tilJson(tom)).put("oppdatert", Instant.now().toString())
        val s = http("POST", "/rest/v1/trening_data?on_conflict=user_id,app", body.toString(), t, mapOf("Prefer" to "resolution=merge-duplicates,return=minimal"))
        if (!s.ok) return@withLock false
        ventende?.cancel()
        settUlagret(ctx, id, false)
        Lager.slettFil(ctx, id)
        Bilder.slettPaaTelefonen(ctx, id)
        Lager.erstatt(ctx, tom)
        true
    }

    /** Uten nett er alt som det skal. Svarer kontoen med en feil, vises banneret. */
    private fun feil(ctx: Context, kode: Int) {
        if (kode == 0) Feillogg.logg(ctx, "Sky.hent", "Det som ligger i kontoen, kunne ikke leses")
        if (kode > 0 && kode != 401) FeilBanner.vis(ctx, "Kontoen", "HTTP $kode", "Ønskene er lagret på telefonen, men ikke i kontoen ennå.", "Sky.push") { scope.launch { sendAlt(ctx) } }
    }

    /** Henter fra kontoen og slår sammen med telefonen. Har telefonen noe kontoen ikke har, sendes det opp. */
    suspend fun hent(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        val t = Konto.token(ctx) ?: return
        val rad = laas.withLock { hentFraKonto(t) }
        if (!rad.ok || Konto.id(ctx) != id) return
        val etter = Lager.flettInn(ctx) { if (rad.data != null) Flett.flett(it, rad.data) else it }
        if (etter != (rad.data ?: Data())) { settUlagret(ctx, id, true); push(ctx) }
        Bilder.sendVentende(ctx)
        Bilder.rydd(ctx, etter)
    }
}

/** Sender det som venter så snart det er nett, også når appen er lukket. */
class SkySynk(ctx: Context, p: androidx.work.WorkerParameters) : androidx.work.CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        if (Konto.id(ctx) == null) return Result.success()
        Lager.last(ctx)
        return if (Sky.sendAlt(ctx)) Result.success() else Result.retry()
    }

    companion object {
        fun planlegg(ctx: Context) {
            val krav = androidx.work.Constraints.Builder().setRequiredNetworkType(androidx.work.NetworkType.CONNECTED).build()
            val jobb = androidx.work.OneTimeWorkRequestBuilder<SkySynk>().setConstraints(krav)
                .setInitialDelay(5, java.util.concurrent.TimeUnit.SECONDS)
                .setBackoffCriteria(androidx.work.BackoffPolicy.EXPONENTIAL, 30, java.util.concurrent.TimeUnit.SECONDS).build()
            androidx.work.WorkManager.getInstance(ctx.applicationContext).enqueueUniqueWork("e3-synk", androidx.work.ExistingWorkPolicy.KEEP, jobb)
        }
    }
}
