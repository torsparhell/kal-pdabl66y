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

/** Feil fra innloggingen med HTTP-kode. */
class KontoFeil(val kode: Int, melding: String) : Exception(melding)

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

    suspend fun loggInn(epost: String, passord: String) = withContext(Dispatchers.IO) {
        val adresse = epost.trim().lowercase()
        auth("password", JSONObject().put("email", adresse).put("password", passord))
        prefs.edit().putString("epost", adresse).apply()
    }

    fun loggUt() {
        hemmelig.edit().remove("access").remove("refresh").remove("utloper").apply()
    }

    private fun auth(grant: String, body: JSONObject) {
        val req = Request.Builder()
            .url("$URL/auth/v1/token?grant_type=$grant")
            .header("apikey", KEY)
            .post(body.toString().toRequestBody(JSON))
            .build()
        http.newCall(req).execute().use { r ->
            val t = r.body?.string() ?: ""
            if (!r.isSuccessful) throw KontoFeil(r.code, "Feil ${r.code}")
            val j = JSONObject(t)
            hemmelig.edit()
                .putString("access", j.getString("access_token"))
                .putString("refresh", j.getString("refresh_token"))
                .putLong("utloper", System.currentTimeMillis() / 1000 + j.optLong("expires_in", 3600))
                .apply()
        }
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
                if (e.kode == 400 || e.kode == 401) { loggUt(); return null }
                throw java.io.IOException("Serveren svarte ${e.kode}")
            }
        }
        return hemmelig.getString("access", null)
    }
}
