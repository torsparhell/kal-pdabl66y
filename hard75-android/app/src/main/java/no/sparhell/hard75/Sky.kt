package no.sparhell.hard75

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import no.sparhell.felles.FeilBanner
import no.sparhell.felles.Konto
import no.sparhell.felles.http
import no.sparhell.felles.lesTid

// Nettkall, tidspunkt, Konto (innlogging) og Chat (Claude-meldingene) ligger i elisabeth-felles fra 21.12.2026
// (gk-elisabeth-23). Det 75 Hard trenger å si ved innlogging og utlogging, settes i settOppAppInfo() (MainActivity.kt).

/** Lagrer dagene i kontoen i skyen, og sender ønsker. Telefonen har en kopi, så appen virker uten nett. */
object Sky {
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    val status = MutableStateFlow("")
    private var ventende: Job? = null
    private val klokke = DateTimeFormatter.ofPattern("HH:mm")

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("synk", Context.MODE_PRIVATE)
    private fun ulagret(ctx: Context) = prefs(ctx).getBoolean("ulagret-${Konto.id(ctx)}", false)
    fun harUlagret(ctx: Context, id: String) = prefs(ctx).getBoolean("ulagret-$id", false)
    private fun settUlagret(ctx: Context, v: Boolean) = prefs(ctx).edit().putBoolean("ulagret-${Konto.id(ctx)}", v).apply()
    fun glem(ctx: Context, id: String?) { if (id != null) prefs(ctx).edit().remove("ulagret-$id").remove("sist-$id").remove("kontakt-$id").apply() }

    /** Dagen telefonen sist fikk lest kontoen. Null = aldri (ingen konto på nett ennå). */
    fun sistKontakt(ctx: Context): java.time.LocalDate? =
        Konto.id(ctx)?.let { prefs(ctx).getString("kontakt-$it", null) }?.let { runCatching { java.time.LocalDate.parse(it) }.getOrNull() }
    /** Sann når kontoen har vært hentet før (også av en eldre versjon, som ikke husket dagen). */
    fun harHentet(ctx: Context): Boolean = Konto.id(ctx)?.let { prefs(ctx).contains("sist-$it") } ?: false
    private fun settKontakt(ctx: Context, id: String) = prefs(ctx).edit().putString("kontakt-$id", Klokke.idag().toString()).apply()

    private fun lagretKl() = "Lagret i kontoen din kl. ${Instant.now().atZone(ZoneId.systemDefault()).format(klokke)}"

    /** Kalles etter hver endring: lagrer i skyen litt etter, så flere raske trykk blir én lagring. */
    fun planleggPush(ctx: Context) {
        if (Konto.id(ctx) == null) return
        settUlagret(ctx, true)
        SkySynk.planlegg(ctx)
        status.value = "Lagrer …"
        ventende?.cancel()
        // Bare ventetiden avbrytes, aldri en lagring som alt er på vei: den kunne ha kommet fram uten at telefonen fikk vite det (23.12.2026).
        ventende = scope.launch { delay(1500); scope.launch { push(ctx) } }
    }

    /** Siste versjon som både telefonen og kontoen var enige om (grunnlaget for sammenslåing mellom to telefoner). */
    private fun grunnFil(ctx: Context, id: String) = File(ctx.filesDir, "hard75-$id.grunnlag.json")
    private fun lesGrunn(ctx: Context, id: String): Data? =
        grunnFil(ctx, id).takeIf { it.exists() }?.let { f -> runCatching { Lager.fraJson(JSONObject(f.readText())) }.getOrNull() }
    private fun skrivGrunn(ctx: Context, id: String, d: Data) = runCatching { grunnFil(ctx, id).writeText(Lager.tilJson(d).toString()) }
    fun slettGrunn(ctx: Context, id: String) { grunnFil(ctx, id).delete(); sendtFil(ctx, id).delete() }

    /**
     * Det som sist ble sendt, lagret før sendingen (23.12.2026). Kom lagringen fram, men svaret ble borte, ser kontoen ut som om en annen telefon
     * har lagret. Da kom slettede ting tilbake, og en angret avkryssing ble gjort om. Er det vår egen lagring som ligger der, er den grunnlaget.
     */
    private fun sendtFil(ctx: Context, id: String) = File(ctx.filesDir, "hard75-$id.sendt.json")
    private fun skrivSendt(ctx: Context, id: String, tid: String, d: Data) = runCatching {
        sendtFil(ctx, id).writeText(JSONObject().put("tid", tid).put("data", Lager.tilJson(d)).toString())
    }
    private fun grunnFor(ctx: Context, id: String, serverTid: String?): Data? =
        runCatching {
            val o = JSONObject(sendtFil(ctx, id).readText()); val tid = lesTid(o.getString("tid"))
            if (tid != null && tid == lesTid(serverTid)) Lager.fraJson(o.getJSONObject("data")) else null
        }.getOrNull()?.also {
            // Lagringen kom fram likevel: gjør det som manglet da svaret ble borte.
            skrivGrunn(ctx, id, it); prefs(ctx).edit().putString("sist-$id", serverTid).apply()
        } ?: lesGrunn(ctx, id)

    /**
     * Lagrer i kontoen. Har en annen telefon lagret noe siden sist, slås endringene sammen først
     * (per vane, per rutine og per dag), så ingenting fra noen av telefonene går tapt.
     * Er det ikke nett, prøver WorkManager igjen av seg selv så snart det er nett.
     */
    private val pushLaas = kotlinx.coroutines.sync.Mutex()

    suspend fun push(ctx: Context): Boolean = pushLaas.withLock { pushInne(ctx) }

    private suspend fun pushInne(ctx: Context): Boolean {
        val id = Konto.id(ctx) ?: return false
        val t = Konto.token(ctx)
        if (t == null) { status.value = "Ikke lagret i kontoen ennå – venter på nett"; return false }
        // Kontoen leses alltid først, og lagringen gjelder bare hvis ingen har lagret siden (oppdatert er lik). Ellers hentes og
        // flettes det på nytt. Før kunne to telefoner (eller vannet fra 75 Hard) som lagret samtidig, skrive over hverandre (22.12.2026).
        repeat(4) {
            val s0 = http("GET", "/rest/v1/trening_data?select=data,oppdatert&app=eq.hard75", token = t)
            if (!s0.ok) { ikkeLagret(ctx, s0.kode); return false }
            if (Konto.id(ctx) != id) return false // logget ut imens
            settKontakt(ctx, id)
            var d = Lager.last(ctx)
            val rad = runCatching { JSONArray(s0.tekst).getJSONObject(0) }.getOrNull()
            val serverTid = rad?.optString("oppdatert")
            val ts = lesTid(serverTid); val ss = lesTid(prefs(ctx).getString("sist-$id", null))
            // Kan ikke det i kontoen leses (laget av en nyere versjon?), røres det ikke. Før krasjet appen her (23.12.2026).
            val lest = if (rad == null) null else runCatching { Lager.fraJson(rad.getJSONObject("data")) }.getOrNull() ?: run { no.sparhell.felles.Feillogg.logg(ctx, "Sky", "Det som ligger i kontoen, kunne ikke leses"); status.value = "Ikke lagret i kontoen ennå – venter på nett"; return false }
            // «Ulik», ikke «nyere»: går klokka på den andre telefonen sakte, ble endringene derfra oversett og skrevet over.
            if (rad != null && (ts == null || ts != ss)) {
                val fjern = lest ?: Data()
                // Uten felles grunnlag: slå sammen alt fra begge, ingenting regnes som slettet.
                val grunn = grunnFor(ctx, id, serverTid) ?: Data()
                // Flett mot det som ligger på telefonen akkurat nå, så et kryss satt mens kontoen ble lest, ikke går tapt.
                d = Lager.flettInn(ctx) { naa -> Flett.flett(grunn, naa, fjern) }
            }
            // Alltid nyere enn det som ligger i kontoen, også når denne telefonens klokke går sakte.
            val naa = maxOf(Instant.now(), ts?.plusMillis(1) ?: Instant.EPOCH).truncatedTo(java.time.temporal.ChronoUnit.MILLIS)
                .let { if (ts != null && !it.isAfter(ts)) it.plusMillis(1) else it }.toString()
            skrivSendt(ctx, id, naa, d)
            val s = if (rad == null) http("POST", "/rest/v1/trening_data?select=oppdatert", JSONObject().put("user_id", id).put("app", "hard75").put("data", Lager.tilJson(d)).put("oppdatert", naa).toString(), t, mapOf("Prefer" to "return=representation"))
            else http("PATCH", "/rest/v1/trening_data?user_id=eq.$id&app=eq.hard75&oppdatert=eq." + java.net.URLEncoder.encode(serverTid ?: "", "UTF-8") + "&select=oppdatert",
                JSONObject().put("data", no.sparhell.felles.Ukjent.behold(rad.getJSONObject("data"), Lager.tilJson(lest ?: Data()), Lager.tilJson(d))).put("oppdatert", naa).toString(), t, mapOf("Prefer" to "return=representation"))
            if (!s.ok && s.kode != 409) { ikkeLagret(ctx, s.kode); return false }
            if (s.ok && runCatching { JSONArray(s.tekst).length() > 0 }.getOrDefault(false)) {
                if (Konto.id(ctx) != id) return true
                // Er noe endret mens vi lagret, er det fortsatt ulagret (neste lagring er allerede planlagt).
                if (Lager.data.value === d) settUlagret(ctx, false)
                prefs(ctx).edit().putString("sist-$id", naa).apply()
                skrivGrunn(ctx, id, d); sendtFil(ctx, id).delete()
                status.value = lagretKl()
                return true
            }
        }
        status.value = "Ikke lagret i kontoen ennå – venter på nett"
        return false
    }

    /** Uten nett er alt som det skal. Svarer kontoen med en feil, vises banneret øverst og feilen lagres (gk 21.12.2026). */
    private fun ikkeLagret(ctx: Context, kode: Int) {
        status.value = "Ikke lagret i kontoen ennå – venter på nett"
        if (kode > 0 && kode != 401) FeilBanner.vis(ctx, "Kontoen", "HTTP $kode",
            "Dagen er lagret på telefonen, men ikke i kontoen ennå.", "Sky.push") { scope.launch { push(ctx) } }
    }

    /** Henter dagene fra kontoen. Ulagrede endringer på telefonen vinner og sendes opp. */
    suspend fun hent(ctx: Context) = pushLaas.withLock { hentInne(ctx) }

    private suspend fun hentInne(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        if (ulagret(ctx)) { pushInne(ctx); return }
        val foer = Lager.last(ctx)
        val t = Konto.token(ctx) ?: run { status.value = "Ikke koblet til – viser dagene som ligger på telefonen"; return }
        val s = http("GET", "/rest/v1/trening_data?select=data,oppdatert&app=eq.hard75", token = t)
        if (!s.ok) { status.value = "Ikke koblet til – viser dagene som ligger på telefonen"; return }
        if (Konto.id(ctx) != id) return // logget ut imens
        settKontakt(ctx, id)
        val rader = runCatching { JSONArray(s.tekst) }.getOrElse { JSONArray() }
        if (rader.length() == 0) {
            // Ny konto: send opp det som ligger på telefonen (også det som ble krysset av før innlogging).
            pushInne(ctx); return
        }
        val rad = rader.getJSONObject(0)
        val serverTid = rad.optString("oppdatert")
        val sist = prefs(ctx).getString("sist-$id", null)
        val ts = lesTid(serverTid); val ss = lesTid(sist)
        if (ss == null || ts == null || ts != ss) {
            val fra = runCatching { Lager.fraJson(rad.getJSONObject("data")) }.getOrNull() ?: run { no.sparhell.felles.Feillogg.logg(ctx, "Sky", "Det som ligger i kontoen, kunne ikke leses"); status.value = "Ikke koblet til – viser dagene som ligger på telefonen"; return }
            // Har hun krysset av noe mens kontoen ble lest, slås det sammen i stedet for å bli overskrevet.
            var endretImens = false
            Lager.flettInn(ctx) { naa ->
                if (naa === foer && !ulagret(ctx)) fra
                else { endretImens = true; Flett.flett(grunnFor(ctx, id, serverTid) ?: Data(), naa, fra) }
            }
            skrivGrunn(ctx, id, fra)
            prefs(ctx).edit().putString("sist-$id", ts?.toString() ?: serverTid).apply()
                        if (endretImens) { settUlagret(ctx, true); pushInne(ctx); return }
        }
        status.value = lagretKl()
    }
}


/** Sender ulagrede endringer til kontoen så snart det er nett, også når appen er lukket. */
class SkySynk(ctx: Context, p: androidx.work.WorkerParameters) : androidx.work.CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        if (Konto.id(ctx) == null) return Result.success()
        // Vann hun la inn uten nett, skal også fram til Vaner.
        val vann = VanerVann.sendVentende(ctx)
        return if (Sky.push(ctx) && vann) Result.success() else Result.retry()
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
                .enqueueUniqueWork("hard75-synk", androidx.work.ExistingWorkPolicy.KEEP, jobb)
        }
    }
}
