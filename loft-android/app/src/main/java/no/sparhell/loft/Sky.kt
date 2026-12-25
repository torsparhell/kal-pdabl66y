package no.sparhell.loft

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

/** Hvilken app i de felles tabellene trening_data og trening_meldinger. */
const val APP = "loft"

/** Adressen til illustrasjonen av en øvelse (offentlig SVG i Supabase Storage). */
fun illustrasjonUrl(navn: String, versjon: Int = 0): String =
    "$BASE_URL/storage/v1/object/public/trening/loft/ovelser/${slug(navn)}.svg" + if (versjon > 0) "?v=$versjon" else ""

/** Supabase-prosjektet «gjoreliste». Nøkkelen er den offentlige publishable-nøkkelen; dataene beskyttes av radtilgang per bruker. */
private const val BASE = "https://oqdjxiokzjepznvhbvkn.supabase.co"
const val BASE_URL = BASE
private const val NOKKEL = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"

internal data class Svar(val kode: Int, val tekst: String) {
    val ok get() = kode in 200..299
    fun json(): JSONObject = runCatching { JSONObject(tekst) }.getOrElse { JSONObject() }
}

/** Sann bare i testene (Robolectric), aldri på en telefon. Da sendes ingenting til nettet: testene la falske feil i app_feil (22.12.2026). */
internal val iTest: Boolean = android.os.Build.FINGERPRINT == "robolectric"

/** Bare for testene: svarer i stedet for nettet (metode, sti, body) → (kode, tekst). Null = vanlig nettkall. */
@Volatile internal var nettForTest: ((String, String, String?) -> Pair<Int, String>)? = null

internal suspend fun http(metode: String, sti: String, body: String? = null, token: String? = null, ekstra: Map<String, String> = emptyMap(), vent: Int = KORT_VENT): Svar =
    withContext(Dispatchers.IO) {
        nettForTest?.let { f -> val (k, t) = f(metode, sti, body); return@withContext Svar(k, t) }
        if (iTest) return@withContext Svar(0, "")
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

/** Den innloggede kontoen (ikke det samme som en treningsøkt, [Okt]). */
data class Innlogget(val id: String, val epost: String)

/** Innlogging. Øktene (tokens) ligger i appens private innstillinger på telefonen. */
object Konto {
    val innlogget = MutableStateFlow<Innlogget?>(null)
    /** Sann når Claude har satt et midlertidig passord: hun må velge et nytt før hun kommer videre. */
    val maaByttePassord = MutableStateFlow(false)
    /** Sann når kontoen ikke godtok innloggingen lenger, uten at hun logget ut selv. Innloggingen sier det da. */
    val tvungetUt = MutableStateFlow(false)

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("konto", Context.MODE_PRIVATE)
    fun id(ctx: Context): String? = prefs(ctx).getString("id", null)

    fun init(ctx: Context) {
        val p = prefs(ctx)
        val id = p.getString("id", null); val epost = p.getString("epost", null)
        innlogget.value = if (id != null && epost != null) Innlogget(id, epost) else null
        maaByttePassord.value = p.getBoolean("bytt_passord", false)
        tvungetUt.value = id == null && p.getBoolean("tvunget_ut", false)
    }

    private fun lagreOkt(ctx: Context, j: JSONObject) {
        val user = j.optJSONObject("user")
        val e = prefs(ctx).edit()
            .putString("access", j.getString("access_token")).remove("tvunget_ut")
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
        // Logget hun ut mens nøkkelen ble fornyet, skal svaret ikke logge henne inn igjen (22.12.2026).
        if (p.getString("refresh", null) != refresh) return null
        if (s.ok) { lagreOkt(ctx, s.json()); return p.getString("access", null) }
        if (s.kode in 400..401) no.sparhell.felles.Feillogg.logg(ctx, "Konto.token", "Innloggingen kunne ikke fornyes (HTTP ${s.kode})")
        // 400/401: økta er ugyldig (f.eks. passordet er byttet på en annen telefon). Logg ut.
        // Ulagrede endringer blir liggende på telefonen og sendes opp når hun logger inn igjen.
        if (s.kode in 400..401) withContext(Dispatchers.Main) { loggUt(ctx, tvunget = true) }
        return null
    }

    /**
     * Logger ut og fjerner vanene fra telefonen. De ligger trygt i kontoen.
     * [tvunget]: økta ble ugyldig uten at hun ba om det. Har hun endringer som ikke er lagret i kontoen,
     * blir de liggende på telefonen og slås sammen med kontoen når hun logger inn igjen.
     */
    fun loggUt(ctx: Context, tvunget: Boolean = false) {
        val id = id(ctx)
        val behold = tvunget && id != null && Sky.harUlagret(ctx, id)
        SvarSjekk.stopp(ctx)
        Sky.meldinger.value = emptyList()
        if (tvunget) no.sparhell.felles.ChatUtkast.last(ctx, null) else no.sparhell.felles.ChatUtkast.slett(ctx, id)
        val token = prefs(ctx).getString("access", null)
        if (token != null) Sky.scope.launch { http("POST", "/auth/v1/logout?scope=local", "{}", token) } // bare denne appen: uten det ble alle appene og begge telefonene logget ut
        prefs(ctx).edit().clear().putBoolean("tvunget_ut", tvunget).commit()
        tvungetUt.value = tvunget
        if (!behold) {
            Sky.glem(ctx, id)
            if (id != null) { listOf("", ".bad", ".tmp").forEach { File(ctx.filesDir, "loft-$id.json$it").delete() }; Sky.slettGrunn(ctx, id) }
            ctx.getSharedPreferences("okt-kladd", Context.MODE_PRIVATE).edit().clear().apply() // halvferdige skjemaer hører til kontoen
        }
        Lager.nullstill()
        innlogget.value = null
    }
}

/** En ulest Claude-melding, slik bakgrunnssjekken ser den (for å velge varseltekst). */
data class UlestMelding(val id: String, val knapp: String?, val varsel: String?, val opprettet: String)

data class Melding(
    val id: String, val rolle: String, val tekst: String, val harBilde: Boolean,
    val status: String, val lest: Boolean, val opprettet: Instant,
    /** «oppdater»: vis knappen «Hent oppdateringen» under meldingen (03.12.2026). */
    val knapp: String? = null,
) { val fraClaude get() = rolle == "claude" }

/** Lagrer øktene i kontoen i skyen, og sender ønsker. Telefonen har en kopi, så appen virker uten nett. */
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
        // Bare ventetiden avbrytes, aldri en lagring som alt er på vei: den kunne ha kommet fram uten at telefonen fikk vite det (23.12.2026).
        ventende = scope.launch { delay(1500); scope.launch { push(ctx) } }
    }


    /** Siste versjon som både telefonen og kontoen var enige om (grunnlaget for sammenslåing mellom to telefoner). */
    private fun grunnFil(ctx: Context, id: String) = File(ctx.filesDir, "loft-$id.grunnlag.json")
    private fun lesGrunn(ctx: Context, id: String): Data? =
        grunnFil(ctx, id).takeIf { it.exists() }?.let { f -> runCatching { Lager.fraJson(JSONObject(f.readText())) }.getOrNull() }
    private fun skrivGrunn(ctx: Context, id: String, d: Data) = runCatching { grunnFil(ctx, id).writeText(Lager.tilJson(d).toString()) }
    fun slettGrunn(ctx: Context, id: String) { grunnFil(ctx, id).delete(); sendtFil(ctx, id).delete() }

    /**
     * Det som sist ble sendt, lagret før sendingen (23.12.2026). Kom lagringen fram, men svaret ble borte, ser kontoen ut som om en annen telefon
     * har lagret. Da kom slettede ting tilbake, og en angret avkryssing ble gjort om. Er det vår egen lagring som ligger der, er den grunnlaget.
     */
    private fun sendtFil(ctx: Context, id: String) = File(ctx.filesDir, "loft-$id.sendt.json")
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
            val s0 = http("GET", "/rest/v1/trening_data?select=data,oppdatert&app=eq.$APP", token = t)
            if (!s0.ok) { ikkeLagret(ctx, s0.kode); return false }
            if (Konto.id(ctx) != id) return false // logget ut imens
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
            val s = if (rad == null) http("POST", "/rest/v1/trening_data?select=oppdatert", JSONObject().put("user_id", id).put("app", APP).put("data", Lager.tilJson(d)).put("oppdatert", naa).toString(), t, mapOf("Prefer" to "return=representation"))
            else http("PATCH", "/rest/v1/trening_data?user_id=eq.$id&app=eq.$APP&oppdatert=eq." + java.net.URLEncoder.encode(serverTid ?: "", "UTF-8") + "&select=oppdatert",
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
        if (kode > 0 && kode != 401) no.sparhell.felles.FeilBanner.vis(ctx, "Kontoen", "HTTP $kode",
            "Øktene er lagret på telefonen, men ikke i kontoen ennå.", "Sky.push") { scope.launch { push(ctx) } }
    }

    /** Henter øktene fra kontoen. Ulagrede endringer på telefonen vinner og sendes opp. */
    suspend fun hent(ctx: Context) = pushLaas.withLock { hentInne(ctx) }

    private suspend fun hentInne(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        if (ulagret(ctx)) { pushInne(ctx); return }
        val foer = Lager.last(ctx)
        val t = Konto.token(ctx) ?: run { status.value = "Ikke koblet til – viser det som ligger på telefonen"; return }
        val s = http("GET", "/rest/v1/trening_data?select=data,oppdatert&app=eq.$APP", token = t)
        if (!s.ok) { status.value = "Ikke koblet til – viser det som ligger på telefonen"; return }
        if (Konto.id(ctx) != id) return // logget ut imens
        val rader = runCatching { JSONArray(s.tekst) }.getOrElse { JSONArray() }
        if (rader.length() == 0) {
            // Ny konto: send opp det som ligger på telefonen .
            pushInne(ctx); return
        }
        val rad = rader.getJSONObject(0)
        val serverTid = rad.optString("oppdatert")
        val sist = prefs(ctx).getString("sist-$id", null)
        val ts = lesTid(serverTid); val ss = lesTid(sist)
        if (ss == null || ts == null || ts != ss) {
            val fra = runCatching { Lager.fraJson(rad.getJSONObject("data")) }.getOrNull() ?: run { no.sparhell.felles.Feillogg.logg(ctx, "Sky", "Det som ligger i kontoen, kunne ikke leses"); status.value = "Ikke koblet til – viser det som ligger på telefonen"; return }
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

    /** [id] lages av skjermen og brukes på nytt ved nytt forsøk, så en melding aldri lagres to ganger (gk 21.12.2026). */
    suspend fun sendMelding(ctx: Context, tekst: String, bilde: android.graphics.Bitmap?, b64: String?, skjerm: String,
                            id: String = java.util.UUID.randomUUID().toString()): Boolean {
        val t = Konto.token(ctx) ?: return false
        val versjon = runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).let { "${it.versionName} (${androidx.core.content.pm.PackageInfoCompat.getLongVersionCode(it)})" } }.getOrDefault("")
        val body = JSONObject().put("id", id).put("app", APP).put("rolle", "bruker").put("tekst", tekst).put("skjerm", skjerm).put("versjon", versjon)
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
        val s = http("GET", "/rest/v1/trening_meldinger?select=id,rolle,tekst,status,lest,opprettet,har_bilde,knapp&app=eq.$APP&order=opprettet.desc&limit=200", token = t)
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
        val s = withContext(Dispatchers.IO) { http("POST", "/functions/v1/trening-claude", JSONObject().put("app", APP).toString(), t, vent = 90000) }
        if (s.ok) hentMeldinger(ctx)
        return s.ok
    }

    /**
     * Ber Edge-funksjonen loft-illustrasjon tegne en illustrasjon til en øvelse som mangler.
     * Gjøres bare én gang per navn per telefon. Gir sann når en illustrasjon finnes nå.
     */
    suspend fun lagIllustrasjon(ctx: Context, navn: String, utstyr: String): Boolean {
        val p = ctx.getSharedPreferences("illustrasjoner", Context.MODE_PRIVATE)
        val s = slug(navn)
        if (s.isBlank() || p.getBoolean(s, false)) return false
        val t = Konto.token(ctx) ?: return false
        p.edit().putBoolean(s, true).apply()
        val svar = http("POST", "/functions/v1/loft-illustrasjon", JSONObject().put("navn", navn).put("utstyr", utstyr).toString(), t, vent = 90000)
        if (!svar.ok) p.edit().remove(s).apply()
        return svar.ok
    }

    /** Antall svar fra Claude hun ikke har sett (brukes av bakgrunnssjekken). */
    suspend fun uleste(ctx: Context): List<UlestMelding>? {
        val t = Konto.token(ctx) ?: return null
        val s = http("GET", "/rest/v1/trening_meldinger?select=id,knapp,varsel,opprettet&app=eq.$APP&rolle=eq.claude&lest=eq.false&order=opprettet.desc", token = t)
        if (!s.ok) return null
        val a = runCatching { JSONArray(s.tekst) }.getOrElse { return null }
        return (0 until a.length()).map { i ->
            val o = a.getJSONObject(i)
            fun tekst(k: String) = o.optString(k).takeIf { it.isNotBlank() && it != "null" }
            UlestMelding(o.getString("id"), tekst("knapp"), tekst("varsel"), o.optString("opprettet"))
        }
    }

    suspend fun markerLest(ctx: Context) {
        if (meldinger.value.none { it.fraClaude && !it.lest }) return
        val t = Konto.token(ctx) ?: return
        http("POST", "/rest/v1/rpc/trening_marker_lest", JSONObject().put("p_app", APP).toString(), t)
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
                .enqueueUniqueWork("loft-synk", androidx.work.ExistingWorkPolicy.KEEP, jobb)
        }
    }
}
