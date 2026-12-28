package no.sparhell.hjem

import android.content.ContentProvider
import android.content.ContentValues
import android.net.Uri
import android.provider.Settings
import kotlinx.coroutines.runBlocking
import no.sparhell.hjem.rn.RNKode
import kotlin.concurrent.thread

/**
 * Bare i testbygget: står innstillingen «hjem_prove» i emulatoren, brukes den oppdiktede serveren der i stedet for den ekte, med
 * en oppdiktet innlogging. Uten den gjør dette ingenting. Kjøres før resten av appen.
 */
class Proveoppsett : ContentProvider() {
    override fun onCreate(): Boolean {
        val c = context ?: return false
        val adresse = Settings.Global.getString(c.contentResolver, "hjem_prove")?.takeIf { it.startsWith("http://10.0.2.2:") } ?: return true
        Api.prove = adresse
        RNKode.proveadresse = "$adresse/"
        Api.init(c)
        Api.prefs.edit().putString("hvem", Settings.Global.getString(c.contentResolver, "hjem_prove_hvem") ?: "Tor").putBoolean("varsler", false).commit()
        if (!Api.innlogget) thread { runCatching { runBlocking { Api.loggInn("prove@example.com", "oppdiktet") } } }.join(10_000)
        return true
    }
    override fun query(u: Uri, p: Array<out String>?, s: String?, a: Array<out String>?, o: String?) = null
    override fun getType(u: Uri) = null
    override fun insert(u: Uri, v: ContentValues?) = null
    override fun delete(u: Uri, s: String?, a: Array<out String>?) = 0
    override fun update(u: Uri, v: ContentValues?, s: String?, a: Array<out String>?) = 0
}
