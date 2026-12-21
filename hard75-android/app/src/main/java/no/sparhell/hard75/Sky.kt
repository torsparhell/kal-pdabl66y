package no.sparhell.hard75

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
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** Supabase-prosjektet «gjoreliste». Nøkkelen er den offentlige publishable-nøkkelen; dataene beskyttes av radtilgang per bruker. */
private const val BASE = "https://oqdjxiokzjepznvhbvkn.supabase.co"
private const val NOKKEL = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"

private data class Svar(val kode: Int, val tekst: String) {
    val ok get() = kode in 200..299
    fun json(): JSONObject = runCatching { JSONObject(tekst) }.getOrElse { JSONObject() }
}

private suspend fun http(metode: String, sti: String, body: String? = null, token: String? = null, ekstra: Map<String, String> = emptyMap(), vent: Int = KORT_VENT): Svar =
    withContext(Dispatchers.IO) {
        runCatching {
            val c = URL(BASE + sti).openConnection() as HttpURLConnection
            c.requestMethod = metode
            c.connectTimeout = 15000; c.readTimeout = vent
            c.setRequestProperty("apikey", NOKKEL)
            c.setRequestProperty("Content-Type", "application/json")
            if (token != null) c.setRequestProperty("Authorization", "Bearer $token")
            ekstra.forEach { (k, v) -> c.setRequestProperty(k, v) }
            if (body != null) { c.doOutput = true; c.outputStream.use { it.write(body.toByteArray()) } }
            val kode = c.responseCode
            val tekst = (if (kode in 200..299) c.inputStream else c.errorStream)?.bufferedReader()?.use { it.readText() } ?: ""
            Svar(kode, tekst)
        }.getOrElse { Svar(-1, "") }
    }

/** Tidspunkt fra databasen («2026-12-12T10:00:00.123456+00:00») eller fra appen («…Z»). Null hvis det ikke kan leses. */
internal fun lesTid(s: String?): Instant? {
    if (s.isNullOrBlank() || s == "null") return null
    return runCatching { java.time.OffsetDateTime.parse(s).toInstant() }.recoverCatching { Instant.parse(s) }.getOrNull()
}

/** Nettkall som ikke er Claude: kort ventetid, så låsen og varselknappene ikke henger på dårlig nett. */
private const val KORT_VENT = 20000

private const val INGEN_NETT = "Får ikke kontakt. Sjekk at du er på nett, og prøv igjen."

data class Okt(val id: String, val epost: String)

/** Innlogging. Øktene (tokens) ligger i appens private innstillinger på telefonen. */
object Konto {
    val innlogget = MutableStateFlow<Okt?>(null)
    /** Sann når Claude har satt et midlertidig passord: hun må velge et nytt før hun kommer videre. */
    val maaByttePassord = MutableStateFlow(false)

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("konto", Context.MODE_PRIVATE)
    fun id(ctx: Context): String? = prefs(ctx).getString("id", null)

    fun init(ctx: Context) {
        val p = prefs(ctx)
        val id = p.getString("id", null); val epost = p.getString("epost", null)
        innlogget.value = if (id != null && epost != null) Okt(id, epost) else null
        maaByttePassord.value = p.getBoolean("bytt_passord", false)
    }

    private fun lagreOkt(ctx: Context, j: JSONObject) {
        val user = j.optJSONObject("user")
        val e = prefs(ctx).edit()
            .putString("access", j.getString("access_token"))
            .putString("refresh", j.getString("refresh_token"))
            .putLong("utloper", System.currentTimeMillis() + j.optLong("expires_in", 3600) * 1000)
        if (user != null) {
            e.putString("id", user.getString("id")).putString("epost", user.optString("email"))
            e.putBoolean("bytt_passord", user.optJSONObject("user_metadata")?.optBoolean("bytt_passord", false) ?: false)
        }
        e.commit()
    }

    /** Logger inn. Gir feilmelding, eller null når det gikk bra. */
    suspend fun loggInn(ctx: Context, epost: String, passord: String): String? {
        val s = http("POST", "/auth/v1/token?grant_type=password", JSONObject().put("email", epost.trim()).put("password", passord).toString())
        if (s.kode == -1) return INGEN_NETT
        if (!s.ok) {
            if (s.kode in 400..401) return "Feil e-post eller passord."
            no.sparhell.felles.Feillogg.logg(ctx, "Konto.loggInn", "Innlogging feilet (HTTP ${s.kode})")
            return "Kontoen svarte ikke (feil ${s.kode}). Prøv igjen om litt."
        }
        val gammel = id(ctx)
        lagreOkt(ctx, s.json())
        val ny = id(ctx)!!
        if (gammel != ny) Lager.nullstill()
        init(ctx)
        return null
    }

    suspend fun byttPassord(ctx: Context, nytt: String): String? {
        val t = token(ctx) ?: return INGEN_NETT
        val body = JSONObject().put("password", nytt).put("data", JSONObject().put("bytt_passord", false))
        val s = http("PUT", "/auth/v1/user", body.toString(), t)
        if (s.kode == -1) return INGEN_NETT
        if (s.ok) { prefs(ctx).edit().putBoolean("bytt_passord", false).apply(); maaByttePassord.value = false }
        return if (s.ok) null else s.json().optString("msg", "Kunne ikke bytte passordet.").let {
            if (it.contains("different", true)) "Det nye passordet må være forskjellig fra det gamle." else "Kunne ikke bytte passordet."
        }
    }

    /** Gyldig tilgangsnøkkel, fornyet ved behov. Null hvis det ikke går (uten nett eller utlogget). */
    /** Bare én fornyelse om gangen: samme refresh-token brukt to ganger gir 400 og tvungen utlogging (gk 21.12.2026). */
    private val fornyLaas = kotlinx.coroutines.sync.Mutex()

    suspend fun token(ctx: Context): String? = fornyLaas.withLock { tokenInne(ctx) }

    private suspend fun tokenInne(ctx: Context): String? {
        val p = prefs(ctx)
        val access = p.getString("access", null) ?: return null
        if (p.getLong("utloper", 0) - System.currentTimeMillis() > 60_000) return access
        val refresh = p.getString("refresh", null) ?: return null
        val s = http("POST", "/auth/v1/token?grant_type=refresh_token", JSONObject().put("refresh_token", refresh).toString())
        if (s.ok) { lagreOkt(ctx, s.json()); return p.getString("access", null) }
        if (s.kode in 400..401) no.sparhell.felles.Feillogg.logg(ctx, "Konto.token", "Innloggingen kunne ikke fornyes (HTTP ${s.kode})")
        // 400/401: økta er ugyldig (f.eks. passordet er byttet på en annen telefon). Logg ut.
        // Ulagrede endringer blir liggende på telefonen og sendes opp når hun logger inn igjen.
        if (s.kode in 400..401) withContext(Dispatchers.Main) { loggUt(ctx, tvunget = true) }
        return null
    }

    /**
     * Logger ut og fjerner dagene fra telefonen. De ligger trygt i kontoen.
     * [tvunget]: økta ble ugyldig uten at hun ba om det. Har hun endringer som ikke er lagret i kontoen,
     * blir de liggende på telefonen og slås sammen med kontoen når hun logger inn igjen.
     */
    fun loggUt(ctx: Context, tvunget: Boolean = false) {
        val id = id(ctx)
        val behold = tvunget && id != null && Sky.harUlagret(ctx, id)
        SvarSjekk.stopp(ctx)
        Sky.meldinger.value = emptyList()
        val token = prefs(ctx).getString("access", null)
        if (token != null) Sky.scope.launch { http("POST", "/auth/v1/logout", "{}", token) }
        prefs(ctx).edit().clear().commit()
        if (!behold) {
            Sky.glem(ctx, id)
            if (id != null) { File(ctx.filesDir, "hard75-$id.json").delete(); Sky.slettGrunn(ctx, id) }
        }
        Lager.nullstill()
        innlogget.value = null
    }
}

data class Melding(
    val id: String, val rolle: String, val tekst: String, val harBilde: Boolean,
    val status: String, val lest: Boolean, val opprettet: Instant,
    /** «oppdater»: vis knappen «Hent oppdateringen» under meldingen (03.12.2026). */
    val knapp: String? = null,
) { val fraClaude get() = rolle == "claude" }

/** Et ulest svar fra Claude. [varsel] er teksten varselet skal ha (valgfri), [knapp] «oppdater» for ny versjon. */
data class Ulest(val id: String, val knapp: String?, val varsel: String?)

/** Lagrer dagene i kontoen i skyen, og sender ønsker. Telefonen har en kopi, så appen virker uten nett. */
object Sky {
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    val status = MutableStateFlow("")
    val meldinger = MutableStateFlow<List<Melding>>(emptyList())
    /** Skjermbilder hun har sendt fra denne telefonen, så de kan vises i chatten uten å lastes ned igjen. */
    val lokaleBilder = mutableMapOf<String, android.graphics.Bitmap>()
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
        ventende = scope.launch { delay(1500); push(ctx) }
    }

    /** For varselknappene: lagre med en gang, og hold mottakeren i live til det er gjort. */
    fun pushNaa(ctx: Context, p: BroadcastReceiver.PendingResult) {
        ventende?.cancel()
        scope.launch { try { push(ctx) } finally { p.finish() } }
    }

    /** Siste versjon som både telefonen og kontoen var enige om (grunnlaget for sammenslåing mellom to telefoner). */
    private fun grunnFil(ctx: Context, id: String) = File(ctx.filesDir, "hard75-$id.grunnlag.json")
    private fun lesGrunn(ctx: Context, id: String): Data? =
        grunnFil(ctx, id).takeIf { it.exists() }?.let { f -> runCatching { Lager.fraJson(JSONObject(f.readText())) }.getOrNull() }
    private fun skrivGrunn(ctx: Context, id: String, d: Data) = runCatching { grunnFil(ctx, id).writeText(Lager.tilJson(d).toString()) }
    fun slettGrunn(ctx: Context, id: String) { grunnFil(ctx, id).delete() }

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
        var d = Lager.data.value ?: Lager.last(ctx)
        val sist = prefs(ctx).getString("sist-$id", null)
        // Alltid sjekk kontoen først – også før første henting (ny telefon, første innlogging uten nett).
        // Før 21.12.2026 ble telefonens (nesten tomme) data sendt rett opp og erstattet historikken (gk 21.12.2026).
        run {
            val s0 = http("GET", "/rest/v1/trening_data?select=data,oppdatert&app=eq.hard75", token = t)
            if (!s0.ok) { ikkeLagret(ctx, s0.kode); return false }
            val rad = runCatching { JSONArray(s0.tekst).getJSONObject(0) }.getOrNull()
            val serverTid = rad?.optString("oppdatert")
            val ts = lesTid(serverTid); val ss = lesTid(sist)
            if (rad != null && ts != null && (ss == null || ts.isAfter(ss))) {
                val fjern = Lager.fraJson(rad.getJSONObject("data"))
                // Uten felles grunnlag (første gang): slå sammen alt fra begge, ingenting regnes som slettet.
                val grunn = lesGrunn(ctx, id) ?: Data()
                // Flett mot det som ligger på telefonen akkurat nå, så et kryss satt mens kontoen ble lest, ikke går tapt.
                d = Lager.flettInn(ctx) { naa -> Flett.flett(grunn, naa, fjern) }
                            }
        }
        val naa = Instant.now().truncatedTo(java.time.temporal.ChronoUnit.MILLIS).toString()
        val body = JSONObject().put("user_id", id).put("app", "hard75").put("data", Lager.tilJson(d)).put("oppdatert", naa).toString()
        val s = http("POST", "/rest/v1/trening_data?on_conflict=user_id,app", body, t, mapOf("Prefer" to "resolution=merge-duplicates,return=minimal"))
        return if (s.ok) {
            // Er noe endret mens vi lagret, er det fortsatt ulagret (neste lagring er allerede planlagt).
            if (Lager.data.value === d) settUlagret(ctx, false)
            prefs(ctx).edit().putString("sist-$id", naa).apply()
            skrivGrunn(ctx, id, d)
            status.value = lagretKl()
            true
        } else { ikkeLagret(ctx, s.kode); false }
    }

    /** Uten nett er alt som det skal. Svarer kontoen med en feil, vises banneret øverst og feilen lagres (gk 21.12.2026). */
    private fun ikkeLagret(ctx: Context, kode: Int) {
        status.value = "Ikke lagret i kontoen ennå – venter på nett"
        if (kode > 0 && kode != 401) no.sparhell.felles.FeilBanner.vis(ctx, "Kontoen", "HTTP $kode",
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
        val rader = runCatching { JSONArray(s.tekst) }.getOrElse { JSONArray() }
        if (rader.length() == 0) {
            // Ny konto: send opp det som ligger på telefonen (også det som ble krysset av før innlogging).
            pushInne(ctx); return
        }
        val rad = rader.getJSONObject(0)
        val serverTid = rad.optString("oppdatert")
        val sist = prefs(ctx).getString("sist-$id", null)
        val ts = lesTid(serverTid); val ss = lesTid(sist)
        if (ss == null || ts == null || ts.isAfter(ss)) {
            val fra = Lager.fraJson(rad.getJSONObject("data"))
            // Har hun krysset av noe mens kontoen ble lest, slås det sammen i stedet for å bli overskrevet.
            var endretImens = false
            Lager.flettInn(ctx) { naa ->
                if (naa === foer && !ulagret(ctx)) fra
                else { endretImens = true; Flett.flett(lesGrunn(ctx, id) ?: fra, naa, fra) }
            }
            skrivGrunn(ctx, id, fra)
            prefs(ctx).edit().putString("sist-$id", ts?.toString() ?: serverTid).apply()
                        if (endretImens) { settUlagret(ctx, true); pushInne(ctx); return }
        }
        status.value = lagretKl()
    }

    /** [id] lages av skjermen og brukes på nytt ved nytt forsøk, så en melding aldri lagres to ganger (gk 21.12.2026). */
    suspend fun sendMelding(ctx: Context, tekst: String, bilde: android.graphics.Bitmap?, b64: String?, skjerm: String,
                            id: String = java.util.UUID.randomUUID().toString()): Boolean {
        val t = Konto.token(ctx) ?: return false
        val versjon = runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).let { "${it.versionName} (${androidx.core.content.pm.PackageInfoCompat.getLongVersionCode(it)})" } }.getOrDefault("")
        val body = JSONObject().put("id", id).put("app", "hard75").put("rolle", "bruker").put("tekst", tekst).put("skjerm", skjerm).put("versjon", versjon)
        if (b64 != null) body.put("bilde", b64)
        val s = http("POST", "/rest/v1/trening_meldinger", body.toString(), t, mapOf("Prefer" to "return=minimal,resolution=ignore-duplicates"), vent = 60000)
        if (!s.ok) { no.sparhell.felles.Feillogg.logg(ctx, "Sky.sendMelding", "Meldingen ble ikke sendt (HTTP ${s.kode})"); return false }
        // Bare en liten miniatyr huskes (ikke hele skjermen, ca. 10 MB hver).
        if (bilde != null) lokaleBilder[id] = if (bilde.width > 180) android.graphics.Bitmap.createScaledBitmap(bilde, 180, (bilde.height * 180f / bilde.width).toInt(), true) else bilde
        hentMeldinger(ctx)
        return true
    }

    suspend fun hentMeldinger(ctx: Context) {
        val t = Konto.token(ctx) ?: return
        val s = http("GET", "/rest/v1/trening_meldinger?select=id,rolle,tekst,status,lest,opprettet,har_bilde,knapp&app=eq.hard75&order=opprettet.desc&limit=200", token = t)
        if (!s.ok) return
        val a = runCatching { JSONArray(s.tekst) }.getOrElse { return }
        meldinger.value = (0 until a.length()).map { i ->
            val o = a.getJSONObject(i)
            Melding(
                o.getString("id"), o.optString("rolle"), o.optString("tekst"), o.optBoolean("har_bilde"),
                o.optString("status"), o.optBoolean("lest"),
                runCatching { java.time.OffsetDateTime.parse(o.optString("opprettet")).toInstant() }.getOrDefault(Instant.now()),
                o.optString("knapp").takeIf { it.isNotBlank() && it != "null" },
            )
        }.reversed()
    }

    /** Ber Claude svare med en gang (Edge-funksjonen trening-claude). Gir sann når et svar ble lagret. */
    suspend fun liveSvar(ctx: Context): Boolean {
        val t = Konto.token(ctx) ?: return false
        val s = withContext(Dispatchers.IO) { http("POST", "/functions/v1/trening-claude", "{\"app\":\"hard75\"}", t, vent = 90000) }
        if (s.ok) hentMeldinger(ctx)
        return s.ok
    }

    /** Antall svar fra Claude hun ikke har sett (brukes av bakgrunnssjekken). */
    /** Uleste svar fra Claude (nyeste først), med knapp og varseltekst, for bakgrunnssjekken. */
    suspend fun uleste(ctx: Context): List<Ulest>? {
        val t = Konto.token(ctx) ?: return null
        val s = http("GET", "/rest/v1/trening_meldinger?select=id,knapp,varsel,opprettet&app=eq.hard75&rolle=eq.claude&lest=eq.false&order=opprettet.desc", token = t)
        if (!s.ok) return null
        val a = runCatching { JSONArray(s.tekst) }.getOrElse { return null }
        return (0 until a.length()).map { i ->
            val o = a.getJSONObject(i)
            Ulest(o.getString("id"), o.optString("knapp").takeIf { it.isNotBlank() && it != "null" },
                o.optString("varsel").takeIf { it.isNotBlank() && it != "null" })
        }
    }

    suspend fun markerLest(ctx: Context) {
        if (meldinger.value.none { it.fraClaude && !it.lest }) return
        val t = Konto.token(ctx) ?: return
        http("POST", "/rest/v1/rpc/trening_marker_lest", "{\"p_app\":\"hard75\"}", t)
        meldinger.value = meldinger.value.map { if (it.fraClaude) it.copy(lest = true) else it }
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
                .enqueueUniqueWork("hard75-synk", androidx.work.ExistingWorkPolicy.KEEP, jobb)
        }
    }
}

/** For Vaner-vannet (VanerVann.kt): nettkall med brukerens nøkkel. Gir (kode, tekst), kode -1 uten nett. */
internal suspend fun nettKall(ctx: Context, metode: String, sti: String, body: String? = null, ekstra: Map<String, String> = emptyMap()): Pair<Int, String>? {
    val t = Konto.token(ctx) ?: return null
    val s = http(metode, sti, body, t, ekstra)
    return s.kode to s.tekst
}

internal const val SUPABASE_URL = BASE
internal const val SUPABASE_NOKKEL = NOKKEL
