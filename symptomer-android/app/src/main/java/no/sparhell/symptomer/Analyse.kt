package no.sparhell.symptomer

import android.content.Context
import android.content.Intent
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import androidx.core.content.FileProvider
import java.io.File
import java.time.Duration
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import no.sparhell.felles.Norsk

/**
 * Mønstre regnes ut på telefonen (gratis, ingen KI). Reglene (Tor 21.12.2026):
 * - Bare det loggen faktisk viser, med tallene funnet bygger på. Ingen diagnoser, ingen gjetting på årsak.
 * - For lite data: si det, og hvor mye som trengs.
 * - Gode dager teller like mye som dårlige: en dag regnes som «kjent» når hun har logget noe eller merket den som bra.
 */
object Analyse {
    const val NOK_DAGER = 20
    const val MIN_DAGER_MED = 4

    sealed interface Funn {
        val symptom: String
        /** «Hodepine oftere når du drakk under 1 l vann» – [med] av [antallMed] slike dager, ellers [uten] av [antallUten]. */
        data class Sammenheng(override val symptom: String, val tekst: String, val ikon: String, val med: Int, val antallMed: Int, val uten: Int, val antallUten: Int) : Funn
        data class Varighet(override val symptom: String, val tekst: String) : Funn
        data class Medisin(override val symptom: String, val hva: String, val hjalp: Int, val av: Int) : Funn
        /** «Hodepine: venstre side 4 av 6 ganger» – bare det hun har svart på i detaljene. */
        data class Hode(override val symptom: String, val tekst: String, val antall: Int, val av: Int) : Funn
        data class ForTidlig(override val symptom: String, val har: Int, val trenger: Int) : Funn
    }

    /** Dager i perioden hun har brukt appen (logget noe eller merket dagen som bra). */
    fun kjenteDager(d: Data, fra: LocalDate, til: LocalDate): List<LocalDate> =
        generateSequence(fra) { it.plusDays(1) }.takeWhile { !it.isAfter(til) }
            .filter { dag -> d.erBraDag(dag) || d.logget.any { it.start.dato() == dag } }.toList()

    private data class Faktor(val tekst: String, val ikon: String, val gjelder: (LocalDate) -> Boolean?)

    private fun faktorer(d: Data, fakta: (LocalDate) -> Dagsfakta): List<Faktor> = listOfNotNull(
        Faktor("når du drakk under 1 l vann", "vann") { dag -> fakta(dag).vannMl?.let { it < 1000 } },
        Faktor("når du drakk 4 kopper kaffe eller mer", "kaffe") { dag -> fakta(dag).kaffe?.let { it >= 4 } },
        Faktor("etter netter med under 6 timer søvn", "sovn") { dag -> fakta(dag).sovnMin?.let { it < 360 } },
        if (d.inn.syklusPa && d.aktiveMens().isNotEmpty()) Faktor("rundt mensstart (2 dager før til 2 dager etter)", "syklus") { dag ->
            d.aktiveMens().any { kotlin.math.abs(java.time.temporal.ChronoUnit.DAYS.between(it.start, dag)) <= 2 }
        } else null,
    )

    fun funn(d: Data, idag: LocalDate, fakta: (LocalDate) -> Dagsfakta = ::dagsfakta, dager: Long = 60): List<Funn> {
        val fra = idag.minusDays(dager - 1)
        val kjente = kjenteDager(d, fra, idag)
        val ut = mutableListOf<Funn>()
        for (s in d.aktive) {
            val hendelser = d.logget.filter { it.symptomId == s.id && !it.start.dato().isBefore(fra) }
            if (hendelser.isEmpty()) continue
            // Varighet bare for episoder hun selv har avsluttet med «Over» – og teksten sier det (bare det loggen viser).
            val varigheter = hendelser.mapNotNull { h -> h.slutt?.let { Duration.between(h.start, it).toMinutes() } }.filter { it > 0 }.sorted()
            if (s.type == Type.EPISODE && varigheter.size >= 3) {
                val median = varigheter[varigheter.size / 2]
                ut += Funn.Varighet(s.navn, "${s.navn} varer vanligvis ${varighetTekst(median)} (de ${varigheter.size} gangene du trykket Over)")
            }
            // Hodepine-detaljer (side, øye, sparklies): vises når minst tre logginger har noe valgt.
            if (hendelser.count { it.hodeDetaljer().isNotEmpty() } >= 3)
                hodeTelling(hendelser).forEach { (t, a, av) -> ut += Funn.Hode(s.navn, "${s.navn}: $t", a, av) }
            // Det hun tok, og om det hjalp.
            hendelser.filter { it.tatt.isNotBlank() && it.virket != null }.groupBy { it.tatt }.forEach { (hva, l) ->
                if (l.size >= 3) ut += Funn.Medisin(s.navn, hva, l.count { it.virket!! >= 1 }, l.size)
            }
            // Sammenhenger: krever nok kjente dager.
            if (kjente.size < NOK_DAGER) { ut += Funn.ForTidlig(s.navn, kjente.size, NOK_DAGER); continue }
            val plageDager = hendelser.map { it.start.dato() }.toSet()
            for (f in faktorer(d, fakta)) {
                val vurdert = kjente.mapNotNull { dag -> f.gjelder(dag)?.let { dag to it } }
                val med = vurdert.filter { it.second }.map { it.first }
                val uten = vurdert.filter { !it.second }.map { it.first }
                if (med.size < MIN_DAGER_MED || uten.size < MIN_DAGER_MED) continue
                val a = med.count { it in plageDager }; val b = uten.count { it in plageDager }
                val pa = a.toDouble() / med.size; val pb = b.toDouble() / uten.size
                if (pa - pb >= 0.25 && pa >= 1.5 * pb) ut += Funn.Sammenheng(s.navn, "${s.navn} oftere ${f.tekst}", f.ikon, a, med.size, b, uten.size)
            }
        }
        return ut
    }

    /** Hodepine-detaljene talt opp: [hva] hvor mange ganger av [av]. Tomt når ingen detaljer er valgt. */
    fun hodeTelling(l: List<Hendelse>): List<Triple<String, Int, Int>> {
        val ut = mutableListOf<Triple<String, Int, Int>>()
        SIDE_HODE.forEach { si -> l.count { it.hodeSide == si }.let { if (it > 0) ut += Triple(if (si == "Begge") "begge sider" else "${si.lowercase()} side", it, l.size) } }
        l.count { it.ondtOye }.let { if (it > 0) ut += Triple("vondt i øyet", it, l.size) }
        l.count { it.ondtRundtOye }.let { if (it > 0) ut += Triple("vondt rundt øyet", it, l.size) }
        l.count { it.sparklies }.let { if (it > 0) ut += Triple("sparklies", it, l.size) }
        return ut
    }

    fun hodeTall(l: List<Hendelse>): List<String> = hodeTelling(l).map { (t, a, av) -> "Hodepinedetaljer: $t $a av $av ganger." }

    fun varighetTekst(min: Long): String = when {
        min < 60 -> "$min min"
        min < 120 -> "rundt 1 time"
        min < 48 * 60 -> "rundt ${(min + 30) / 60} timer"
        else -> "rundt ${(min + 720) / 1440} døgn"
    }
}

/** PDF til legen: oversikt over valgt periode, så legetimen får et ordentlig grunnlag. */
object Rapport {
    private val dato = DateTimeFormatter.ofPattern("d. MMM yyyy", Norsk)
    private val tid = DateTimeFormatter.ofPattern("d.M. HH:mm", Norsk)

    /** Mensstartene som står i PDF-en: de rettede datoene, innenfor perioden. */
    fun mensstarter(d: Data, fra: LocalDate, til: LocalDate) = d.aktiveMens().filter { !it.start.isBefore(fra) && !it.start.isAfter(til) }

    fun lag(ctx: Context, d: Data, fra: LocalDate, til: LocalDate): File {
        val doc = PdfDocument()
        val tittel = Paint().apply { textSize = 18f; isFakeBoldText = true }
        val over = Paint().apply { textSize = 13f; isFakeBoldText = true }
        val vanlig = Paint().apply { textSize = 10.5f }
        var side = 0
        var p = doc.startPage(PdfDocument.PageInfo.Builder(595, 842, ++side).create())
        var y = 50f
        // Lange linjer brytes ved ordskifte innenfor margen, så ingenting forsvinner over sidekanten (gk 21.12.2026).
        fun linje(tekst: String, paint: Paint = vanlig, luft: Float = 15f) {
            val bredde = 595f - 80f
            val linjer = mutableListOf<String>()
            var naa = ""
            tekst.split(" ").forEach { ord ->
                val forsok = if (naa.isEmpty()) ord else "$naa $ord"
                if (paint.measureText(forsok) <= bredde || naa.isEmpty()) naa = forsok else { linjer += naa; naa = "    $ord" }
            }
            linjer += naa
            linjer.forEachIndexed { i, l ->
                if (y > 800) { doc.finishPage(p); p = doc.startPage(PdfDocument.PageInfo.Builder(595, 842, ++side).create()); y = 50f }
                p.canvas.drawText(l, 40f, y, paint); y += if (i == linjer.lastIndex) luft else paint.textSize + 3f
            }
        }
        linje("Symptomlogg ${fra.format(dato)} – ${til.format(dato)}", tittel, 26f)
        val iPerioden = d.logget.filter { !it.start.dato().isBefore(fra) && !it.start.dato().isAfter(til) }
        val kjente = Analyse.kjenteDager(d, fra, til)
        linje("Logget på ${kjente.size} dager, merket ${kjente.count { d.erBraDag(it) }} dager som gode.", vanlig, 22f)
        for (s in d.aktive) {
            val l = iPerioden.filter { it.symptomId == s.id }
            if (l.isEmpty()) continue
            linje(s.navn + if (s.type == Type.FAST) " (fast plage, vanlig nivå ${s.vanlig})" else "", over, 18f)
            linje("${l.size} logginger på ${l.map { it.start.dato() }.toSet().size} dager. Snittstyrke ${"%.1f".format(l.map { it.topp }.average())} av 10, høyeste ${l.maxOf { it.topp }}.")
            val v = l.mapNotNull { h -> h.slutt?.let { Duration.between(h.start, it).toMinutes() } }.filter { it > 0 }.sorted()
            if (v.isNotEmpty()) linje("Varighet: vanligvis ${Analyse.varighetTekst(v[v.size / 2])}, lengst ${Analyse.varighetTekst(v.last())}.")
            l.filter { it.tatt.isNotBlank() }.groupBy { it.tatt }.forEach { (hva, x) ->
                val svart = x.filter { it.virket != null }
                linje("Tok $hva ${x.size} ganger" + if (svart.isNotEmpty()) ", hjalp ${svart.count { it.virket!! >= 1 }} av ${svart.size}." else ".")
            }
            for (t in Analyse.hodeTall(l)) linje(t)
            if (s.fysioPerUke > 0) linje("Fysioøvelser: ${d.fysio.count { !it.slettet && it.symptomId == s.id && !it.tid.dato().isBefore(fra) && !it.tid.dato().isAfter(til) }} ganger (mål ${s.fysioPerUke} i uka).")
            y += 8f
        }
        if (d.inn.syklusPa) {
            val m = mensstarter(d, fra, til)
            if (m.isNotEmpty()) { linje("Mensstart", over, 18f); linje(m.joinToString(", ") { it.start.format(dato) }); y += 8f }
        }
        linje("Alle logginger", over, 18f)
        iPerioden.sortedBy { it.start }.forEach { h ->
            val navn = d.symptom(h.symptomId)?.navn ?: "?"
            val ekstra = listOfNotNull(h.sted.takeIf { it.isNotBlank() }, h.hodeDetaljer().takeIf { it.isNotEmpty() }?.joinToString(", "), h.tatt.takeIf { it.isNotBlank() }?.let { "tok $it" },
                h.slutt?.takeIf { it.isAfter(h.start) }?.let { "varte ${Analyse.varighetTekst(Duration.between(h.start, it).toMinutes())}" },
                h.utlosere.takeIf { it.isNotEmpty() }?.joinToString(", "), h.notat.takeIf { it.isNotBlank() }).joinToString(" · ")
            linje("${h.start.atZone(Klokke.sone).format(tid)}  $navn ${h.topp}" + if (ekstra.isNotBlank()) "  ($ekstra)" else "")
        }
        y += 10f
        linje("Laget av appen Symptomer. Oversikten er hennes egen logg, ikke en medisinsk vurdering.", vanlig)
        doc.finishPage(p)
        val mappe = File(ctx.cacheDir, "rapporter").apply { mkdirs() }
        val fil = File(mappe, "Symptomlogg $fra til $til.pdf")
        fil.outputStream().use { doc.writeTo(it) }
        doc.close()
        return fil
    }

    fun del(ctx: Context, fil: File) {
        val uri = FileProvider.getUriForFile(ctx, "${ctx.packageName}.filer", fil)
        val send = Intent(Intent.ACTION_SEND).setType("application/pdf").putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        ctx.startActivity(Intent.createChooser(send, "Del symptomloggen").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}
