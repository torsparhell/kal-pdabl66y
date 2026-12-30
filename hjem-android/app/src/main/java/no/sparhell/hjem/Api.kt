package no.sparhell.hjem

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKeys
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.net.URLEncoder
import java.util.concurrent.TimeUnit
import no.sparhell.tofaktor.HalvInnlogging
import no.sparhell.tofaktor.KodeFeil

/** Feil fra Supabase med HTTP-kode. */
open class ApiFeil(val kode: Int, melding: String) : Exception(melding)

/** Passordet er godtatt (eller en lagret innlogging må bekreftes), og koden fra kode-appen mangler. Kallet er ikke sendt. */
class KreverKode : ApiFeil(401, "Skriv koden fra Proton Authenticator.")

/**
 * Snakker med Supabase-prosjektet «gjoreliste» (Auth og PostgREST).
 * Nøkkelen er den offentlige publishable-nøkkelen; tilgangen styres av innloggingen og RLS.
 */
object Api {
    /** Byttes bare ut av testbygget (src/prove), med en oppdiktet server på maskinen som kjører prøven */
    internal var prove: String? = null
    val URL: String get() = prove ?: "https://oqdjxiokzjepznvhbvkn.supabase.co"
    private const val KEY = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"
    private val JSON = "application/json".toMediaType()
    val http: OkHttpClient = OkHttpClient.Builder().callTimeout(30, TimeUnit.SECONDS).build()
    lateinit var prefs: SharedPreferences
        private set
    /** Appens egen kontekst, når den er startet */
    @Volatile var app: Context? = null
        private set

    /** Tilgangs- og fornyelsesnøkkelen, kryptert med en nøkkel i Android Keystore. */
    private lateinit var hemmelig: SharedPreferences

    /** Alt er lest, og gamle nøkler er flyttet */
    @Volatile var klar = false
        private set

    @Synchronized
    fun init(c: Context) {
        if (klar) return
        app = c.applicationContext
        prefs = c.getSharedPreferences("hjem", Context.MODE_PRIVATE)
        hemmelig = kryptert(c)
        // Flytt nøklene fra de gamle, ukrypterte innstillingene (før 0.3.4), så ingen logges ut.
        if (prefs.contains("refresh") || prefs.contains("access")) {
            val e = hemmelig.edit()
            prefs.getString("access", null)?.let { e.putString("access", it) }
            prefs.getString("refresh", null)?.let { e.putString("refresh", it) }
            e.putLong("utloper", prefs.getLong("utloper", 0L))
            if (e.commit()) prefs.edit().remove("access").remove("refresh").remove("utloper").apply()
        }
        klar = true
    }

    private fun kryptert(c: Context): SharedPreferences {
        val lag = {
            EncryptedSharedPreferences.create(
                "hjem-hemmelig",
                MasterKeys.getOrCreate(MasterKeys.AES256_GCM_SPEC),
                c,
                EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
            )
        }
        return try {
            lag()
        } catch (e: Exception) {
            // Ødelagt fil (for eksempel etter at Keystore-nøkkelen er borte): start på nytt. Da må man logge inn igjen.
            c.deleteSharedPreferences("hjem-hemmelig")
            lag()
        }
    }

    val innlogget: Boolean get() = hemmelig.getString("refresh", null) != null
    val epost: String? get() = prefs.getString("epost", null)

    /** Bare i minnet til koden er godtatt */
    @Volatile private var halv: HalvInnlogging? = null
    val venterPaaKode: Boolean get() = halv != null

    /** Har kontoen kode-app, kastes KreverKode, og ingenting er lagret før bekreftKode. */
    suspend fun loggInn(epost: String, passord: String) = withContext(Dispatchers.IO) {
        auth("password", JSONObject().put("email", epost).put("password", passord), epost)
        prefs.edit().putString("epost", epost).apply()
    }

    /** Fullfører innloggingen. Kaster KodeFeil når koden ikke godtas. */
    suspend fun bekreftKode(kode: String) = withContext(Dispatchers.IO) {
        val h = halv ?: throw KodeFeil("Innloggingen har gått ut. Logg inn på nytt.", utgatt = true)
        val svar = try { h.bekreft(kode, ::authPost) } catch (e: KodeFeil) {
            if (e.utgatt && halv === h) halv = null
            throw e
        }
        if (halv !== h) throw KodeFeil("Innloggingen ble avbrutt. Logg inn på nytt.", utgatt = true)
        lagreNokler(svar)
        halv = null
        h.epost?.let { prefs.edit().putString("epost", it).apply() }
    }

    /** «Tilbake» fra koden. Lister og endringer som venter, røres ikke. */
    fun avbrytKode() {
        val h = halv ?: return
        halv = null
        kotlin.concurrent.thread { h.avslutt(::authPost) }
    }

    fun loggUt() {
        halv = null
        glemNokler()
    }

    private fun glemNokler() {
        hemmelig.edit().remove("access").remove("refresh").remove("utloper").apply()
    }

    private fun authPost(sti: String, body: JSONObject, tilgang: String?): Pair<Int, String> {
        val req = Request.Builder().url("$URL/auth/v1/$sti").header("apikey", KEY)
        if (tilgang != null) req.header("Authorization", "Bearer $tilgang")
        return http.newCall(req.post(body.toString().toRequestBody(JSON)).build()).execute().use { r -> r.code to (r.body?.string() ?: "") }
    }

    private fun auth(grant: String, body: JSONObject, epost: String? = null) {
        val (kode, t) = authPost("token?grant_type=$grant", body, null)
        if (kode !in 200..299) throw ApiFeil(kode, feiltekst(t, kode))
        val j = JSONObject(t)
        HalvInnlogging.fra(j, epost ?: this.epost)?.let { halv = it; throw KreverKode() }
        halv = null
        lagreNokler(j)
    }

    private fun lagreNokler(j: JSONObject) {
        hemmelig.edit()
            .putString("access", j.getString("access_token"))
            .putString("refresh", j.getString("refresh_token"))
            .putLong("utloper", System.currentTimeMillis() / 1000 + j.optLong("expires_in", 3600))
            .apply()
    }

    private fun feiltekst(t: String, kode: Int): String = try {
        val j = JSONObject(t)
        listOf("msg", "message", "error_description").map { j.optString(it) }.firstOrNull { it.isNotEmpty() } ?: "Feil $kode"
    } catch (e: Exception) {
        "Feil $kode"
    }

    /** Bare én fornying om gangen (appen og varsel-jobben, og parallelle hentinger): de andre venter og bruker den nye
     *  nøkkelen. Før kunne samme fornyingsnøkkel brukes to ganger, og Tor ble logget ut (gk-hjem-19). */
    private val fornyLas = Any()
    private fun forny(avvist: String? = null) = synchronized(fornyLas) {
        // Avvist nøkkel: forny bare hvis ingen andre har gjort det imens. Ellers: bare når den snart går ut.
        if (avvist != null) { if (hemmelig.getString("access", "") != avvist) return@synchronized }
        else if (hemmelig.getLong("utloper", 0) - 60 >= System.currentTimeMillis() / 1000) return@synchronized
        fornyNaa()
    }

    private fun fornyNaa() {
        val r = hemmelig.getString("refresh", null) ?: throw ApiFeil(401, "Du er ikke logget inn.")
        try {
            auth("refresh_token", JSONObject().put("refresh_token", r))
        } catch (e: ApiFeil) {
            if (e.kode == 400 || e.kode == 401) glemNokler()   // også KreverKode: innloggingen åpner på koden
            throw e
        }
    }

    /** Serveren svarte 403. Er økta ubekreftet på en konto med kode-app, er det ikke et nei til selve endringen: da er
     *  svaret sant, og innloggingen åpner på koden. Sant også når det ikke lot seg sjekke, så endringen beholdes. */
    suspend fun trengerKode(): Boolean = withContext(Dispatchers.IO) {
        val brukt = hemmelig.getString("access", null) ?: return@withContext true
        if (HalvInnlogging.bekreftet(brukt)) return@withContext false
        try { forny(avvist = brukt); false } catch (e: Exception) { true }
    }

    fun q(vararg par: Pair<String, String>): String =
        par.joinToString("&") { it.first + "=" + URLEncoder.encode(it.second, "UTF-8") }

    /** Gyldig tilgangsnøkkel til sanntid, fornyet ved behov (null når ingen er logget inn eller nettet er borte). */
    fun token(): String? {
        if (!innlogget) return null
        return try {
            if (hemmelig.getLong("utloper", 0) - 60 < System.currentTimeMillis() / 1000) forny()
            hemmelig.getString("access", null)
        } catch (e: Exception) { null }
    }

    /** Åpner Supabase Realtime. Uten tidsgrensa på 30 s som vanlige kall har. */
    fun sanntid(l: okhttp3.WebSocketListener): okhttp3.WebSocket =
        http.newBuilder().callTimeout(0, TimeUnit.SECONDS).build().newWebSocket(
            Request.Builder().url(URL + "/realtime/v1/websocket?apikey=$KEY&vsn=1.0.0").build(), l)

    /** Ett kall mot PostgREST. */
    suspend fun rest(metode: String, tabell: String, query: String = "", body: String? = null, prefer: String? = null): String =
        withContext(Dispatchers.IO) {
            if (hemmelig.getLong("utloper", 0) - 60 < System.currentTimeMillis() / 1000) forny()
            var forsok = 0
            var brukt = ""
            var svar: String? = null
            while (svar == null) {
                val b = Request.Builder()
                    .url("$URL/rest/v1/$tabell" + if (query.isEmpty()) "" else "?$query")
                    .header("apikey", KEY)
                    .header("Authorization", "Bearer " + (hemmelig.getString("access", "") ?: "").also { brukt = it })
                if (prefer != null) b.header("Prefer", prefer)
                b.method(metode, if (metode == "GET") null else (body ?: "").toRequestBody(JSON))
                http.newCall(b.build()).execute().use { r ->
                    val t = r.body?.string() ?: ""
                    if (r.code == 401 && forsok == 0) {
                        forsok++
                        forny(avvist = brukt)
                    } else if (!r.isSuccessful) {
                        throw ApiFeil(r.code, feiltekst(t, r.code))
                    } else {
                        svar = t
                    }
                }
            }
            svar!!
        }

    /** Kall til Edge-funksjonen «hjem» (Home Assistant), som API.funksjon på iPhone. */
    suspend fun funksjon(handling: String, body: JSONObject = JSONObject()): String = withContext(Dispatchers.IO) {
        if (hemmelig.getLong("utloper", 0) - 60 < System.currentTimeMillis() / 1000) forny()
        for (forsok in 0..1) {
            val brukt = hemmelig.getString("access", "") ?: ""
            val req = Request.Builder().url("$URL/functions/v1/hjem/$handling")
                .header("apikey", KEY).header("Authorization", "Bearer $brukt")
                .post(body.toString().toRequestBody(JSON)).build()
            http.newCall(req).execute().use { r ->
                val t = r.body?.string() ?: ""
                if (r.isSuccessful) return@withContext t
                if (r.code != 401 || forsok > 0) throw ApiFeil(r.code, runCatching { JSONObject(t).getString("feil") }.getOrElse { feiltekst(t, r.code) })
            }
            forny(avvist = brukt)
        }
        throw ApiFeil(401, "Du er ikke logget inn.")
    }

    /** Kall mot Supabase Storage (bildene til veggen, VeggBilder.kt). `erstatt`: skriv over en fil med samme navn. */
    suspend fun lagring(metode: String, sti: String, body: RequestBody, erstatt: Boolean = false): String = withContext(Dispatchers.IO) {
        if (hemmelig.getLong("utloper", 0) - 60 < System.currentTimeMillis() / 1000) forny()
        val klient = http.newBuilder().callTimeout(90, TimeUnit.SECONDS).build()
        for (forsok in 0..1) {
            val brukt = hemmelig.getString("access", "") ?: ""
            val req = Request.Builder().url("$URL/storage/v1/$sti")
                .header("apikey", KEY).header("Authorization", "Bearer $brukt")
            if (erstatt) req.header("x-upsert", "true")
            klient.newCall(req.method(metode, body).build()).execute().use { r ->
                val t = r.body?.string() ?: ""
                if (r.isSuccessful) return@withContext t
                if (r.code != 401 || forsok > 0) throw ApiFeil(r.code, feiltekst(t, r.code))
            }
            forny(avvist = brukt)
        }
        throw ApiFeil(401, "Du er ikke logget inn.")
    }

    suspend fun oppdater(tabell: String, id: String, felter: JSONObject) {
        rest("PATCH", tabell, q("id" to "eq.$id"), felter.toString(), "return=minimal")
    }

    suspend fun slett(tabell: String, id: String) {
        rest("DELETE", tabell, q("id" to "eq.$id"), null, "return=minimal")
    }
}
