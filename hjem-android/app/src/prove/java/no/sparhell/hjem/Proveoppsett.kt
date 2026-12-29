package no.sparhell.hjem

import android.content.ContentProvider
import android.content.ContentValues
import android.net.Uri
import kotlinx.coroutines.runBlocking
import no.sparhell.hjem.rn.RNKode
import java.io.File
import kotlin.concurrent.thread

/**
 * Bare i testbygget: har prøven lagt fila «prove.txt» i appen («http://10.0.2.2:port Profil»), brukes den oppdiktede serveren der
 * i stedet for den ekte, med en oppdiktet innlogging. Uten fila gjør dette ingenting. Kjøres før resten av appen.
 */
class Proveoppsett : ContentProvider() {
    override fun onCreate(): Boolean {
        val c = context ?: return false
        val (adresse, hvem) = runCatching { File(c.filesDir, "prove.txt").readText().trim().split(' ') }.getOrNull()?.takeIf { it.size == 2 && it[0].startsWith("http://10.0.2.2:") } ?: return true
        Api.prove = adresse
        RNKode.proveadresse = "$adresse/"
        Api.init(c)
        Api.prefs.edit().putString("hvem", hvem).putBoolean("varsler", false).commit()
        // Handlelista har fast adresse i den delte koden og kan ikke pekes mot prøveserveren. Her er det den ville husket fra sist.
        c.getSharedPreferences("handle-lager", android.content.Context.MODE_PRIVATE).edit().putString("buffer", """{"varer":[${listOf("Melk", "Brød", "Epler", "Kaffe").mapIndexed { i, t -> """{"id":"h$i","liste":"handle","tekst":"$t","done":false,"created_at":"2026-01-01T00:00:0$i+00:00","laget_av":"Tor"}""" }.joinToString(",")}],"oppdatert":${System.currentTimeMillis()}}""").commit()
        if (!Api.innlogget) thread { runCatching { runBlocking { Api.loggInn("prove@example.com", "oppdiktet") } }.onFailure { android.util.Log.w("no.sparhell.prove", "Innloggingen gikk ikke", it) } }.join(10_000)
        return true
    }
    override fun query(u: Uri, p: Array<out String>?, s: String?, a: Array<out String>?, o: String?) = null
    override fun getType(u: Uri) = null
    override fun insert(u: Uri, v: ContentValues?) = null
    override fun delete(u: Uri, s: String?, a: Array<out String>?) = 0
    override fun update(u: Uri, v: ContentValues?, s: String?, a: Array<out String>?) = 0
}
