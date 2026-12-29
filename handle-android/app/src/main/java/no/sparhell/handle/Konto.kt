package no.sparhell.handle

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKeys
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.util.concurrent.TimeUnit
import no.sparhell.tofaktor.HalvInnlogging
import no.sparhell.tofaktor.KodeFeil

/** Feil fra innloggingen med HTTP-kode. */
open class KontoFeil(val kode: Int, melding: String) : Exception(melding)

/** Passordet er godtatt (eller en lagret innlogging må bekreftes), og koden fra kode-appen mangler. */
class KreverKode : KontoFeil(401, "Skriv koden fra Proton Authenticator.")

/**
 * Innloggingen i Handle (Supabase Auth, prosjektet «gjoreliste»). Nøklene ligger kryptert med en nøkkel i Android Keystore.
 * Nøkkelen under er den offentlige publishable-nøkkelen; tilgangen styres av innloggingen og RLS.
 */
object Konto {
    private const val URL = "https://oqdjxiokzjepznvhbvkn.supabase.co"
    private const val KEY = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"
    private val JSON = "application/json".toMediaType()
    private val http = OkHttpClient.Builder().callTimeout(30, TimeUnit.SECONDS).build()
    private lateinit var hemmelig: SharedPreferences
    private lateinit var prefs: SharedPreferences

    @Synchronized
    fun init(c: Context) {
        if (::prefs.isInitialized) return
        prefs = c.getSharedPreferences("handle", Context.MODE_PRIVATE)
        hemmelig = kryptert(c)
    }

    private fun kryptert(c: Context): SharedPreferences {
        val lag = {
            EncryptedSharedPreferences.create(
                "handle-hemmelig",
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
            c.deleteSharedPreferences("handle-hemmelig")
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
        val adresse = epost.trim().lowercase()
        auth("password", JSONObject().put("email", adresse).put("password", passord), adresse)
        prefs.edit().putString("epost", adresse).apply()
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

    /** «Tilbake» fra koden. Lista og endringer som venter, røres ikke. */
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
        if (kode !in 200..299) throw KontoFeil(kode, "Feil $kode")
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

    /**
     * Gyldig tilgangsnøkkel, fornyet ved behov. null = ikke logget inn (eller innloggingen er gått ut).
     * Uten nett kastes IOException, så lista beholder endringene og prøver igjen. Bare én fornying om gangen.
     */
    @Synchronized
    fun token(): String? {
        val fornying = hemmelig.getString("refresh", null) ?: return null
        if (hemmelig.getLong("utloper", 0) - 60 < System.currentTimeMillis() / 1000) {
            try {
                auth("refresh_token", JSONObject().put("refresh_token", fornying))
            } catch (e: KontoFeil) {
                // 400/401: fornyingsnøkkelen er avvist – logg inn på nytt. Andre koder: serveren er nede et øyeblikk.
                if (e.kode == 400 || e.kode == 401) { glemNokler(); return null }   // også KreverKode: innloggingen åpner på koden
                throw java.io.IOException("Serveren svarte ${e.kode}")
            }
        }
        return hemmelig.getString("access", null)
    }
}
