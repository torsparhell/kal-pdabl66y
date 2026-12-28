package no.sparhell.e1

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import no.sparhell.felles.visAngre
import java.time.Instant
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Hvem som bruker appen nå, og valgene som bare gjelder denne telefonen. */
object Valg {
    val person = MutableStateFlow<String?>(null)
    val mork = MutableStateFlow(false)
    val varselKl = MutableStateFlow<Int?>(null)
    private fun p(ctx: Context) = ctx.getSharedPreferences("gjory", Context.MODE_PRIVATE)
    fun last(ctx: Context) {
        person.value = p(ctx).getString("person", null); mork.value = p(ctx).getBoolean("mork", false)
        varselKl.value = p(ctx).getInt("varsel", -1).takeIf { it >= 0 }
    }
    fun settPerson(ctx: Context, id: String) { p(ctx).edit().putString("person", id).apply(); person.value = id }
    fun settMork(ctx: Context, v: Boolean) { p(ctx).edit().putBoolean("mork", v).apply(); mork.value = v }
    fun settVarsel(ctx: Context, time: Int?) { p(ctx).edit().putInt("varsel", time ?: -1).apply(); varselKl.value = time; if (time == null) Paminnelse.stopp(ctx) else Paminnelse.planlegg(ctx, time) }
    fun glem(ctx: Context) { p(ctx).edit().remove("person").apply(); person.value = null }
    fun hvem(d: Data): String = person.value?.takeIf { d.person(it) != null } ?: d.megSelv ?: d.personer.firstOrNull()?.id ?: ""
}

/** Alt som kan gjøres. Handlingen skjer med en gang, og boblen nederst kan angre den. */
object Handling {
    fun gjort(ctx: Context, oppgaveId: String, dag: LocalDate? = null) {
        val d = Lager.last(ctx); val o = d.oppgave(oppgaveId) ?: return
        val person = Valg.hvem(d); if (person.isEmpty()) return
        val idag = Klokke.idag()
        val tid: Instant = if (dag == null || dag == idag) Klokke.naa() else dag.atTime(12, 0).atZone(Klokke.sone).toInstant()
        val nyest = d.gjort(o.id).none { it.tid.isAfter(tid) }
        val g = Gjort(nyId(), o.id, person, tid, o.innsats)
        Lager.lagre(ctx, g, if (nyest) o.copy(forfall = null, forfallSatt = null, pauseSiden = null, tur = d.nesteTur(o, person)) else o)
        visAngre("${o.navn} er gjort") { Lager.slett(ctx, g, naa(ctx, o.id)?.copy(forfall = o.forfall, forfallSatt = o.forfallSatt, pauseSiden = o.pauseSiden, tur = o.tur) ?: o) }
    }

    private fun naa(ctx: Context, id: String) = Lager.last(ctx).oppgave(id)

    fun slettGjort(ctx: Context, g: Gjort) {
        val o = naa(ctx, g.oppgaveId) ?: return
        // Var det den siste gangen, er turen tilbake hos den som ble krysset av.
        val siste = Lager.last(ctx).gjort(o.id).firstOrNull()?.id == g.id
        Lager.slett(ctx, g, if (siste && o.paOmgang) o.copy(tur = g.person) else o)
        visAngre("Tatt bort fra historikken") { naa(ctx, o.id)?.let { Lager.lagre(ctx, g, it.copy(tur = o.tur)) } }
    }

    fun pause(ctx: Context, id: String) {
        val d = Lager.last(ctx); val o = d.oppgave(id) ?: return
        val idag = Klokke.idag()
        // Dagene på pause legges til fristen, så oppgaven fortsetter der den slapp.
        val ny = if (o.pauseSiden == null) o.copy(pauseSiden = idag)
            else if (o.type != FAST) o.copy(pauseSiden = null)
            else o.copy(pauseSiden = null, forfallSatt = idag, forfall = idag.plusDays(ChronoUnit.DAYS.between(o.pauseSiden, d.frist(o.copy(maneder = null), o.pauseSiden, ferieFor = o.pauseSiden))))
        Lager.lagre(ctx, ny)
        visAngre(if (ny.pauseSiden != null) "${o.navn} er på pause" else "${o.navn} er i gang igjen") { naa(ctx, id)?.let { Lager.lagre(ctx, it.copy(pauseSiden = o.pauseSiden, forfall = o.forfall, forfallSatt = o.forfallSatt)) } }
    }

    fun trengsNaa(ctx: Context, id: String) {
        val o = naa(ctx, id) ?: return
        Lager.lagre(ctx, o.copy(forfall = Klokke.idag(), forfallSatt = Klokke.idag(), pauseSiden = null))
        visAngre("${o.navn} bør gjøres nå") { naa(ctx, id)?.let { Lager.lagre(ctx, it.copy(forfall = o.forfall, forfallSatt = o.forfallSatt, pauseSiden = o.pauseSiden)) } }
    }

    /** Endrer en oppgave og lagrer med en gang. Et nytt intervall regnes fra sist gjort, så en gammel frist ikke blir hengende. */
    fun endre(ctx: Context, id: String, f: (Oppgave) -> Oppgave) {
        val foer = naa(ctx, id) ?: return
        var ny = f(foer)
        if (ny == foer) return
        if ((ny.dager != foer.dager || ny.type != foer.type || (ny.type == FASTE && ny.maneder != foer.maneder)) && Lager.last(ctx).gjort(id).isNotEmpty()) ny = ny.copy(forfall = null, forfallSatt = null)
        if (ny.paOmgang && (ny.tur == null || (ny.hvem.isNotEmpty() && ny.tur !in ny.hvem))) ny = ny.copy(tur = ny.hvem.firstOrNull() ?: Valg.hvem(Lager.last(ctx)))
        if (!ny.paOmgang) ny = ny.copy(tur = null)
        Lager.lagre(ctx, ny)
    }

    fun nyOppgave(ctx: Context, romId: String): String {
        val o = Oppgave(nyId(), romId, "Ny oppgave", forfall = Klokke.idag(), forfallSatt = Klokke.idag())
        Lager.lagre(ctx, o); visAngre("Ny oppgave er laget") { Lager.slett(ctx, o) }
        return o.id
    }
    fun arkiver(ctx: Context, id: String, v: Boolean) {
        val o = naa(ctx, id) ?: return
        Lager.lagre(ctx, o.copy(arkivert = v))
        if (!v) endreRom(ctx, o.romId) { it.copy(arkivert = false) }   // ellers vises den ingen steder
        visAngre(if (v) "${o.navn} er arkivert" else "${o.navn} er hentet tilbake") { naa(ctx, id)?.let { Lager.lagre(ctx, it.copy(arkivert = !v)) } }
    }
    fun slettOppgave(ctx: Context, id: String) {
        val d = Lager.last(ctx); val o = d.oppgave(id) ?: return; val h = d.gjort(id)
        Lager.slett(ctx, o); visAngre("${o.navn} er slettet") { Lager.gjenopprett(ctx, o, h) }
    }
    fun nyttRom(ctx: Context): String {
        val d = Lager.last(ctx); val r = Rom(nyId(), "Nytt rom", "annet", (d.rom.maxOfOrNull { it.rekkefolge } ?: 0) + 1)
        Lager.lagre(ctx, r); visAngre("Nytt rom er laget") { if (Lager.last(ctx).oppgaver.none { it.romId == r.id }) Lager.slett(ctx, r) else endreRom(ctx, r.id) { it.copy(arkivert = true) } }
        return r.id
    }
    fun arkiverRom(ctx: Context, r: Rom, v: Boolean) {
        endreRom(ctx, r.id) { it.copy(arkivert = v) }
        visAngre(if (v) "${r.navn} er arkivert" else "${r.navn} er hentet tilbake") { endreRom(ctx, r.id) { it.copy(arkivert = !v) } }
    }
    fun endreRom(ctx: Context, id: String, f: (Rom) -> Rom) { val r = Lager.last(ctx).rom.firstOrNull { it.id == id } ?: return; f(r).let { if (it != r) Lager.lagre(ctx, it) } }
}
