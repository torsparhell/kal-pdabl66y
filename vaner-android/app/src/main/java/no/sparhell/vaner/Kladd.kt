package no.sparhell.vaner

import no.sparhell.felles.*
import android.content.Context
import org.json.JSONObject

/**
 * Halvferdige skjemaer (ny eller endret vane, rutine og oppgave), 23.12.2026: ligger på telefonen mens hun skriver, så de er der når hun åpner skjemaet
 * igjen, også når appen er sveipet bort. «Avbryt» og «Lagre» fjerner dem. Samme oppførsel som skjemaene i Løft.
 */
object Kladd {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("skjema-kladd", Context.MODE_PRIVATE)
    private fun navn(ctx: Context, nokkel: String) = "${Konto.id(ctx)}|$nokkel"

    /** [grunn] er det som var lagret da hun begynte. Er det endret siden (på den andre telefonen), gjelder ikke kladden lenger. */
    fun les(ctx: Context, nokkel: String, grunn: String): JSONObject? {
        val o = prefs(ctx).getString(navn(ctx, nokkel), null)?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return null
        if (o.optString("grunn") != grunn) { kast(ctx, nokkel); return null }
        return o
    }
    fun lagre(ctx: Context, nokkel: String, grunn: String, data: Data, ekstra: String = "") =
        prefs(ctx).edit().putString(navn(ctx, nokkel), JSONObject().put("grunn", grunn).put("data", Lager.tilJson(data)).put("ekstra", ekstra).toString()).apply()
    fun kast(ctx: Context, nokkel: String) = prefs(ctx).edit().remove(navn(ctx, nokkel)).apply()
    /** Hun logget ut selv. */
    fun kastAlt(ctx: Context) = prefs(ctx).edit().clear().apply()

    fun data(o: JSONObject?): Data? = o?.optJSONObject("data")?.let { runCatching { Lager.fraJson(it) }.getOrNull() }
}
