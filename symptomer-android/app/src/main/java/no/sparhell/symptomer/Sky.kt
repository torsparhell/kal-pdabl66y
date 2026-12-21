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
        ventende = scope.launch { delay(1500); push(ctx) }
    }

    private suspend fun hentFraKonto(t: String): Pair<Boolean, Data?> {
        val s = http("GET", "/rest/v1/trening_data?select=data,oppdatert&app=eq.symptomer", token = t)
        if (!s.ok) return false to null
        val rad = runCatching { JSONArray(s.tekst).getJSONObject(0) }.getOrNull() ?: return true to null
        return true to runCatching { Json.fraJson(rad.getJSONObject("data")) }.getOrNull()
    }

    /** Slår sammen med kontoen og lagrer der. Uten nett prøver WorkManager igjen av seg selv. */
    suspend fun push(ctx: Context): Boolean = laas.withLock {
        val id = Konto.id(ctx) ?: return@withLock false
        val t = Konto.token(ctx) ?: run { status.value = "Venter på nett"; return@withLock false }
        val (ok, fjern) = hentFraKonto(t)
        if (!ok) { status.value = "Venter på nett"; return@withLock false }
        val d = if (fjern != null) Lager.flettInn(ctx) { Flett.flett(it, fjern) } else Lager.last(ctx)
        val body = JSONObject().put("user_id", id).put("app", "symptomer").put("data", Json.tilJson(d))
            .put("oppdatert", Instant.now().toString()).toString()
        val s = http("POST", "/rest/v1/trening_data?on_conflict=user_id,app", body, t, mapOf("Prefer" to "resolution=merge-duplicates,return=minimal"))
        if (s.ok && Lager.data.value === d) settUlagret(ctx, false)
        status.value = if (s.ok) "Lagret i kontoen" else "Venter på nett"
        s.ok
    }

    /** Henter fra kontoen og slår sammen med telefonen. Har telefonen noe kontoen ikke har, sendes det opp. */
    suspend fun hent(ctx: Context) {
        val t = Konto.token(ctx) ?: return
        val (ok, fjern) = laas.withLock { hentFraKonto(t) }
        if (!ok) return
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
