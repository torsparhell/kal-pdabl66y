package no.sparhell.felles

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant
import java.util.Locale

/**
 * Felles kode for Elisabeths apper (Tor 21.12.2026): innlogging, Claude-chatten, oppdateringsboblen, varsler, tema og
 * krasjrapporter. Alle fem bruker den fra 25.12.2026: Vaner, Løft, 75 Hard, Symptomer og Mat. Bare meldingene og dataene er hver apps egne.
 *
 * Hver app setter [AppInfo] i MainActivity.onCreate før noe annet.
 */
object AppInfo {
    /** Navnet hun ser («Symptomer»). */
    var navn: String = "App"
    /** Nøkkelen i databasen («symptomer»): app-kolonnen i trening_meldinger og trening_data. */
    var nokkel: String = "app"
    /** Edge-funksjonen som svarer live i chatten. */
    var claudeFunksjon: String = "trening-claude"
    /** Tabellen med chatten. Vaner har sin egen, de andre deler én med app-kolonne. */
    var meldingTabell: String = "trening_meldinger"
    /** Ikonet i varsler (hvit silhuett). */
    var varselIkon: Int = android.R.drawable.ic_dialog_info
    /** Aktiviteten varselet «Claude har svart» åpner. */
    var hovedAktivitet: Class<*>? = null
    /** Teksten i den tomme chatten. */
    var chatTom: String = "Skriv hva du savner, hva som er tungvint, eller hva du vil ha annerledes. Claude lager en ny versjon og svarer deg her."
    /** Temaet første gang appen åpnes. Apper hun har bestilt selv, setter det (trening/ny-app). */
    var standardTema: Tema = Tema.CREEPY_CUTE
    /** Behold temaet som var valgt før appen gikk over på denne modulen (Løft og Vaner). */
    var beholdTema: Boolean = false
    /** Lagre innloggingsnøklene kryptert ([Hemmelig]). På i Vaner. */
    var krypterNokler: Boolean = false
    /** Ulagrede endringer blir liggende også når hun logger ut selv (Vaner). */
    var beholdVedUtlogging: Boolean = false
    /** Lager en ny konto (e-post, passord, invitasjonskode) og gir feilmelding eller null. Null = appen kan bare logge inn. */
    var nyKonto: (suspend (ctx: Context, epost: String, passord: String, kode: String) -> String?)? = null
    /** Teksten ved hengelåsen på innloggingen. */
    var innloggingTekst: String = "Bruk den samme e-posten og det samme passordet som i Vaner. Det du logger låses til kontoen din, og bare den som har passordet ditt kan se dem."
    /** Kalles når hun har logget inn, før skjermen byttes. */
    var vedInnlogging: (ctx: Context, id: String) -> Unit = { _, _ -> }
    /** Sann bare i en app hun har bestilt, til den første utgaven med innhold er laget (Start.kt). De andre appene setter den aldri. */
    var tomApp: Boolean = false
    /** Kalles når en annen bruker logger inn på telefonen: appen tømmer det den har i minnet. */
    var vedNyBruker: () -> Unit = {}
    /** Kalles ved utlogging. [behold] = ulagrede endringer skal bli liggende på telefonen. */
    var vedUtlogging: (ctx: Context, id: String?, behold: Boolean) -> Unit = { _, _, _ -> }
    /** Har appen endringer som ikke er lagret i kontoen? */
    var harUlagret: (ctx: Context, id: String) -> Boolean = { _, _ -> false }
    /** Hvor mange endringer som venter på å bli lagret i kontoen (0 = ingen, -1 = ukjent antall, men noe venter). */
    var antallUlagret: (ctx: Context, id: String) -> Int = { c, i -> if (harUlagret(c, i)) -1 else 0 }
    /** Prøver å sende det som venter, nå. Sann når alt er lagret i kontoen. */
    var sendNaa: suspend (ctx: Context) -> Boolean = { true }
}

val Norsk: Locale = Locale.forLanguageTag("nb-NO")

/** Satt når hun trykker på varselet «Claude har svart». */
val apneClaude = MutableStateFlow(false)

/** Angre-boblen nederst (som i Mail): handlingen er gjort, og «Angre» setter den tilbake. Ingen bekreftelsesbokser. */
data class AngreBoble(val tekst: String, val angre: (() -> Unit)?, val id: Long = System.nanoTime())
val angreBoble = MutableStateFlow<AngreBoble?>(null)
fun visAngre(tekst: String, angre: (() -> Unit)?) { angreBoble.value = AngreBoble(tekst, angre) }

/** Supabase-prosjektet «gjoreliste». Nøkkelen er den offentlige publishable-nøkkelen; dataene beskyttes av radtilgang per bruker. */
const val SUPABASE_URL = "https://oqdjxiokzjepznvhbvkn.supabase.co"
const val SUPABASE_NOKKEL = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"
const val INGEN_NETT = "Får ikke kontakt. Sjekk at du er på nett, og prøv igjen."
private const val KORT_VENT = 20000

data class Svar(val kode: Int, val tekst: String) {
    val ok get() = kode in 200..299
    fun json(): JSONObject = runCatching { JSONObject(tekst) }.getOrElse { JSONObject() }
}

/** Sann bare i testene (Robolectric), aldri på en telefon. Da sendes ingenting til nettet: testene la falske feil i app_feil (22.12.2026). */
val iTest: Boolean = android.os.Build.FINGERPRINT == "robolectric"

/** Bare for testene: svarer i stedet for nettet (metode, sti, body) → (kode, tekst). Null = vanlig nettkall. */
@Volatile var nettForTest: ((String, String, String?) -> Pair<Int, String>)? = null

suspend fun http(metode: String, sti: String, body: String? = null, token: String? = null, ekstra: Map<String, String> = emptyMap(), vent: Int = KORT_VENT): Svar =
    withContext(Dispatchers.IO) {
        nettForTest?.let { f -> val (k, t) = f(metode, sti, body); return@withContext Svar(k, t) }
        if (iTest) return@withContext Svar(0, "")
        runCatching {
            val c = URL(SUPABASE_URL + sti).openConnection() as HttpURLConnection
            c.requestMethod = metode
            c.connectTimeout = 15000; c.readTimeout = vent
            c.setRequestProperty("apikey", SUPABASE_NOKKEL)
            c.setRequestProperty("Content-Type", "application/json")
            if (token != null) c.setRequestProperty("Authorization", "Bearer $token")
            ekstra.forEach { (k, v) -> c.setRequestProperty(k, v) }
            if (body != null) { c.doOutput = true; c.outputStream.use { it.write(body.toByteArray()) } }
            val kode = c.responseCode
            val tekst = (if (kode in 200..299) c.inputStream else c.errorStream)?.bufferedReader()?.use { it.readText() } ?: ""
            Svar(kode, tekst)
        }.getOrElse { Svar(-1, "") }
    }

/** Nettkall med hennes nøkkel. Null når hun ikke er innlogget eller uten nett. */
suspend fun nettKall(ctx: Context, metode: String, sti: String, body: String? = null, ekstra: Map<String, String> = emptyMap()): Svar? {
    val t = Konto.token(ctx) ?: return null
    return http(metode, sti, body, t, ekstra)
}

/** Tidspunkt fra databasen eller appen. Null hvis det ikke kan leses. */
fun lesTid(s: String?): Instant? {
    if (s.isNullOrBlank() || s == "null") return null
    return runCatching { java.time.OffsetDateTime.parse(s).toInstant() }.recoverCatching { Instant.parse(s) }.getOrNull()
}

data class Okt(val id: String, val epost: String)

/** Innlogging med Vaner-kontoen. Øktene ligger i appens private innstillinger på telefonen. */
object Konto {
    val innlogget = MutableStateFlow<Okt?>(null)
    val maaByttePassord = MutableStateFlow(false)
    /** Sann når kontoen ikke godtok innloggingen lenger, uten at hun logget ut selv. Innloggingen sier det da. */
    val tvungetUt = MutableStateFlow(false)
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("konto", Context.MODE_PRIVATE)
    fun id(ctx: Context): String? = prefs(ctx).getString("id", null)

    fun init(ctx: Context) {
        val p = prefs(ctx)
        if (AppInfo.krypterNokler) Hemmelig.migrer(p)
        val id = p.getString("id", null); val epost = p.getString("epost", null)
        innlogget.value = if (id != null && epost != null) Okt(id, epost) else null
        maaByttePassord.value = p.getBoolean("bytt_passord", false)
        tvungetUt.value = id == null && p.getBoolean("tvunget_ut", false)
    }

    private fun skrivNokkel(e: android.content.SharedPreferences.Editor, navn: String, verdi: String) {
        if (AppInfo.krypterNokler) Hemmelig.skriv(e, navn, verdi) else e.putString(navn, verdi).remove("$navn.k")
    }

    private fun lagreOkt(ctx: Context, j: JSONObject) {
        val user = j.optJSONObject("user")
        val e = prefs(ctx).edit()
            .apply { skrivNokkel(this, "access", j.getString("access_token")); skrivNokkel(this, "refresh", j.getString("refresh_token")) }
            .remove("tvunget_ut")
            .putLong("utloper", System.currentTimeMillis() + j.optLong("expires_in", 3600) * 1000)
        if (user != null) {
            e.putString("id", user.getString("id")).putString("epost", user.optString("email"))
            e.putBoolean("bytt_passord", user.optJSONObject("user_metadata")?.optBoolean("bytt_passord", false) ?: false)
        }
        e.commit()
    }

    suspend fun loggInn(ctx: Context, epost: String, passord: String): String? {
        val s = http("POST", "/auth/v1/token?grant_type=password", JSONObject().put("email", epost.trim()).put("password", passord).toString())
        if (s.kode == -1) return INGEN_NETT
        if (!s.ok) {
            if (s.kode in 400..401) return "Feil e-post eller passord."
            Feillogg.logg(ctx, "Konto.loggInn", "Innlogging feilet (HTTP ${s.kode})")
            return "Kontoen svarte ikke (feil ${s.kode}). Prøv igjen om litt."
        }
        val gammel = id(ctx)
        lagreOkt(ctx, s.json())
        if (gammel != id(ctx)) AppInfo.vedNyBruker()
        id(ctx)?.let { AppInfo.vedInnlogging(ctx, it) }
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

    /** Bare én fornyelse om gangen: samme refresh-token brukt to ganger gir 400 og tvungen utlogging (gk 21.12.2026). */
    private val fornyLaas = Mutex()

    suspend fun token(ctx: Context): String? {
        val p = prefs(ctx)
        val naa = Hemmelig.les(p, "access") ?: return null
        if (p.getLong("utloper", 0) - System.currentTimeMillis() > 60_000) return naa
        return fornyLaas.withLock {
            // En annen del av appen kan ha fornyet mens vi ventet på låsen.
            val access = Hemmelig.les(p, "access") ?: return@withLock null
            if (p.getLong("utloper", 0) - System.currentTimeMillis() > 60_000) return@withLock access
            val refresh = Hemmelig.les(p, "refresh") ?: return@withLock null
            val s = http("POST", "/auth/v1/token?grant_type=refresh_token", JSONObject().put("refresh_token", refresh).toString())
            // Logget hun ut mens nøkkelen ble fornyet, skal svaret ikke logge henne inn igjen (22.12.2026).
            if (Hemmelig.les(p, "refresh") != refresh) return@withLock null
            if (s.ok) { lagreOkt(ctx, s.json()); return@withLock Hemmelig.les(p, "access") }
            if (s.kode in 400..401) {
                Feillogg.logg(ctx, "Konto.token", "Innloggingen kunne ikke fornyes (HTTP ${s.kode})")
                withContext(Dispatchers.Main) { loggUt(ctx, tvunget = true) }
            }
            null
        }
    }

    fun loggUt(ctx: Context, tvunget: Boolean = false) {
        val id = id(ctx)
        val behold = (tvunget || AppInfo.beholdVedUtlogging) && id != null && AppInfo.harUlagret(ctx, id)
        SvarSjekk.stopp(ctx)
        Chat.meldinger.value = emptyList()
        if (tvunget) ChatUtkast.last(ctx, null) else ChatUtkast.slett(ctx, id)
        val token = Hemmelig.les(prefs(ctx), "access")
        if (token != null) scope.launch { http("POST", "/auth/v1/logout?scope=local", "{}", token) } // bare denne appen: uten det ble alle appene og begge telefonene logget ut
        prefs(ctx).edit().clear().putBoolean("tvunget_ut", tvunget).commit()
        tvungetUt.value = tvunget
        AppInfo.vedUtlogging(ctx, id, behold)
        if (!behold) FellesTema.glem(ctx)
        innlogget.value = null
    }
}

data class Melding(
    val id: String, val rolle: String, val tekst: String, val harBilde: Boolean,
    val status: String, val lest: Boolean, val opprettet: Instant,
    val knapp: String? = null,
) { val fraClaude get() = rolle == "claude" }

data class Ulest(val id: String, val knapp: String?, val varsel: String?)

/** Claude-chatten: én tråd per app. Vaner har egen tabell, de andre deler trening_meldinger (app = [AppInfo.nokkel]). */
object Chat {
    val meldinger = MutableStateFlow<List<Melding>>(emptyList())
    /** Miniatyrer av skjermbilder hun har sendt i denne økta (små, ikke hele skjermen – gk 21.12.2026). */
    val lokaleBilder = mutableMapOf<String, android.graphics.Bitmap>()
    private fun miniatyr(b: android.graphics.Bitmap): android.graphics.Bitmap {
        val bredde = 180
        return if (b.width > bredde) android.graphics.Bitmap.createScaledBitmap(b, bredde, (b.height * bredde.toFloat() / b.width).toInt(), true) else b
    }
    private val app get() = AppInfo.nokkel
    private val tabell get() = AppInfo.meldingTabell
    /** Har appen en tabell for seg selv, finnes ikke app-kolonnen. */
    private val delt get() = tabell == "trening_meldinger"
    private val bareDenne get() = if (delt) "&app=eq.$app" else ""

    /**
     * Sender en melding. [id] lages av skjermen og brukes på nytt ved nytt forsøk, så en melding som kom fram
     * selv om svaret tok for lang tid, ikke lagres to ganger (gk 21.12.2026).
     */
    suspend fun sendMelding(ctx: Context, tekst: String, bilde: android.graphics.Bitmap?, b64: String?, skjerm: String,
                            id: String = java.util.UUID.randomUUID().toString()): Boolean {
        val t = Konto.token(ctx) ?: return false
        val versjon = runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).let { "${it.versionName} (${androidx.core.content.pm.PackageInfoCompat.getLongVersionCode(it)})" } }.getOrDefault("")
        val body = JSONObject().put("id", id).put("rolle", "bruker").put("tekst", tekst).put("skjerm", skjerm).put("versjon", versjon)
        if (delt) body.put("app", app)
        if (b64 != null) body.put("bilde", b64)
        val s = http("POST", "/rest/v1/$tabell?select=id", body.toString(), t,
            mapOf("Prefer" to "return=minimal,resolution=ignore-duplicates"), vent = 60000)
        if (!s.ok) {
            Feillogg.logg(ctx, "Chat.sendMelding", "Meldingen ble ikke sendt (HTTP ${s.kode})")
            return false
        }
        if (bilde != null) lokaleBilder[id] = miniatyr(bilde)
        hentMeldinger(ctx)
        return true
    }

    suspend fun hentMeldinger(ctx: Context) {
        val t = Konto.token(ctx) ?: return
        val s = http("GET", "/rest/v1/$tabell?select=id,rolle,tekst,status,lest,opprettet,har_bilde,knapp$bareDenne&order=opprettet.desc&limit=200", token = t)
        if (!s.ok) return
        val a = runCatching { JSONArray(s.tekst) }.getOrElse { return }
        meldinger.value = (0 until a.length()).map { i ->
            val o = a.getJSONObject(i)
            Melding(
                o.getString("id"), o.optString("rolle"), o.optString("tekst"), o.optBoolean("har_bilde"),
                o.optString("status"), o.optBoolean("lest"),
                lesTid(o.optString("opprettet")) ?: Instant.now(),
                o.optString("knapp").takeIf { it.isNotBlank() && it != "null" },
            )
        }.reversed()
    }

    /** Bilder Claude har sendt (25.12.2026). De siste ligger i minnet, så de ikke hentes på nytt når hun ruller. */
    private val hentede = android.util.LruCache<String, android.graphics.Bitmap>(6)
    fun hentetBilde(id: String): android.graphics.Bitmap? = hentede.get(id)

    /** Henter bildet i en melding fra Claude. Null uten nett, eller når det ikke kan leses. */
    suspend fun hentBilde(ctx: Context, id: String): android.graphics.Bitmap? {
        hentede.get(id)?.let { return it }
        val s = nettKall(ctx, "GET", "/rest/v1/$tabell?select=bilde&id=eq.$id") ?: return null
        if (!s.ok) return null
        return withContext(Dispatchers.Default) {
            runCatching {
                val b = android.util.Base64.decode(JSONArray(s.tekst).getJSONObject(0).getString("bilde").substringAfter("base64,"), android.util.Base64.DEFAULT)
                val m = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                android.graphics.BitmapFactory.decodeByteArray(b, 0, b.size, m)
                var del = 1
                while (maxOf(m.outWidth, m.outHeight) / del > 2400) del *= 2
                android.graphics.BitmapFactory.decodeByteArray(b, 0, b.size, android.graphics.BitmapFactory.Options().apply { inSampleSize = del })
            }.getOrNull()
        }?.also { hentede.put(id, it) }
    }

    /**
     * Skal telefonen varsle om nye versjoner nå (25.12.2026)? Tor kan sende en utgave i stillhet: vaner_oppsett «versjonsvarsel» = «av».
     * Null = fikk ikke svar (uten nett), prøv igjen neste gang.
     */
    suspend fun versjonsvarselPaa(ctx: Context): Boolean? {
        val s = nettKall(ctx, "POST", "/rest/v1/rpc/elisabeth_versjonsvarsel", "{}") ?: return null
        if (s.kode <= 0) return null
        return !(s.ok && s.tekst.trim() == "false")
    }

    suspend fun liveSvar(ctx: Context): Boolean {
        val t = Konto.token(ctx) ?: return false
        val s = http("POST", "/functions/v1/${AppInfo.claudeFunksjon}", if (delt) "{\"app\":\"$app\"}" else "{}", t, vent = 90000)
        if (s.ok) hentMeldinger(ctx)
        return s.ok
    }

    suspend fun uleste(ctx: Context): List<Ulest>? {
        val t = Konto.token(ctx) ?: return null
        val s = http("GET", "/rest/v1/$tabell?select=id,knapp,varsel,opprettet$bareDenne&rolle=eq.claude&lest=eq.false&order=opprettet.desc", token = t)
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
        if (delt) http("POST", "/rest/v1/rpc/trening_marker_lest", "{\"p_app\":\"$app\"}", t)
        else http("POST", "/rest/v1/rpc/vaner_marker_lest", "{}", t)
        meldinger.value = meldinger.value.map { if (it.fraClaude) it.copy(lest = true) else it }
    }
}

/**
 * Personvern i chatten (Tor 21.12.2026): i apper med helsedata skal skjermbildet til Claude aldri vise tallene hennes.
 * Mens [aktiv] er sann, tegner appen innholdet sitt uskarpt med en lås over (se [SkjulForSkjermbilde]).
 */
object Skjul {
    val aktiv = MutableStateFlow(false)
    /** Skal skjermbildet skjules i denne appen? */
    var iDenneAppen = false
}
