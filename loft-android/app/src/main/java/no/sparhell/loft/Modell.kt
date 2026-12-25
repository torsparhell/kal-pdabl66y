package no.sparhell.loft

import no.sparhell.felles.*
import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.IsoFields
import java.util.Locale
import java.util.UUID

val Norsk: Locale = Locale.forLanguageTag("nb-NO")

/** Hva en øvelse måles i. */
enum class Maal(val tekst: String) { KG_REPS("kg × reps"), TID("Tid"), REPS("Reps") }

data class Ovelse(
    val id: String = UUID.randomUUID().toString(),
    val navn: String,
    val gruppe: String = "",
    val utstyr: String = "",
    val maal: Maal = Maal.KG_REPS,
    val slettet: Boolean = false,
)

/** Ett sett: kg og reps (eller sekunder for tidsøvelser). */
data class Sett(val kg: Double = 0.0, val reps: Int = 0, val sek: Int = 0, val ferdig: Boolean = false)

data class OktOvelse(val ovelseId: String, val sett: List<Sett> = listOf(Sett()))

/** En treningsøkt. [slutt] er null så lenge økta pågår. */
data class Okt(
    val id: String = UUID.randomUUID().toString(),
    val start: String = Instant.now().toString(),
    val slutt: String? = null,
    val ovelser: List<OktOvelse> = emptyList(),
    val slettet: Boolean = false,
    val navn: String = "",
) {
    /** Navnet hun har gitt økta, ellers etter tid på dagen («Ettermiddagsøkt»). */
    val visningsnavn: String get() = navn.ifBlank {
        val t = runCatching { Instant.parse(start).atZone(ZoneId.systemDefault()).hour }.getOrDefault(12)
        when { t < 10 -> "Morgenøkt"; t < 13 -> "Formiddagsøkt"; t < 18 -> "Ettermiddagsøkt"; else -> "Kveldsøkt" }
    }
    val dato: LocalDate get() = runCatching { Instant.parse(start).atZone(ZoneId.systemDefault()).toLocalDate() }.getOrDefault(LocalDate.now())
    val aktiv get() = slutt == null && !slettet
}

/** En bygd økt som venter: navn og øvelser med planlagte sett (kg og reps). Startes fra fanen «Økter». */
data class Mal(
    val id: String = UUID.randomUUID().toString(),
    val navn: String = "",
    val ovelser: List<OktOvelse> = emptyList(),
    val slettet: Boolean = false,
)

/** De seks spillmodusene. Hver kan slås av i Innstillinger › Feiring. */
data class Feiring(
    val konfetti: Boolean = true,
    val rekke: Boolean = true,
    val xp: Boolean = true,
    val merker: Boolean = true,
    val elefant: Boolean = true,
    val ring: Boolean = true,
)

data class Innst(val feiring: Feiring = Feiring(), val ukesmaal: Int = 3, val hviletid: Int = 90)

data class Data(
    val ovelser: List<Ovelse> = Standardovelser,
    val okter: List<Okt> = emptyList(),
    val innst: Innst = Innst(),
    /** Når hver post sist ble endret (o:<id>, k:<id>, i), så flettingen mellom telefoner vet hva som er nyest. */
    val tider: Map<String, String> = emptyMap(),
    val maler: List<Mal> = emptyList(),
) {
    val synligeMaler get() = maler.filterNot { it.slettet }
    val synligeOvelser get() = ovelser.filterNot { it.slettet }.sortedBy { it.navn.lowercase(Norsk) }
    val ferdigeOkter get() = okter.filter { !it.slettet && it.slutt != null }.sortedBy { it.start }
    val aktivOkt get() = okter.firstOrNull { it.aktiv }
    fun ovelse(id: String) = ovelser.firstOrNull { it.id == id }
}

val Standardovelser: List<Ovelse> = listOf(
    Ovelse("std-knebøy", "Knebøy", "Bein", "Stang"),
    Ovelse("std-marklof", "Markløft", "Rygg", "Stang"),
    Ovelse("std-benkpress", "Benkpress", "Bryst", "Stang"),
    Ovelse("std-skulderpress", "Skulderpress", "Skuldre", "Manualer"),
    Ovelse("std-roing", "Roing", "Rygg", "Manualer"),
    Ovelse("std-hipthrust", "Hip thrust", "Sete", "Stang"),
    Ovelse("std-utfall", "Utfall", "Bein", "Manualer"),
    Ovelse("std-nedtrekk", "Nedtrekk", "Rygg", "Maskin"),
)

val Muskelgrupper = listOf("Bein", "Sete", "Rygg", "Bryst", "Skuldre", "Armer", "Mage", "Hele kroppen")
val Utstyr = listOf("Stang", "Manualer", "Kettlebell", "Maskin", "Kabel", "Strikk", "Kroppsvekt")

/** Filnavnet til illustrasjonen: små bokstaver, æ→ae ø→o å→a, alt annet enn a–z og 0–9 blir «-». */
fun slug(navn: String): String = navn.lowercase(Norsk)
    .replace("æ", "ae").replace("ø", "o").replace("å", "a")
    .replace(Regex("[^a-z0-9]+"), "-").trim('-')

fun kgTekst(kg: Double): String =
    if (kg % 1.0 == 0.0) kg.toLong().toString() else String.format(Norsk, "%.2f", kg).trimEnd('0').trimEnd(',')

fun tonnTekst(kg: Double): String =
    if (kg >= 1000) String.format(Norsk, "%.1f t", kg / 1000) else "${kgTekst(kg)} kg"

/** Epley: estimert 1RM ut fra kg og reps. */
fun ettRm(kg: Double, reps: Int): Double = if (reps <= 1) kg else kg * (1 + reps / 30.0)

fun Sett.volum(): Double = kg * reps

object Lager {
    private val _data = MutableStateFlow<Data?>(null)
    val data: StateFlow<Data?> = _data

    private fun fil(ctx: Context): File? = Konto.id(ctx)?.let { File(ctx.filesDir, "loft-$it.json") }

    @Synchronized fun nullstill() { _data.value = null }

    @Synchronized
    fun last(ctx: Context): Data {
        _data.value?.let { return it }
        val f = fil(ctx) ?: return Data()
        val d = if (f.exists()) runCatching { fraJson(JSONObject(f.readText())) }.getOrElse {
            runCatching { f.copyTo(File(ctx.filesDir, f.name + ".bad"), overwrite = true) }
            // Glem hva som sist var likt i kontoen: ellers trodde synken at telefonen var à jour, og la den tomme utgaven over kontoen (22.12.2026).
            Konto.id(ctx)?.let { id -> Sky.glem(ctx, id); Sky.slettGrunn(ctx, id) }
            Data()
        } else Data()
        _data.value = d
        return d
    }

    @Synchronized
    private fun skriv(ctx: Context, d: Data) {
        _data.value = d
        val f = fil(ctx) ?: return
        val tmp = File(ctx.filesDir, f.name + ".tmp")
        tmp.writeText(tilJson(d).toString())
        if (!tmp.renameTo(f)) { tmp.copyTo(f, overwrite = true); tmp.delete() }
    }

    fun flettInn(ctx: Context, ny: (Data) -> Data): Data = synchronized(this) { val d = ny(last(ctx)); skriv(ctx, d); d }

    fun erstatt(ctx: Context, d: Data) = skriv(ctx, d)

    /** Alle endringer går hit: tidsstemples, lagres på telefonen og sendes til kontoen. */
    fun endre(ctx: Context, endring: (Data) -> Data) {
        synchronized(this) { val g = last(ctx); skriv(ctx, stemple(g, endring(g))) }
        Sky.planleggPush(ctx)
    }

    fun stemple(g: Data, n: Data): Data {
        val naa = Instant.now().toString()
        val t = n.tider.toMutableMap()
        val go = g.ovelser.associateBy { it.id }; val no = n.ovelser.associateBy { it.id }
        (go.keys + no.keys).forEach { if (go[it] != no[it]) t["o:$it"] = naa }
        val gk = g.okter.associateBy { it.id }; val nk = n.okter.associateBy { it.id }
        (gk.keys + nk.keys).forEach { if (gk[it] != nk[it]) t["k:$it"] = naa }
        val gm = g.maler.associateBy { it.id }; val nm = n.maler.associateBy { it.id }
        (gm.keys + nm.keys).forEach { if (gm[it] != nm[it]) t["m:$it"] = naa }
        if (g.innst != n.innst) t["i"] = naa
        return n.copy(tider = t)
    }

    // ---------- Øvelser ----------
    fun lagreOvelse(ctx: Context, o: Ovelse) = endre(ctx) { d ->
        d.copy(ovelser = if (d.ovelser.any { it.id == o.id }) d.ovelser.map { if (it.id == o.id) o else it } else d.ovelser + o)
    }
    fun settSlettet(ctx: Context, id: String, slettet: Boolean) = endre(ctx) { d ->
        d.copy(ovelser = d.ovelser.map { if (it.id == id) it.copy(slettet = slettet) else it })
    }

    // ---------- Økter ----------
    /** Starter en ny økt – tom, eller med de samme øvelsene som [fra] («Gjenta»). Pågår det allerede en, fortsetter den. */
    fun startOkt(ctx: Context, fra: Okt? = null): String {
        last(ctx).aktivOkt?.let { return it.id }
        val ny = Okt(navn = fra?.navn ?: "", ovelser = fra?.ovelser?.map { o -> OktOvelse(o.ovelseId, o.sett.map { Sett() }.ifEmpty { listOf(Sett()) }) } ?: emptyList())
        endre(ctx) { d -> d.copy(okter = d.okter + ny) }
        return ny.id
    }
    /** Starter en ny økt fra en bygd økt, med de planlagte kg og reps ferdig utfylt (ikke avhaket). Null hvis en økt allerede pågår. */
    fun startMal(ctx: Context, mal: Mal): String? {
        if (last(ctx).aktivOkt != null) return null
        val ny = Okt(navn = mal.navn, ovelser = mal.ovelser.map { o -> OktOvelse(o.ovelseId, o.sett.map { it.copy(ferdig = false) }.ifEmpty { listOf(Sett()) }) })
        endre(ctx) { d -> d.copy(okter = d.okter + ny) }
        return ny.id
    }
    /** Lagrer en økt hun legger inn i etterkant (ny eller endret). Alle sett med innhold regnes som gjennomført. */
    fun lagreGjennomfort(ctx: Context, okt: Okt) = endre(ctx) { d ->
        d.copy(okter = if (d.okter.any { it.id == okt.id }) d.okter.map { if (it.id == okt.id) okt else it } else d.okter + okt)
    }
    fun lagreMal(ctx: Context, m: Mal) = endre(ctx) { d ->
        d.copy(maler = if (d.maler.any { it.id == m.id }) d.maler.map { if (it.id == m.id) m else it } else d.maler + m)
    }
    fun settMalSlettet(ctx: Context, id: String, slettet: Boolean) = endre(ctx) { d ->
        d.copy(maler = d.maler.map { if (it.id == id) it.copy(slettet = slettet) else it })
    }
    fun endreOkt(ctx: Context, id: String, f: (Okt) -> Okt) = endre(ctx) { d -> d.copy(okter = d.okter.map { if (it.id == id) f(it) else it }) }
    fun leggTilOvelse(ctx: Context, oktId: String, ovelseId: String) = endreOkt(ctx, oktId) { k ->
        val forrige = sisteSett(last(ctx), ovelseId, oktId)
        // Like mange tomme sett som sist; «Forrige» står ved siden av og brukes hvis hun haker av uten å skrive.
        val sett = if (forrige.isNotEmpty()) forrige.map { Sett() } else listOf(Sett())
        k.copy(ovelser = k.ovelser + OktOvelse(ovelseId, sett))
    }
    fun ferdigOkt(ctx: Context, id: String) = endreOkt(ctx, id) { k ->
        // Tomme øvelser og sett som aldri ble hakt av tas ikke med i historikken.
        k.copy(slutt = Instant.now().toString(), ovelser = k.ovelser.map { o -> o.copy(sett = o.sett.filter { it.ferdig }) }.filter { it.sett.isNotEmpty() })
    }
    fun settOktSlettet(ctx: Context, id: String, slettet: Boolean) = endreOkt(ctx, id) { it.copy(slettet = slettet) }

    fun endreInnst(ctx: Context, f: (Innst) -> Innst) = endre(ctx) { d -> d.copy(innst = f(d.innst)) }

    // ---------- JSON ----------
    fun tilJson(d: Data): JSONObject = JSONObject().apply {
        put("versjon", 1)
        put("ovelser", JSONArray().apply {
            d.ovelser.forEach { o ->
                put(JSONObject().put("id", o.id).put("navn", o.navn).put("gruppe", o.gruppe).put("utstyr", o.utstyr)
                    .put("maal", o.maal.name).put("slettet", o.slettet))
            }
        })
        put("maler", JSONArray().apply {
            d.maler.forEach { m -> put(JSONObject().put("id", m.id).put("navn", m.navn).put("slettet", m.slettet).put("ovelser", ovelserJson(m.ovelser))) }
        })
        put("okter", JSONArray().apply {
            d.okter.forEach { k ->
                put(JSONObject().put("id", k.id).put("start", k.start).put("slutt", k.slutt ?: JSONObject.NULL).put("slettet", k.slettet).put("navn", k.navn)
                    .put("ovelser", JSONArray().apply {
                        k.ovelser.forEach { o ->
                            put(JSONObject().put("ovelse", o.ovelseId).put("sett", JSONArray().apply {
                                o.sett.forEach { s -> put(JSONObject().put("kg", s.kg).put("reps", s.reps).put("sek", s.sek).put("ferdig", s.ferdig)) }
                            }))
                        }
                    }))
            }
        })
        val f = d.innst.feiring
        put("innst", JSONObject().put("ukesmaal", d.innst.ukesmaal).put("hviletid", d.innst.hviletid).put("feiring", JSONObject()
            .put("konfetti", f.konfetti).put("rekke", f.rekke).put("xp", f.xp).put("merker", f.merker).put("elefant", f.elefant).put("ring", f.ring)))
        put("tider", JSONObject(d.tider))
    }

    fun ovelserJson(l: List<OktOvelse>) = JSONArray().apply {
        l.forEach { o ->
            put(JSONObject().put("ovelse", o.ovelseId).put("sett", JSONArray().apply {
                o.sett.forEach { s -> put(JSONObject().put("kg", s.kg).put("reps", s.reps).put("sek", s.sek).put("ferdig", s.ferdig)) }
            }))
        }
    }

    fun ovelserFraJson(oo: JSONArray?): List<OktOvelse> {
        oo ?: return emptyList()
        return (0 until oo.length()).map { j ->
            val y = oo.getJSONObject(j)
            val ss = y.optJSONArray("sett") ?: JSONArray()
            OktOvelse(y.optString("ovelse"), (0 until ss.length()).map { k ->
                val z = ss.getJSONObject(k)
                Sett(z.optDouble("kg", 0.0), z.optInt("reps"), z.optInt("sek"), z.optBoolean("ferdig"))
            })
        }
    }

    fun fraJson(o: JSONObject): Data {
        val ov = o.optJSONArray("ovelser")
        val ovelser = if (ov == null) Standardovelser else (0 until ov.length()).map { i ->
            val x = ov.getJSONObject(i)
            Ovelse(x.getString("id"), x.optString("navn"), x.optString("gruppe"), x.optString("utstyr"),
                Maal.entries.firstOrNull { it.name == x.optString("maal") } ?: Maal.KG_REPS, x.optBoolean("slettet"))
        }
        val ok = o.optJSONArray("okter") ?: JSONArray()
        val okter = (0 until ok.length()).map { i ->
            val x = ok.getJSONObject(i)
            val oo = x.optJSONArray("ovelser") ?: JSONArray()
            Okt(
                x.getString("id"), x.optString("start"), x.optString("slutt").takeIf { !x.isNull("slutt") && it.isNotBlank() },
                (0 until oo.length()).map { j ->
                    val y = oo.getJSONObject(j)
                    val ss = y.optJSONArray("sett") ?: JSONArray()
                    OktOvelse(y.optString("ovelse"), (0 until ss.length()).map { k ->
                        val z = ss.getJSONObject(k)
                        Sett(z.optDouble("kg", 0.0), z.optInt("reps"), z.optInt("sek"), z.optBoolean("ferdig"))
                    })
                },
                x.optBoolean("slettet"),
                x.optString("navn"),
            )
        }
        val i = o.optJSONObject("innst") ?: JSONObject()
        val f = i.optJSONObject("feiring") ?: JSONObject()
        val innst = Innst(
            Feiring(f.optBoolean("konfetti", true), f.optBoolean("rekke", true), f.optBoolean("xp", true),
                f.optBoolean("merker", true), f.optBoolean("elefant", true), f.optBoolean("ring", true)),
            i.optInt("ukesmaal", 3), i.optInt("hviletid", 90),
        )
        val t = o.optJSONObject("tider") ?: JSONObject()
        val ma = o.optJSONArray("maler") ?: JSONArray()
        val maler = (0 until ma.length()).map { i ->
            val x = ma.getJSONObject(i)
            Mal(x.getString("id"), x.optString("navn"), ovelserFraJson(x.optJSONArray("ovelser")), x.optBoolean("slettet"))
        }
        return Data(ovelser, okter, innst, t.keys().asSequence().associateWith { t.getString(it) }, maler)
    }
}

/** Slår sammen to versjoner (denne telefonen og kontoen) mot sist felles versjon, post for post. Nyeste endring vinner. */
object Flett {
    private fun nyere(a: String?, b: String?): Boolean = when {
        a == null -> false
        b == null -> true
        else -> runCatching { Instant.parse(a).isAfter(Instant.parse(b)) }.getOrDefault(a > b)
    }

    private fun <T> perId(grunn: List<T>, lokal: List<T>, fjern: List<T>, pre: String, tl: Map<String, String>, tf: Map<String, String>, id: (T) -> String): List<T> {
        val g = grunn.associateBy(id); val l = lokal.associateBy(id); val f = fjern.associateBy(id)
        val ider = LinkedHashSet<String>().apply { addAll(l.keys); addAll(f.keys) }
        return ider.mapNotNull { k ->
            val lv = l[k]; val fv = f[k]
            when {
                lv == fv -> lv
                lv == g[k] -> fv
                fv == g[k] -> lv
                nyere(tf["$pre$k"], tl["$pre$k"]) -> fv
                else -> lv ?: fv
            }
        }
    }

    fun flett(grunn: Data, lokal: Data, fjern: Data): Data {
        val tider = (fjern.tider.keys + lokal.tider.keys).associateWith { k ->
            val a = lokal.tider[k]; val b = fjern.tider[k]; if (nyere(b, a)) b!! else (a ?: b!!)
        }
        val innst = when {
            lokal.innst == fjern.innst -> lokal.innst
            lokal.innst == grunn.innst -> fjern.innst
            fjern.innst == grunn.innst -> lokal.innst
            nyere(fjern.tider["i"], lokal.tider["i"]) -> fjern.innst
            else -> lokal.innst
        }
        return Data(
            perId(grunn.ovelser, lokal.ovelser, fjern.ovelser, "o:", lokal.tider, fjern.tider) { it.id },
            perId(grunn.okter, lokal.okter, fjern.okter, "k:", lokal.tider, fjern.tider) { it.id },
            innst, tider,
            perId(grunn.maler, lokal.maler, fjern.maler, "m:", lokal.tider, fjern.tider) { it.id },
        )
    }
}

// ---------- Historikk, rekorder og spill ----------

/** Settene fra forrige gang øvelsen ble gjort (ikke medregnet økta [unntatt]). */
fun sisteSett(d: Data, ovelseId: String, unntatt: String? = null): List<Sett> =
    d.ferdigeOkter.filter { it.id != unntatt }.lastOrNull { k -> k.ovelser.any { it.ovelseId == ovelseId } }
        ?.ovelser?.filter { it.ovelseId == ovelseId }?.flatMap { it.sett } ?: emptyList()

enum class RekordType(val tekst: String) { KG("Tyngste vekt"), RM("Estimert 1RM"), REPS("Flest reps"), VOLUM("Mest volum") }

data class Rekord(val type: RekordType, val ovelseId: String, val verdi: Double, val kg: Double, val reps: Int, val dato: LocalDate)

/** Beste per øvelse og type ut fra settene (ferdige økter + eventuelt de avhakede settene i en pågående økt). */
fun beste(okter: List<Okt>): Map<Pair<String, RekordType>, Rekord> {
    val m = mutableMapOf<Pair<String, RekordType>, Rekord>()
    fun prov(r: Rekord) { val k = r.ovelseId to r.type; val g = m[k]; if (g == null || r.verdi > g.verdi) m[k] = r }
    okter.filter { !it.slettet }.sortedBy { it.start }.forEach { k ->
        k.ovelser.forEach { o ->
            val ferdige = o.sett.filter { it.ferdig && it.reps > 0 }
            ferdige.forEach { s ->
                if (s.kg > 0) prov(Rekord(RekordType.KG, o.ovelseId, s.kg, s.kg, s.reps, k.dato))
                if (s.kg > 0) prov(Rekord(RekordType.RM, o.ovelseId, ettRm(s.kg, s.reps), s.kg, s.reps, k.dato))
                prov(Rekord(RekordType.REPS, o.ovelseId, s.reps.toDouble(), s.kg, s.reps, k.dato))
            }
            val vol = ferdige.sumOf { it.volum() }
            if (vol > 0) prov(Rekord(RekordType.VOLUM, o.ovelseId, vol, 0.0, 0, k.dato))
        }
    }
    return m
}

/**
 * Nye rekorder et nettopp avhaket sett gir, sammenlignet med alt før denne økta.
 * Gir den viktigste først (tyngste vekt, så 1RM, flest reps, volum).
 */
fun nyeRekorder(d: Data, okt: Okt): List<Rekord> {
    val foer = beste(d.ferdigeOkter.filter { it.id != okt.id })
    val naa = beste(listOf(okt))
    return naa.values.filter { r ->
        val g = foer[r.ovelseId to r.type]
        // En første gang er ingen rekord å feire (ingenting å slå). Flest reps teller bare på samme eller høyere vekt.
        g != null && r.verdi > g.verdi + 1e-9 && (r.type != RekordType.REPS || r.kg >= g.kg)
    }.sortedBy { it.type.ordinal }
}

fun rekordTekst(r: Rekord, navn: String): String = when (r.type) {
    RekordType.KG -> "Ny rekord: $navn ${kgTekst(r.kg)} kg"
    RekordType.RM -> "Ny 1RM: $navn ${kgTekst(Math.round(r.verdi * 10) / 10.0)} kg"
    RekordType.REPS -> "Ny rekord: $navn ${r.reps} reps på ${kgTekst(r.kg)} kg"
    RekordType.VOLUM -> "Mest volum: $navn ${tonnTekst(r.verdi)}"
}

const val XP_PER_SETT = 10
const val XP_PER_REKORD = 40

/** XP: 10 per avhaket sett og 40 per rekord. */
private var xpBuffer: Pair<List<Okt>, Int>? = null

fun xp(d: Data): Int {
    // Regnes bare på nytt når øktene er endret (var O(n²) per omtegning, gk 21.12.2026).
    xpBuffer?.let { (o, v) -> if (o == d.okter) return v }
    return xpInne(d).also { xpBuffer = d.okter to it }
}

private fun xpInne(d: Data): Int {
    var sum = 0
    val okter = d.ferdigeOkter
    okter.forEachIndexed { i, k ->
        sum += k.ovelser.sumOf { o -> o.sett.count { it.ferdig } } * XP_PER_SETT
        val foer = okter.subList(0, i)
        sum += nyeRekorder(d.copy(okter = foer), k).size * XP_PER_REKORD
    }
    return sum
}

/** Nivå 1 fra 0 XP; hvert nivå krever 100 XP mer enn det forrige (100, 200, 300 …). */
fun nivaa(xp: Int): Triple<Int, Int, Int> {
    var n = 1; var igjen = xp; var krav = 100
    while (igjen >= krav) { igjen -= krav; n++; krav += 100 }
    return Triple(n, igjen, krav)
}

fun uke(d: LocalDate): Pair<Int, Int> = d.get(IsoFields.WEEK_BASED_YEAR) to d.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR)

fun okterDenneUka(d: Data, idag: LocalDate = LocalDate.now()): Int = d.ferdigeOkter.count { uke(it.dato) == uke(idag) }

/** Uker på rad (til og med denne eller forrige uke) der ukesmålet er nådd. */
fun ukerekke(d: Data, idag: LocalDate = LocalDate.now()): Int {
    val perUke = d.ferdigeOkter.groupingBy { uke(it.dato) }.eachCount()
    var dag = idag
    if ((perUke[uke(dag)] ?: 0) < d.innst.ukesmaal) dag = dag.minusWeeks(1)
    var n = 0
    while ((perUke[uke(dag)] ?: 0) >= d.innst.ukesmaal) { n++; dag = dag.minusWeeks(1) }
    return n
}

fun totaltKg(okter: List<Okt>): Double = okter.sumOf { k -> k.ovelser.sumOf { o -> o.sett.filter { it.ferdig }.sumOf { it.volum() } } }

/** Tonn løftet per uke de siste [antall] ukene (eldst først). */
fun tonnPerUke(d: Data, antall: Int = 8, idag: LocalDate = LocalDate.now()): List<Pair<LocalDate, Double>> =
    (antall - 1 downTo 0).map { i ->
        val mandag = idag.minusWeeks(i.toLong()).with(java.time.DayOfWeek.MONDAY)
        mandag to totaltKg(d.ferdigeOkter.filter { uke(it.dato) == uke(mandag) })
    }

/** «Du har løftet en elefant»: hva vekta denne måneden tilsvarer (vekt, entall, flertall). */
private val Ting = listOf(
    Triple(150_000.0, "en blåhval", "blåhvaler"), Triple(6_000.0, "en elefant", "elefanter"), Triple(1_500.0, "en bil", "biler"),
    Triple(500.0, "en hest", "hester"), Triple(300.0, "et piano", "pianoer"), Triple(30.0, "en hund", "hunder"), Triple(4.0, "en katt", "katter"),
)

fun elefantTekst(kg: Double): String? {
    val (vekt, en, flere) = Ting.firstOrNull { kg >= it.first } ?: return null
    val antall = (kg / vekt).toInt()
    return if (antall <= 1) "Du har løftet $en denne måneden" else "Du har løftet $antall $flere denne måneden"
}

data class Merke(val navn: String, val tekst: String, val oppnaadd: Boolean)

fun merker(d: Data, idag: LocalDate = LocalDate.now()): List<Merke> {
    val okter = d.ferdigeOkter
    val kg = totaltKg(okter)
    val rekorder = xpRekorder(d)
    return listOf(
        Merke("Første økt", "Fullfør én økt", okter.isNotEmpty()),
        Merke("Ti økter", "Fullfør ti økter", okter.size >= 10),
        Merke("Femti økter", "Fullfør femti økter", okter.size >= 50),
        Merke("Tonnklubben", "Løft ett tonn til sammen", kg >= 1_000),
        Merke("Ti tonn", "Løft ti tonn til sammen", kg >= 10_000),
        Merke("Første rekord", "Slå en egen rekord", rekorder >= 1),
        Merke("Rekordjeger", "Slå ti egne rekorder", rekorder >= 10),
        Merke("Tre uker på rad", "Nå ukesmålet tre uker på rad", ukerekke(d, idag) >= 3),
    )
}

private fun xpRekorder(d: Data): Int {
    val okter = d.ferdigeOkter
    return okter.indices.sumOf { i -> nyeRekorder(d.copy(okter = okter.subList(0, i)), okter[i]).size }
}

/** Punkter til grafen i Fremgang: én verdi per økt der øvelsen var med. */
enum class Graf(val tekst: String) { KG("Beste kg"), RM("1RM"), VOLUM("Volum"), REPS("Reps") }

fun grafPunkter(d: Data, ovelseId: String, graf: Graf): List<Pair<LocalDate, Double>> =
    d.ferdigeOkter.mapNotNull { k ->
        val sett = k.ovelser.filter { it.ovelseId == ovelseId }.flatMap { it.sett }.filter { it.ferdig }
        if (sett.isEmpty()) null else k.dato to when (graf) {
            Graf.KG -> sett.maxOf { it.kg }
            Graf.RM -> sett.maxOf { ettRm(it.kg, it.reps) }
            Graf.VOLUM -> sett.sumOf { it.volum() }
            Graf.REPS -> sett.maxOf { it.reps }.toDouble()
        }
    }

/** Er settet en ny rekord sammenlignet med alt før denne økta (tyngre vekt eller høyere 1RM)? */
fun erRekordsett(d: Data, okt: Okt, ovelseId: String, s: Sett): Boolean {
    if (!s.ferdig || s.kg <= 0 || s.reps <= 0) return false
    val foer = besteFoer(d, okt.id)
    val kg = foer[ovelseId to RekordType.KG]?.verdi ?: return false
    val rm = foer[ovelseId to RekordType.RM]?.verdi ?: return false
    return s.kg > kg + 1e-9 || ettRm(s.kg, s.reps) > rm + 1e-9
}

/** Muskelkartet på Hjem: sett per muskelgruppe denne uka. «Hele kroppen» teller for alle. */
fun settPerGruppe(d: Data, idag: LocalDate = LocalDate.now()): Map<String, Int> {
    val m = mutableMapOf<String, Int>()
    val okter = d.ferdigeOkter.filter { uke(it.dato) == uke(idag) } + listOfNotNull(d.aktivOkt)
    okter.forEach { k ->
        k.ovelser.forEach { o ->
            val g = d.ovelse(o.ovelseId)?.gruppe ?: return@forEach
            val n = o.sett.count { it.ferdig }
            if (n == 0) return@forEach
            val grupper = if (g == "Hele kroppen") Muskelgrupper.filter { it != "Hele kroppen" } else listOf(g)
            grupper.forEach { m[it] = (m[it] ?: 0) + n }
        }
    }
    return m
}

/** Fra så mange sett i uka regnes en muskelgruppe som trent (lime); færre gir delvis. */
const val TRENT_SETT = 6

/** Oppsummeringen før økta lagres: tid, volum, sett, rekorder i dag og merker hun får nå. */
data class Oppsummering(val tid: String, val kg: Double, val sett: Int, val rekorder: List<Rekord>, val nyeMerker: List<Merke>, val elefant: String?)

fun oppsummer(d: Data, okt: Okt, tid: String): Oppsummering {
    val ferdig = okt.copy(slutt = Instant.now().toString(), ovelser = okt.ovelser.map { o -> o.copy(sett = o.sett.filter { it.ferdig }) }.filter { it.sett.isNotEmpty() })
    val etter = d.copy(okter = d.okter.map { if (it.id == okt.id) ferdig else it })
    val foerMerker = merker(d.copy(okter = d.okter.filter { it.id != okt.id })).filter { it.oppnaadd }.map { it.navn }.toSet()
    val nye = merker(etter).filter { it.oppnaadd && it.navn !in foerMerker }
    val kg = totaltKg(listOf(ferdig))
    return Oppsummering(tid, kg, ferdig.ovelser.sumOf { it.sett.size }, nyeRekorder(d, okt), nye, elefantTekstFor(kg))
}

/** «Du løftet en elefant» for én økt. */
fun elefantTekstFor(kg: Double): String? = elefantTekst(kg)?.replace("Du har løftet", "Du løftet")?.replace(" denne måneden", " i dag")


/** Beste før denne økta, husket så lenge øktene ikke endres – ikke hele historikken per sett-rad per tastetrykk (gk 21.12.2026). */
private var besteBuffer: Triple<List<Okt>, String, Map<Pair<String, RekordType>, Rekord>>? = null
private fun besteFoer(d: Data, oktId: String): Map<Pair<String, RekordType>, Rekord> {
    val ferdige = d.ferdigeOkter.filter { it.id != oktId }
    besteBuffer?.let { (o, id, v) -> if (id == oktId && o == ferdige) return v }
    return beste(ferdige).also { besteBuffer = Triple(ferdige, oktId, it) }
}
