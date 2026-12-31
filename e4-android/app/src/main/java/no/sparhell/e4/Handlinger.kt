package no.sparhell.e4

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import no.sparhell.felles.visAngre
import java.time.LocalDate

/** Det hun har skrevet i et nytt beløp. Blir liggende hvis arket lukkes ved et uhell, og tømmes når hun lagrer eller avbryter. */
data class Kladd(val slag: Slag = Slag.UTGIFT, val belop: String = "", val kategoriId: String = "", val dato: LocalDate? = null, val notat: String = "")

/** Alt hun gjør i appen. Ingen bekreftelsesbokser: handlingen gjøres med en gang, og angre-boblen kan sette den tilbake. */
object Handling {
    val kladd = MutableStateFlow(Kladd())

    /** Finnes ikke kategorien ennå, er den et av forslagene: da lages den først nå, når hun faktisk bruker den. */
    private fun Data.medKategori(id: String): Data {
        if (id.isBlank() || kategori(id) != null) return this
        val f = FORSLAG.firstOrNull { it.id == id } ?: return this
        return copy(kategorier = kategorier.filter { it.id != id } + f.copy(rekkefolge = nesteplass(f.slag), endret = stempel()))
    }

    private fun Data.nesteplass(slag: Slag) = (aktive(slag).maxOfOrNull { it.rekkefolge } ?: -1) + 1

    fun nyPost(ctx: Context, slag: Slag, belop: Long, kategoriId: String, dato: LocalDate, notat: String): String {
        val p = Post(nyId(), slag, belop, kategoriId, dato, notat.trim(), stempel())
        Lager.endre(ctx) { d -> d.medKategori(kategoriId).let { it.copy(poster = it.poster + p) } }
        visAngre("${if (slag == Slag.INNTEKT) "Inntekt" else "Utgift"} på ${kr(belop)} lagret") { settSlettet(ctx, p.id, true) }
        return p.id
    }

    fun endrePost(ctx: Context, id: String, f: (Post) -> Post) = Lager.endre(ctx) { d ->
        val foer = d.poster.firstOrNull { it.id == id } ?: return@endre d
        val n = f(foer)
        if (n == foer) d else d.medKategori(n.kategoriId).let { m -> m.copy(poster = m.poster.map { if (it.id == id) n.copy(endret = stempel()) else it }) }
    }

    private fun settSlettet(ctx: Context, id: String, slettet: Boolean) = endrePost(ctx, id) { it.copy(slettet = slettet) }

    fun slettPost(ctx: Context, id: String) {
        settSlettet(ctx, id, true)
        visAngre("Beløpet er slettet") { settSlettet(ctx, id, false) }
    }

    /** Ny kategori. Har hun alt en med samme navn, brukes den. Gir id-en. */
    fun nyKategori(ctx: Context, navn: String, slag: Slag, ramme: Long = 0): String {
        val n = navn.trim()
        Lager.last(ctx).aktive(slag).firstOrNull { it.navn.equals(n, ignoreCase = true) }?.let { k ->
            if (ramme > 0) endreKategori(ctx, k.id) { it.copy(ramme = ramme) }
            return k.id
        }
        val id = FORSLAG.firstOrNull { it.slag == slag && it.navn.equals(n, ignoreCase = true) }?.id?.takeIf { Lager.last(ctx).kategori(it) == null } ?: nyId()
        Lager.endre(ctx) { d -> d.copy(kategorier = d.kategorier.filter { it.id != id } + Kategori(id, n, slag, if (slag == Slag.UTGIFT) ramme else 0, d.nesteplass(slag), stempel())) }
        return id
    }

    fun endreKategori(ctx: Context, id: String, f: (Kategori) -> Kategori) = Lager.endre(ctx) { d ->
        d.copy(kategorier = d.kategorier.map { if (it.id != id) it else { val n = f(it); if (n == it) it else n.copy(endret = stempel()) } })
    }

    /** Beløpene i kategorien blir stående, som «Uten kategori», og får den tilbake når hun angrer. */
    fun slettKategori(ctx: Context, k: Kategori) {
        endreKategori(ctx, k.id) { it.copy(slettet = true) }
        visAngre("${k.navn} er fjernet. Beløpene er beholdt.") { endreKategori(ctx, k.id) { it.copy(slettet = false) } }
    }

    // ---------- Kontoer ----------

    /** Ny konto. Gir id-en. */
    fun nyKonto(ctx: Context, navn: String, type: KontoType, saldo: Long = 0): String {
        val id = nyId()
        Lager.endre(ctx) { d -> d.copy(kontoer = d.kontoer + Konto(id, navn.trim(), type, saldo, (d.kontoer(type).maxOfOrNull { it.rekkefolge } ?: -1) + 1, stempel())) }
        return id
    }

    fun endreKonto(ctx: Context, id: String, f: (Konto) -> Konto) = Lager.endre(ctx) { d ->
        d.copy(kontoer = d.kontoer.map { if (it.id != id) it else { val n = f(it); if (n == it) it else n.copy(endret = stempel()) } })
    }

    fun slettKonto(ctx: Context, k: Konto) {
        endreKonto(ctx, k.id) { it.copy(slettet = true) }
        visAngre("${k.navn} er slettet") { endreKonto(ctx, k.id) { it.copy(slettet = false) } }
    }
}
