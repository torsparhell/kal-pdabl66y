package no.sparhell.vaner

import no.sparhell.felles.*
import android.content.BroadcastReceiver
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

/** Lagrer vanene i kontoen i skyen. Innlogging og Claude-chatten ligger i elisabeth-felles. Telefonen har en kopi, så appen virker uten nett. */
object Sky {
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    val status = MutableStateFlow("")
    private var ventende: Job? = null
    private val klokke = DateTimeFormatter.ofPattern("HH:mm")

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("synk", Context.MODE_PRIVATE)
    private fun ulagret(ctx: Context) = prefs(ctx).getBoolean("ulagret-${Konto.id(ctx)}", false)
    fun harUlagret(ctx: Context, id: String) = prefs(ctx).getBoolean("ulagret-$id", false)
    private fun settUlagret(ctx: Context, v: Boolean) = prefs(ctx).edit().putBoolean("ulagret-${Konto.id(ctx)}", v).apply()
    fun glem(ctx: Context, id: String?) { if (id != null) prefs(ctx).edit().remove("ulagret-$id").remove("sist-$id").apply() }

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

    /** For varselknappene: lagre med en gang, og hold mottakeren i live til det er gjort. */
    fun pushNaa(ctx: Context, p: BroadcastReceiver.PendingResult) {
        ventende?.cancel()
        scope.launch { try { push(ctx) } finally { p.finish() } }
    }

    /** Siste versjon som både telefonen og kontoen var enige om (grunnlaget for sammenslåing mellom to telefoner). */
    private fun grunnFil(ctx: Context, id: String) = File(ctx.filesDir, "vaner-$id.grunnlag.json")
    private fun lesGrunn(ctx: Context, id: String): Data? =
        grunnFil(ctx, id).takeIf { it.exists() }?.let { f -> runCatching { Lager.fraJson(JSONObject(f.readText())) }.getOrNull() }
    private fun skrivGrunn(ctx: Context, id: String, d: Data) = runCatching { grunnFil(ctx, id).writeText(Lager.tilJson(d).toString()) }
    fun slettGrunn(ctx: Context, id: String) { grunnFil(ctx, id).delete(); sendtFil(ctx, id).delete() }

    /**
     * Det som sist ble sendt, lagret før sendingen (23.12.2026). Kom lagringen fram, men svaret ble borte, ser kontoen ut som om en annen telefon
     * har lagret. Da kom slettede ting tilbake, og en angret avkryssing ble gjort om. Er det vår egen lagring som ligger der, er den grunnlaget.
     */
    private fun sendtFil(ctx: Context, id: String) = File(ctx.filesDir, "vaner-$id.sendt.json")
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
            val s0 = http("GET", "/rest/v1/vaner_data?select=data,oppdatert", token = t)
            if (!s0.ok) { status.value = "Ikke lagret i kontoen ennå – venter på nett"; return false }
            if (Konto.id(ctx) != id) return false // logget ut imens
            var d = Lager.last(ctx)
            val rad = runCatching { JSONArray(s0.tekst).getJSONObject(0) }.getOrNull()
            val serverTid = rad?.optString("oppdatert")
            val ts = lesTid(serverTid); val ss = lesTid(prefs(ctx).getString("sist-$id", null))
            // Kan ikke det i kontoen leses (laget av en nyere versjon?), røres det ikke. Før krasjet appen her (23.12.2026).
            val lest = if (rad == null) null else runCatching { Lager.fraJson(rad.getJSONObject("data")) }.getOrNull() ?: run { status.value = "Ikke lagret i kontoen ennå – venter på nett"; return false }
            // «Ulik», ikke «nyere»: går klokka på den andre telefonen sakte, ble endringene derfra oversett og skrevet over.
            if (rad != null && (ts == null || ts != ss)) {
                val fjern = lest ?: Data()
                // Uten felles grunnlag: slå sammen alt fra begge, ingenting regnes som slettet.
                val grunn = grunnFor(ctx, id, serverTid) ?: Data()
                // Flett mot det som ligger på telefonen akkurat nå, så et kryss satt mens kontoen ble lest, ikke går tapt.
                d = Lager.flettInn(ctx) { naa -> Flett.flett(grunn, naa, fjern) }
                withContext(Dispatchers.Main) { Paminnelser.planleggAlle(ctx) }
            }
            // Alltid nyere enn det som ligger i kontoen, også når denne telefonens klokke går sakte.
            val naa = maxOf(Instant.now(), ts?.plusMillis(1) ?: Instant.EPOCH).truncatedTo(java.time.temporal.ChronoUnit.MILLIS)
                .let { if (ts != null && !it.isAfter(ts)) it.plusMillis(1) else it }.toString()
            skrivSendt(ctx, id, naa, d)
            val s = if (rad == null) http("POST", "/rest/v1/vaner_data?select=oppdatert", JSONObject().put("user_id", id).put("data", Lager.tilJson(d)).put("oppdatert", naa).toString(), t, mapOf("Prefer" to "return=representation"))
            else http("PATCH", "/rest/v1/vaner_data?user_id=eq.$id&oppdatert=eq." + java.net.URLEncoder.encode(serverTid ?: "", "UTF-8") + "&select=oppdatert",
                JSONObject().put("data", Ukjent.behold(rad.getJSONObject("data"), Lager.tilJson(lest ?: Data()), Lager.tilJson(d))).put("oppdatert", naa).toString(), t, mapOf("Prefer" to "return=representation"))
            if (!s.ok && s.kode != 409) { status.value = "Ikke lagret i kontoen ennå – venter på nett"; return false }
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

    /** Henter vanene fra kontoen. Ulagrede endringer på telefonen vinner og sendes opp. */
    suspend fun hent(ctx: Context) = pushLaas.withLock { hentInne(ctx) }

    /**
     * Sann når kontoen er lagret av noen andre siden denne telefonen sist hentet eller lagret ([sist]) – også når klokka deres går sakte.
     * Begge er tidspunkt som tekst; kan ikke kontoens tid leses, er svaret nei.
     */
    internal fun erNyere(server: String?, sist: String?): Boolean {
        val ts = lesTid(server) ?: return false
        val ss = lesTid(sist) ?: return true
        return ts != ss
    }

    /**
     * Lett sjekk mens appen er åpen (14.12.2026): har kontoen blitt endret et annet sted (den andre telefonen, eller
     * vann som 75 Hard har lagt inn), hentes og flettes det med en gang via [hent]. Leser bare tidspunktet.
     * Hopper over når en lagring pågår eller noe på telefonen venter på å bli lagret (da fletter lagringen selv).
     */
    suspend fun sjekkEndringer(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        if (pushLaas.isLocked || ulagret(ctx)) return
        val t = Konto.token(ctx) ?: return
        val s = http("GET", "/rest/v1/vaner_data?select=oppdatert", token = t)
        if (!s.ok) return
        val server = runCatching { JSONArray(s.tekst).getJSONObject(0).optString("oppdatert") }.getOrNull() ?: return
        if (erNyere(server, prefs(ctx).getString("sist-$id", null))) hent(ctx)
    }

    private suspend fun hentInne(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        if (ulagret(ctx)) { pushInne(ctx); return }
        val foer = Lager.last(ctx)
        val t = Konto.token(ctx) ?: run { status.value = "Ikke koblet til – viser vanene som ligger på telefonen"; return }
        val s = http("GET", "/rest/v1/vaner_data?select=data,oppdatert", token = t)
        if (!s.ok) { status.value = "Ikke koblet til – viser vanene som ligger på telefonen"; return }
        if (Konto.id(ctx) != id) return // logget ut imens
        val rader = runCatching { JSONArray(s.tekst) }.getOrElse { JSONArray() }
        if (rader.length() == 0) {
            // Ny konto: send opp det som ligger på telefonen (også vaner laget før kontoen fantes).
            pushInne(ctx); return
        }
        val rad = rader.getJSONObject(0)
        val serverTid = rad.optString("oppdatert")
        val sist = prefs(ctx).getString("sist-$id", null)
        val ts = lesTid(serverTid); val ss = lesTid(sist)
        if (ss == null || ts == null || ts != ss) {
            val fra = runCatching { Lager.fraJson(rad.getJSONObject("data")) }.getOrNull() ?: run { status.value = "Ikke koblet til – viser vanene som ligger på telefonen"; return }
            // Har hun krysset av noe mens kontoen ble lest, slås det sammen i stedet for å bli overskrevet.
            var endretImens = false
            Lager.flettInn(ctx) { naa ->
                if (naa === foer && !ulagret(ctx)) fra
                else { endretImens = true; Flett.flett(grunnFor(ctx, id, serverTid) ?: Data(), naa, fra) }
            }
            skrivGrunn(ctx, id, fra)
            prefs(ctx).edit().putString("sist-$id", ts?.toString() ?: serverTid).apply()
            withContext(Dispatchers.Main) { Paminnelser.planleggAlle(ctx) }
            if (endretImens) { settUlagret(ctx, true); pushInne(ctx); return }
        }
        status.value = lagretKl()
    }
}

/** Slår sammen to versjoner av vanene (denne telefonen og kontoen) mot sist felles versjon. */
object Flett {
    private fun nyere(a: String?, b: String?): Boolean {
        if (a == null) return false
        if (b == null) return true
        val x = lesTid(a); val y = lesTid(b)
        return if (x != null && y != null) x.isAfter(y) else a > b
    }

    /** Begge har endret: den nyeste endringen vinner (lik tid eller ukjent: denne telefonen). */
    private fun <T> velg(grunn: T?, lokal: T?, fjern: T?, tl: String?, tf: String?): T? = when {
        lokal == fjern -> lokal
        lokal == grunn -> fjern          // bare kontoen (den andre telefonen) har endret
        fjern == grunn -> lokal          // bare denne telefonen har endret
        nyere(tf, tl) -> fjern
        else -> lokal
    }

    private fun <T> perId(grunn: List<T>, lokal: List<T>, fjern: List<T>, pre: String, tl: Map<String, String>, tf: Map<String, String>, id: (T) -> String): List<T> {
        val g = grunn.associateBy(id); val l = lokal.associateBy(id); val f = fjern.associateBy(id)
        val rekkefolge = (lokal.map(id) + fjern.map(id) + grunn.map(id)).distinct()
        return rekkefolge.mapNotNull { k -> velg(g[k], l[k], f[k], tl["$pre:$k"], tf["$pre:$k"]) }
    }

    fun flett(grunn: Data, lokal: Data, fjern: Data): Data {
        val tl = lokal.tider; val tf = fjern.tider
        val vaner = perId(grunn.vaner, lokal.vaner, fjern.vaner, "v", tl, tf) { it.id }
        val ider = vaner.map { it.id }.toSet()
        val rutiner = perId(grunn.rutiner, lokal.rutiner, fjern.rutiner, "r", tl, tf) { it.id }
            .map { r -> r.copy(vaner = r.vaner.filter { it in ider }) }
        val logg = mutableMapOf<String, Map<java.time.LocalDate, Int>>()
        for (vid in ider) {
            val g = grunn.logg[vid] ?: emptyMap(); val l = lokal.logg[vid] ?: emptyMap(); val f = fjern.logg[vid] ?: emptyMap()
            val dager = mutableMapOf<java.time.LocalDate, Int>()
            for (dato in (l.keys + f.keys + g.keys)) velg(g[dato], l[dato], f[dato], tl["l:$vid:$dato"], tf["l:$vid:$dato"])?.let { dager[dato] = it }
            if (dager.isNotEmpty()) logg[vid] = dager
        }
        val oppgaver = perId(grunn.oppgaver, lokal.oppgaver, fjern.oppgaver, "o", tl, tf) { it.id }
        val plassering = mutableMapOf<String, Blokk>()
        for (k in (lokal.plassering.keys + fjern.plassering.keys + grunn.plassering.keys)) {
            velg(grunn.plassering[k], lokal.plassering[k], fjern.plassering[k], tl["p:$k"], tf["p:$k"])?.let { plassering[k] = it }
        }
        val poeng = mutableMapOf<String, Poeng>()
        for (k in (lokal.poeng.keys + fjern.poeng.keys + grunn.poeng.keys)) {
            velg(grunn.poeng[k], lokal.poeng[k], fjern.poeng[k], tl["q:$k"], tf["q:$k"])?.let { poeng[k] = it }
        }
        val belonninger = perId(grunn.belonninger, lokal.belonninger, fjern.belonninger, "g", tl, tf) { it.id }
        val brukt = perId(grunn.brukt, lokal.brukt, fjern.brukt, "b", tl, tf) { it.id }
        val maal = perId(grunn.maal, lokal.maal, fjern.maal, "n", tl, tf) { it.id }
        val maalDag = mutableMapOf<String, Int>()
        for (k in (lokal.maalDag.keys + fjern.maalDag.keys + grunn.maalDag.keys)) {
            velg(grunn.maalDag[k], lokal.maalDag[k], fjern.maalDag[k], tl["m:$k"], tf["m:$k"])?.let { maalDag[k] = it }
        }
        val tider = (tl.keys + tf.keys).associateWith { k -> listOfNotNull(tl[k], tf[k]).maxWithOrNull { x, y -> if (nyere(x, y)) 1 else if (nyere(y, x)) -1 else 0 }!! }
        return Data(vaner = vaner, logg = logg, rutiner = rutiner, tider = tider, oppgaver = oppgaver, plassering = plassering, poeng = poeng, belonninger = belonninger, brukt = brukt, maal = maal, maalDag = maalDag.filterKeys { k -> k.substringAfter(':') in maal.map { it.id }.toSet() })
    }
}

/** Sender ulagrede endringer til kontoen så snart det er nett, også når appen er lukket. */
class SkySynk(ctx: Context, p: androidx.work.WorkerParameters) : androidx.work.CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        if (Konto.id(ctx) == null) return Result.success()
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
                .enqueueUniqueWork("vaner-synk", androidx.work.ExistingWorkPolicy.KEEP, jobb)
        }
    }
}
