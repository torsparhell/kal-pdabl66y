package no.sparhell.tofaktor

import org.json.JSONException
import org.json.JSONObject

/** Koden ble ikke godtatt. `utgatt`: den halve innloggingen er for gammel, og passordet må skrives på nytt. */
class KodeFeil(melding: String, val utgatt: Boolean = false) : Exception(melding)

/**
 * Tofaktor (Tor 29.12.2026), delt av Hjem og Handle for Android. Riktig passord på en konto med kode-app er bare en halv
 * innlogging: den ligger her i minnet, lagres aldri og brukes aldri til å hente eller sende noe før koden er godtatt.
 */
class HalvInnlogging(private val tilgang: String, private val kodeapper: List<String>, val epost: String?) {

    /** Sjekker koden og gir det ferdige token-svaret. `post(sti, innhold, tilgang)` gir HTTP-kode og svar. */
    fun bekreft(kode: String, post: (String, JSONObject, String) -> Pair<Int, String>): JSONObject {
        for (id in kodeapper) {
            val (kode1, utfordring) = post("factors/$id/challenge", JSONObject(), tilgang)
            if (kode1 !in 200..299) throw feil(kode1)
            val (kode2, svar) = post("factors/$id/verify", JSONObject().put("challenge_id", JSONObject(utfordring).getString("id")).put("code", kode), tilgang)
            if (kode2 in 200..299) return JSONObject(svar)
            // 422: koden passet ikke. Den kan høre til en annen kode-app på kontoen.
            if (kode2 != 400 && kode2 != 422) throw feil(kode2)
        }
        throw KodeFeil("Feil kode. Prøv igjen.")
    }

    /** «Tilbake»: økta avsluttes hos serveren. Går det ikke, er den glemt her uansett. */
    fun avslutt(post: (String, JSONObject, String) -> Pair<Int, String>) {
        try { post("logout?scope=local", JSONObject(), tilgang) } catch (e: Exception) { }
    }

    private fun feil(kode: Int) = when (kode) {
        401, 403, 404 -> KodeFeil("Innloggingen har gått ut. Logg inn på nytt.", utgatt = true)
        429 -> KodeFeil("For mange forsøk. Vent litt og prøv igjen.")
        else -> KodeFeil("Koden kunne ikke sjekkes (feil $kode). Prøv igjen.")
    }

    companion object {
        /** Er økta bekreftet med kode (aal2) eller passkey? */
        fun bekreftet(tilgang: String): Boolean = try {
            val j = JSONObject(String(java.util.Base64.getUrlDecoder().decode(tilgang.split(".")[1]), Charsets.UTF_8))
            val amr = j.optJSONArray("amr")
            j.optString("aal") == "aal2" || (0 until (amr?.length() ?: 0)).any { amr?.optJSONObject(it)?.optString("method") == "passkey" }
        } catch (e: IllegalArgumentException) { false } catch (e: IndexOutOfBoundsException) { false } catch (e: JSONException) { false }

        /** null når token-svaret er en ferdig innlogging: bekreftet, eller en konto uten kode-app. */
        fun fra(svar: JSONObject, epost: String?): HalvInnlogging? {
            val tilgang = svar.getString("access_token")
            val bruker = svar.optJSONObject("user")
            val alle = bruker?.optJSONArray("factors") ?: return null
            val apper = (0 until alle.length()).mapNotNull { alle.optJSONObject(it) }
                .filter { it.optString("status") == "verified" && it.optString("factor_type") == "totp" }.map { it.getString("id") }
            if (apper.isEmpty() || bekreftet(tilgang)) return null
            return HalvInnlogging(tilgang, apper, epost ?: bruker.optString("email").ifEmpty { null })
        }
    }
}
