package no.sparhell.e3

import android.content.Context
import no.sparhell.felles.visAngre

/** Alt hun gjør med lister og ønsker. Skjermene kaller bare disse, så det samme alltid skjer på samme måte. */
object Handling {
    private fun endreOnske(ctx: Context, id: String, f: (Onske) -> Onske) = Lager.endre(ctx) { d ->
        d.copy(onsker = d.onsker.map { if (it.id == id) { val n = f(it); if (n == it) it else n.copy(endret = stempel()) } else it })
    }

    /** Endrer et felt. Et nytt ønske lages først når hun har fylt inn noe, så en tom side ikke gir et tomt ønske. */
    fun sett(ctx: Context, id: String, listeId: String, f: (Onske) -> Onske) {
        if (Lager.last(ctx).onsker.any { it.id == id }) return endreOnske(ctx, id, f)
        val tomt = Onske(id, listeId)
        val n = f(tomt)
        if (n == tomt) return
        Lager.endre(ctx) { d -> val t = stempel(); d.copy(onsker = d.onsker + n.copy(opprettet = t, endret = t)) }
    }

    fun settDager(ctx: Context, id: String, listeId: String, dager: Int?) = sett(ctx, id, listeId) { o ->
        if (o.dager == dager) o else o.copy(dager = dager, dagerFra = dager?.let { Klokke.idag() })
    }

    fun settBilde(ctx: Context, id: String, jpeg: ByteArray?): Boolean {
        val bilde = jpeg?.let { Bilder.lagre(ctx, it) }
        if (bilde == null) { visAngre("Bildet kunne ikke leses. Prøv et annet.", null); return false }
        sett(ctx, id, Valg.liste(ctx)) { it.copy(bilde = bilde) }
        return true
    }

    fun fjernBilde(ctx: Context, o: Onske) {
        endreOnske(ctx, o.id) { it.copy(bilde = "") }
        visAngre("Bildet er fjernet") { endreOnske(ctx, o.id) { it.copy(bilde = o.bilde) } }
    }

    /** Hun har fått det. [belonning]: poengene trekkes fra langtidspoengene i Vaner. */
    fun fatt(ctx: Context, o: Onske, belonning: Boolean) {
        val pris = o.poeng.takeIf { belonning }
        val brukId = if (pris != null) nyId() else ""
        if (pris != null) Vaner.trekk(ctx, brukId, o.visNavn, pris)
        endreOnske(ctx, o.id) { it.copy(fatt = Klokke.idag(), brukId = brukId) }
        visAngre(if (pris != null) "Kos deg! $pris poeng brukt" else if (belonning) "Kos deg! Den er fortjent" else "Flyttet til Fått") { leggTilbake(ctx, o.id) }
    }

    /** Tilbake på lista. Ble det brukt poeng, får hun dem igjen. */
    fun leggTilbake(ctx: Context, id: String) {
        val o = Lager.last(ctx).onske(id) ?: return
        if (o.brukId.isNotEmpty()) Vaner.giTilbake(ctx, o.brukId, o.poeng ?: 0)
        endreOnske(ctx, id) { it.copy(fatt = null, brukId = "") }
    }

    fun slett(ctx: Context, o: Onske) {
        endreOnske(ctx, o.id) { it.copy(slettet = true) }
        visAngre("${o.visNavn} er slettet") { endreOnske(ctx, o.id) { it.copy(slettet = false) } }
    }

    // ---------- Lister ----------

    fun settListe(ctx: Context, id: String, navn: String) {
        if (navn.isBlank()) return
        Lager.endre(ctx) { d ->
            val f = d.lister.firstOrNull { it.id == id }
            when {
                f == null -> d.copy(lister = d.lister + Liste(id, navn.trim(), if (id == FORSTE_LISTE) 0 else (d.lister.maxOfOrNull { it.rekkefolge } ?: 0) + 1, stempel()))
                f.navn == navn.trim() && !f.slettet -> d
                else -> d.copy(lister = d.lister.map { if (it.id == id) it.copy(navn = navn.trim(), slettet = false, endret = stempel()) else it })
            }
        }
    }

    /** Sletter lista og ønskene i den. Angre tar alt tilbake. */
    fun slettListe(ctx: Context, l: Liste) {
        val ider = Lager.last(ctx).iListe(l.id).map { it.id }.toSet()
        fun sett(slettet: Boolean) = Lager.endre(ctx) { d ->
            val lister = if (d.lister.any { it.id == l.id }) d.lister else d.lister + l
            d.copy(lister = lister.map { if (it.id == l.id) it.copy(slettet = slettet, endret = stempel()) else it },
                onsker = d.onsker.map { if (it.id in ider) it.copy(slettet = slettet, endret = stempel()) else it })
        }
        sett(true)
        visAngre("${l.navn} er slettet") { sett(false) }
    }
}

/** Hvilken liste hun sist så på. Huskes på telefonen, så appen åpner der hun var. */
object Valg {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("valg", Context.MODE_PRIVATE)
    fun liste(ctx: Context): String {
        val l = Lager.last(ctx).aktiveLister; val v = prefs(ctx).getString("liste", null)
        return (l.firstOrNull { it.id == v } ?: l.first()).id
    }
    fun settListe(ctx: Context, id: String) { prefs(ctx).edit().putString("liste", id).apply() }
}
