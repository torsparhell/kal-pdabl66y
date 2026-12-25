package no.sparhell.symptomer

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import no.sparhell.felles.FeilBanner
import no.sparhell.felles.Konto
import no.sparhell.felles.http
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant

/**
 * Lagrer i kontoen hennes (trening_data, app = symptomer, låst til henne med radtilgang). Telefonen har en kopi,
 * så appen virker uten nett. Ved hver lagring slås telefonen og kontoen sammen (Flett), så to telefoner ikke
 * overskriver hverandre.
 */
object Sky {
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    val status = MutableStateFlow("")
    private var ventende: Job? = null
    private val laas = Mutex()

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("synk", Context.MODE_PRIVATE)
    fun harUlagret(ctx: Context, id: String) = prefs(ctx).getBoolean("ulagret-$id", false)
    private fun settUlagret(ctx: Context, v: Boolean) { Konto.id(ctx)?.let { prefs(ctx).edit().putBoolean("ulagret-$it", v).apply() } }
    fun glem(ctx: Context, id: String?) { if (id != null) prefs(ctx).edit().remove("ulagret-$id").apply() }

    fun planleggPush(ctx: Context) {
        if (Konto.id(ctx) == null) return
        settUlagret(ctx, true)
        SkySynk.planlegg(ctx)
        ventende?.cancel()
        // Bare ventetiden avbrytes, aldri en lagring som alt er på vei: den kunne ha kommet fram uten at telefonen fikk vite det (23.12.2026).
        ventende = scope.launch { delay(1500); scope.launch { push(ctx) } }
    }

    private class Rad(val ok: Boolean, val data: Data?, val oppdatert: String?, val kode: Int, val raa: JSONObject? = null)

    private suspend fun hentFraKonto(t: String): Rad {
        val s = http("GET", "/rest/v1/trening_data?select=data,oppdatert&app=eq.symptomer", token = t)
        if (!s.ok) return Rad(false, null, null, s.kode)
        val rad = runCatching { JSONArray(s.tekst).getJSONObject(0) }.getOrNull() ?: return Rad(true, null, null, s.kode)
        // Kan ikke det i kontoen leses, regnes det som feil: ellers ble det skrevet over med det telefonen har.
        val data = runCatching { Json.fraJson(rad.getJSONObject("data")) }.getOrNull() ?: return Rad(false, null, null, 0)
        return Rad(true, data, rad.optString("oppdatert"), s.kode, rad.getJSONObject("data"))
    }

    /**
     * Slår sammen med kontoen og lagrer der. Lagringen gjelder bare hvis kontoen ikke er endret siden vi hentet
     * (oppdatert er lik), ellers hentes og flettes det på nytt – så to telefoner ikke overskriver hverandre (gk 21.12.2026).
     * Uten nett prøver WorkManager igjen av seg selv.
     */
    suspend fun push(ctx: Context): Boolean = laas.withLock {
        val id = Konto.id(ctx) ?: return@withLock false
        repeat(3) {
            val t = Konto.token(ctx) ?: run { status.value = "Venter på nett"; return@withLock false }
            val fjern = hentFraKonto(t)
            if (!fjern.ok) { feil(ctx, fjern.kode); return@withLock false }
            if (Konto.id(ctx) != id) return@withLock false // logget ut imens
            val d = if (fjern.data != null) Lager.flettInn(ctx) { Flett.flett(it, fjern.data) } else Lager.last(ctx)
            val naa = Instant.now().toString()
            val s = if (fjern.oppdatert == null) {
                val body = JSONObject().put("user_id", id).put("app", "symptomer").put("data", Json.tilJson(d)).put("oppdatert", naa).toString()
                // Bare ny rad: finnes raden alt (en annen telefon rakk først), gir det 409 og et nytt forsøk.
                http("POST", "/rest/v1/trening_data", body, t, mapOf("Prefer" to "return=representation"))
            } else {
                val data = Json.tilJson(d).let { if (fjern.raa != null && fjern.data != null) no.sparhell.felles.Ukjent.behold(fjern.raa, Json.tilJson(fjern.data), it) else it }
                val body = JSONObject().put("data", data).put("oppdatert", naa).toString()
                http("PATCH", "/rest/v1/trening_data?app=eq.symptomer&user_id=eq.$id&oppdatert=eq." +
                    java.net.URLEncoder.encode(fjern.oppdatert, "UTF-8"), body, t, mapOf("Prefer" to "return=representation"))
            }
            val traff = s.ok && runCatching { JSONArray(s.tekst).length() > 0 }.getOrDefault(false)
            if (traff) {
                if (Konto.id(ctx) != id) return@withLock true
                if (Lager.data.value === d) settUlagret(ctx, false)
                Lager.fraOdelagtFil = false
                status.value = "Lagret i kontoen"
                return@withLock true
            }
            if (!s.ok && s.kode != 409) { feil(ctx, s.kode); return@withLock false }
        }
        status.value = "Venter på nett"
        false
    }

    /**
     * Sletter alt i Symptomer i kontoen og på telefonen. Starter på nytt med oppstartsskjermen. Raden i kontoen tømmes og får bare
     * tidspunktet for slettingen: ble den fjernet helt, sendte en annen telefon alt sammen opp igjen (22.12.2026).
     */
    suspend fun slettAlt(ctx: Context): Boolean = laas.withLock {
        val id = Konto.id(ctx) ?: return@withLock false
        val t = Konto.token(ctx) ?: return@withLock false
        val tom = Data(slettetAlt = stempel())
        val body = JSONObject().put("user_id", id).put("app", "symptomer").put("data", Json.tilJson(tom)).put("oppdatert", Instant.now().toString())
        val s = http("POST", "/rest/v1/trening_data?on_conflict=user_id,app", body.toString(), t, mapOf("Prefer" to "resolution=merge-duplicates,return=minimal"))
        if (!s.ok) return@withLock false
        ventende?.cancel()
        settUlagret(ctx, false)
        Lager.slettFil(ctx, id)
        Lager.erstatt(ctx, tom)
        true
    }

    /** Uten nett er alt som det skal (appen virker på telefonen). Svarer kontoen med en feil, vises banneret. */
    private fun feil(ctx: Context, kode: Int) {
        status.value = "Venter på nett"
        if (kode == 0) no.sparhell.felles.Feillogg.logg(ctx, "Sky.hent", "Det som ligger i kontoen, kunne ikke leses")
        if (kode > 0 && kode != 401) FeilBanner.vis(ctx, "Kontoen", "HTTP $kode", "Loggen er lagret på telefonen, men ikke i kontoen ennå.", "Sky.push") { scope.launch { push(ctx) } }
    }

    /** Henter fra kontoen og slår sammen med telefonen. Har telefonen noe kontoen ikke har, sendes det opp. */
    /** Sann når første henting etter oppstart er ferdig (eller feilet). Før det vises ikke oppstartsskjermen (gk 21.12.2026). */
    val forsteHentingFerdig = MutableStateFlow(false)

    suspend fun hent(ctx: Context) {
        try { hentInn(ctx) } finally { forsteHentingFerdig.value = true }
    }

    private suspend fun hentInn(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        val t = Konto.token(ctx) ?: return
        val rad = laas.withLock { hentFraKonto(t) }
        if (!rad.ok || Konto.id(ctx) != id) return
        val fjern = rad.data
        if (fjern == null) { push(ctx); return }
        val etter = Lager.flettInn(ctx) { Flett.flett(it, fjern) }
        if (etter != fjern) push(ctx)
    }
}

/** Sender ulagrede endringer til kontoen så snart det er nett, også når appen er lukket. */
class SkySynk(ctx: Context, p: androidx.work.WorkerParameters) : androidx.work.CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        if (Konto.id(ctx) == null) return Result.success()
        Lager.last(ctx)
        return if (Sky.push(ctx)) Result.success() else Result.retry()
    }

    companion object {
        fun planlegg(ctx: Context) {
            val krav = androidx.work.Constraints.Builder().setRequiredNetworkType(androidx.work.NetworkType.CONNECTED).build()
            val jobb = androidx.work.OneTimeWorkRequestBuilder<SkySynk>()
                .setConstraints(krav)
                .setInitialDelay(5, java.util.concurrent.TimeUnit.SECONDS)
                .setBackoffCriteria(androidx.work.BackoffPolicy.EXPONENTIAL, 30, java.util.concurrent.TimeUnit.SECONDS)
                .build()
            androidx.work.WorkManager.getInstance(ctx.applicationContext)
                .enqueueUniqueWork("symptomer-synk", androidx.work.ExistingWorkPolicy.KEEP, jobb)
        }
    }
}
