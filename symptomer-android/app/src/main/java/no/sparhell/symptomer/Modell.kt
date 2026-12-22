package no.sparhell.symptomer

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import org.json.JSONArray
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/** «I dag» og «nå» kan byttes ut i testene, så de ikke avhenger av når de kjøres. */
object Klokke {
    var naa: () -> Instant = { Instant.now() }
    val sone: ZoneId get() = ZoneId.systemDefault()
    fun idag(): LocalDate = naa().atZone(sone).toLocalDate()
}

fun Instant.dato(): LocalDate = atZone(Klokke.sone).toLocalDate()
fun nyId(): String = UUID.randomUUID().toString()
private var sistStempel = 0L
/** Tidsstempel for sammenslåing. Alltid større enn forrige, så to endringer samme millisekund (eller angre rett etter) ikke står likt. */
/** Går klokka på den andre telefonen foran, må neste endring her likevel bli nyere enn det som kom derfra – ellers ble den forkastet (22.12.2026). */
@Synchronized fun setSistStempel(sett: Long) { sistStempel = maxOf(sistStempel, sett) }
@Synchronized fun stempel(): Long { sistStempel = maxOf(Klokke.naa().toEpochMilli(), sistStempel + 1); return sistStempel }

/** FAST: nesten alltid der (en vond arm) – hun logger når den er verre. EPISODE: kommer og går (hodepine). */
enum class Type { FAST, EPISODE }

data class Symptom(
    val id: String, val navn: String, val type: Type,
    /** Vanlig nivå for faste plager (1–10). */
    val vanlig: Int = 3,
    /** Fysioøvelser for denne plagen, ganger per uke (0 = ingen). */
    val fysioPerUke: Int = 0,
    val rekkefolge: Int = 0,
    val endret: Long = 0, val slettet: Boolean = false,
)

/** Én logging. For episoder: start, styrke (nyeste) og topp, og slutt når hun trykker «Over». */
data class Hendelse(
    val id: String, val symptomId: String, val start: Instant, val styrke: Int,
    val topp: Int = styrke,
    val slutt: Instant? = null,
    val pagaar: Boolean = false,
    val sted: String = "",
    /** Det hun tok (Paracet, Ibux …). Tom = ingenting. */
    val tatt: String = "",
    /** Hjalp det? 2 = ja, 1 = litt, 0 = nei, null = ikke svart. */
    val virket: Int? = null,
    val utlosere: List<String> = emptyList(),
    val notat: String = "",
    val endret: Long = 0, val slettet: Boolean = false,
    /** Hodepine: hvilken side av hodet (Venstre, Høyre, Begge), tom = ikke svart. */
    val hodeSide: String = "",
    val ondtOye: Boolean = false,
    val ondtRundtOye: Boolean = false,
    val sparklies: Boolean = false,
    /** Når hun tok det. Null for logginger fra før 22.12.2026 og for tidligere dager. */
    val tattTid: Instant? = null,
) {
    /** Hodepine-detaljene som kort tekst («venstre side», «vondt i øyet» …), tom liste når ingenting er valgt. */
    fun hodeDetaljer(): List<String> = listOfNotNull(
        hodeSide.takeIf { it.isNotBlank() }?.let { if (it == "Begge") "begge sider" else "${it.lowercase()} side" },
        "vondt i øyet".takeIf { ondtOye }, "vondt rundt øyet".takeIf { ondtRundtOye }, "sparklies".takeIf { sparklies },
    )
}

data class Fysio(val id: String, val symptomId: String, val tid: Instant, val endret: Long = 0, val slettet: Boolean = false)

/** En mensperiode. [fraHelse] = hentet fra Health Connect. */
data class Mens(val id: String, val start: LocalDate, val slutt: LocalDate? = null, val fraHelse: Boolean = false, val endret: Long = 0, val slettet: Boolean = false)

/** En dag hun har merket som bra (ingen plager). [bra] = false betyr at merket er tatt bort. */
data class GodDag(val bra: Boolean, val endret: Long)

data class Innstillinger(
    val oppsettFerdig: Boolean = false,
    val syklusPa: Boolean = false,
    val helsePa: Boolean = false,
    val kveldPa: Boolean = false,
    val endret: Long = 0,
)

data class Data(
    val symptomer: List<Symptom> = emptyList(),
    val hendelser: List<Hendelse> = emptyList(),
    val fysio: List<Fysio> = emptyList(),
    val mens: List<Mens> = emptyList(),
    val godeDager: Map<LocalDate, GodDag> = emptyMap(),
    val inn: Innstillinger = Innstillinger(),
    /** Når hun sist slettet alt. Det som er eldre, skal ikke komme tilbake fra en annen telefon. */
    val slettetAlt: Long = 0,
) {
    /** Det nyeste tidsstempelet i dataene. */
    fun nyesteStempel(): Long = listOf(symptomer.maxOfOrNull { it.endret }, hendelser.maxOfOrNull { it.endret }, fysio.maxOfOrNull { it.endret },
        mens.maxOfOrNull { it.endret }, godeDager.values.maxOfOrNull { it.endret }, inn.endret, slettetAlt).maxOf { it ?: 0L }
    val aktive get() = symptomer.filter { !it.slettet }.sortedBy { it.rekkefolge }
    val faste get() = aktive.filter { it.type == Type.FAST }
    val episoder get() = aktive.filter { it.type == Type.EPISODE }
    val logget get() = hendelser.filter { !it.slettet }
    fun symptom(id: String) = symptomer.firstOrNull { it.id == id }
    fun pagaar() = logget.filter { it.pagaar }.sortedBy { it.start }
    fun paDag(d: LocalDate) = logget.filter { it.start.dato() == d }.sortedBy { it.start }
    fun erBraDag(d: LocalDate) = godeDager[d]?.bra == true
    fun aktiveMens() = mens.filter { !it.slettet }.sortedBy { it.start }
    /** Mensdag nr (1 = første dag) for datoen, eller null. Uten slutt regnes en periode i høyst 7 dager. */
    fun mensDag(d: LocalDate): Int? = aktiveMens().lastOrNull { !it.start.isAfter(d) }?.let { m ->
        val slutt = m.slutt ?: m.start.plusDays(6)
        if (d.isAfter(slutt)) null else (java.time.temporal.ChronoUnit.DAYS.between(m.start, d) + 1).toInt()
    }
    fun fysioDenneUka(symptomId: String, idag: LocalDate): Int {
        val mandag = idag.with(java.time.DayOfWeek.MONDAY)
        return fysio.count { !it.slettet && it.symptomId == symptomId && !it.tid.dato().isBefore(mandag) && !it.tid.dato().isAfter(idag) }
    }
    /** Høyeste styrke per dag for et symptom (til den lille grafen ved faste plager). */
    fun maksPerDag(symptomId: String, dager: List<LocalDate>): List<Int?> =
        dager.map { d -> logget.filter { it.symptomId == symptomId && it.start.dato() == d }.maxOfOrNull { it.topp } }
    /** Det hun tok, oftest brukt først (til valgene i loggearket). */
    fun medisiner(): List<String> {
        val brukt = logget.mapNotNull { it.tatt.takeIf { t -> t.isNotBlank() } }.groupingBy { it }.eachCount()
        return (brukt.keys + STANDARD_MEDISINER).distinct().sortedByDescending { brukt[it] ?: 0 }
    }
}

val STANDARD_MEDISINER = listOf("Paracet", "Ibux")
val STANDARD_UTLOSERE = listOf("Lite søvn", "Stress", "Skjerm", "Lys/lyd", "Mat", "Trening")
val SIDE_HODE = listOf("Venstre", "Høyre", "Begge")
val STED_HODE = listOf("Panne", "Tinning", "Bak i hodet", "Én side")

/** Forslagene første gang appen åpnes. */
val FORSLAG = listOf("Hodepine", "Mage", "Kvalm", "Svimmel", "Trøtt", "Rygg", "Arm", "Kne", "Nakke")

// ---------- JSON ----------

object Json {
    fun tilJson(d: Data): JSONObject = JSONObject().apply {
        put("versjon", 1)
        if (d.slettetAlt > 0) put("slettetAlt", d.slettetAlt)
        put("symptomer", JSONArray(d.symptomer.map { s ->
            JSONObject().put("id", s.id).put("navn", s.navn).put("type", s.type.name).put("vanlig", s.vanlig)
                .put("fysioPerUke", s.fysioPerUke).put("rekkefolge", s.rekkefolge).put("endret", s.endret).put("slettet", s.slettet)
        }))
        put("hendelser", JSONArray(d.hendelser.map { h ->
            JSONObject().put("id", h.id).put("symptomId", h.symptomId).put("start", h.start.toString()).put("styrke", h.styrke)
                .put("topp", h.topp).put("slutt", h.slutt?.toString() ?: JSONObject.NULL).put("pagaar", h.pagaar)
                .put("sted", h.sted).put("hodeSide", h.hodeSide).put("ondtOye", h.ondtOye).put("ondtRundtOye", h.ondtRundtOye)
                .put("sparklies", h.sparklies).put("tattTid", h.tattTid?.toString() ?: JSONObject.NULL).put("tatt", h.tatt).put("virket", h.virket ?: JSONObject.NULL)
                .put("utlosere", JSONArray(h.utlosere)).put("notat", h.notat).put("endret", h.endret).put("slettet", h.slettet)
        }))
        put("fysio", JSONArray(d.fysio.map { f ->
            JSONObject().put("id", f.id).put("symptomId", f.symptomId).put("tid", f.tid.toString()).put("endret", f.endret).put("slettet", f.slettet)
        }))
        put("mens", JSONArray(d.mens.map { m ->
            JSONObject().put("id", m.id).put("start", m.start.toString()).put("slutt", m.slutt?.toString() ?: JSONObject.NULL)
                .put("fraHelse", m.fraHelse).put("endret", m.endret).put("slettet", m.slettet)
        }))
        put("godeDager", JSONObject().apply { d.godeDager.forEach { (k, v) -> put(k.toString(), JSONObject().put("bra", v.bra).put("endret", v.endret)) } })
        put("innstillinger", JSONObject().put("oppsettFerdig", d.inn.oppsettFerdig).put("syklusPa", d.inn.syklusPa)
            .put("helsePa", d.inn.helsePa).put("kveldPa", d.inn.kveldPa).put("endret", d.inn.endret))
    }

    private fun <T> liste(a: JSONArray?, f: (JSONObject) -> T?): List<T> =
        if (a == null) emptyList() else (0 until a.length()).mapNotNull { i -> runCatching { f(a.getJSONObject(i)) }.getOrNull() }

    private fun JSONObject.tekstEllerNull(k: String) = if (isNull(k)) null else optString(k).takeIf { it.isNotBlank() && it != "null" }

    fun fraJson(o: JSONObject): Data = Data(
        symptomer = liste(o.optJSONArray("symptomer")) { s ->
            Symptom(s.getString("id"), s.getString("navn"), runCatching { Type.valueOf(s.optString("type")) }.getOrDefault(Type.EPISODE),
                s.optInt("vanlig", 3), s.optInt("fysioPerUke", 0), s.optInt("rekkefolge", 0), s.optLong("endret"), s.optBoolean("slettet"))
        },
        hendelser = liste(o.optJSONArray("hendelser")) { h ->
            val u = h.optJSONArray("utlosere")
            Hendelse(h.getString("id"), h.getString("symptomId"), Instant.parse(h.getString("start")), h.getInt("styrke"),
                h.optInt("topp", h.getInt("styrke")), h.tekstEllerNull("slutt")?.let { Instant.parse(it) }, h.optBoolean("pagaar"),
                h.optString("sted"), h.optString("tatt"), if (h.isNull("virket") || !h.has("virket")) null else h.optInt("virket"),
                if (u == null) emptyList() else (0 until u.length()).map { u.getString(it) }, h.optString("notat"),
                h.optLong("endret"), h.optBoolean("slettet"),
                hodeSide = h.optString("hodeSide"), ondtOye = h.optBoolean("ondtOye"), ondtRundtOye = h.optBoolean("ondtRundtOye"), sparklies = h.optBoolean("sparklies"),
                tattTid = h.tekstEllerNull("tattTid")?.let { Instant.parse(it) })
        },
        fysio = liste(o.optJSONArray("fysio")) { f ->
            Fysio(f.getString("id"), f.getString("symptomId"), Instant.parse(f.getString("tid")), f.optLong("endret"), f.optBoolean("slettet"))
        },
        mens = liste(o.optJSONArray("mens")) { m ->
            Mens(m.getString("id"), LocalDate.parse(m.getString("start")), m.tekstEllerNull("slutt")?.let { LocalDate.parse(it) },
                m.optBoolean("fraHelse"), m.optLong("endret"), m.optBoolean("slettet"))
        },
        godeDager = o.optJSONObject("godeDager")?.let { g ->
            g.keys().asSequence().mapNotNull { k ->
                runCatching { LocalDate.parse(k) to g.getJSONObject(k).let { GodDag(it.optBoolean("bra"), it.optLong("endret")) } }.getOrNull()
            }.toMap()
        } ?: emptyMap(),
        inn = o.optJSONObject("innstillinger")?.let { i ->
            Innstillinger(i.optBoolean("oppsettFerdig"), i.optBoolean("syklusPa"), i.optBoolean("helsePa"), i.optBoolean("kveldPa"), i.optLong("endret"))
        } ?: Innstillinger(),
        slettetAlt = o.optLong("slettetAlt"),
    )
}

/**
 * Sammenslåing mellom telefonen og kontoen (to telefoner): per ting (symptom, logging, fysio, mens, dag) vinner den
 * som er endret sist. Slettede ting står igjen som «slettet», så en sletting på én telefon ikke kommer tilbake.
 */
object Flett {
    private fun <T> slaSammen(a: List<T>, b: List<T>, id: (T) -> String, endret: (T) -> Long): List<T> {
        val m = LinkedHashMap<String, T>()
        (a + b).forEach { x -> val k = id(x); val f = m[k]; if (f == null || endret(x) > endret(f)) m[k] = x }
        return m.values.toList()
    }

    /** Uten det som er eldre enn «Slett alle dataene mine». */
    private fun Data.etter(t: Long): Data = if (t <= 0) this else copy(
        symptomer = symptomer.filter { it.endret > t }, hendelser = hendelser.filter { it.endret > t }, fysio = fysio.filter { it.endret > t },
        mens = mens.filter { it.endret > t }, godeDager = godeDager.filterValues { it.endret > t }, inn = if (inn.endret > t) inn else Innstillinger(),
    )

    fun flett(a0: Data, b0: Data): Data {
        val t = maxOf(a0.slettetAlt, b0.slettetAlt)
        return flettInne(a0.etter(t), b0.etter(t)).copy(slettetAlt = t).also { setSistStempel(it.nyesteStempel()) }
    }

    private fun flettInne(a: Data, b: Data): Data = Data(
        symptomer = slaSammen(a.symptomer, b.symptomer, { it.id }, { it.endret }),
        hendelser = slaSammen(a.hendelser, b.hendelser, { it.id }, { it.endret }),
        fysio = slaSammen(a.fysio, b.fysio, { it.id }, { it.endret }),
        mens = slaSammen(a.mens, b.mens, { it.id }, { it.endret }),
        godeDager = (a.godeDager.keys + b.godeDager.keys).associateWith { k ->
            listOfNotNull(a.godeDager[k], b.godeDager[k]).maxBy { it.endret }
        },
        inn = if (b.inn.endret > a.inn.endret) b.inn else a.inn,
    )
}

/** Dataene på telefonen. Alt lagres med en gang (autolagring) og sendes til kontoen litt etter. */
object Lager {
    val data = MutableStateFlow<Data?>(null)
    private val laas = Any()

    private fun fil(ctx: Context): File = File(ctx.filesDir, "symptomer-${no.sparhell.felles.Konto.id(ctx) ?: "lokal"}.json")

    /** Sann når fila på telefonen ikke kunne leses (ødelagt): da skal ingenting sendes til kontoen før den er hentet. */
    @Volatile var fraOdelagtFil = false

    fun last(ctx: Context): Data = synchronized(laas) {
        data.value ?: lesFil(ctx).also { data.value = it; setSistStempel(it.nyesteStempel()) }
    }

    /** Leser fila. Er den ødelagt, tas en kopi (.bad) og feilen lagres, i stedet for å bli stille til tom data (gk 21.12.2026). */
    private fun lesFil(ctx: Context): Data {
        val f = fil(ctx)
        if (!f.exists()) return Data()
        return runCatching { Json.fraJson(JSONObject(f.readText())) }.getOrElse { e ->
            runCatching { f.copyTo(File(f.path + ".bad"), overwrite = true) }
            fraOdelagtFil = true
            no.sparhell.felles.Feillogg.logg(ctx, "Lager.last", "Datafila kunne ikke leses: ${e.javaClass.simpleName}")
            Data()
        }
    }

    private val skriveScope = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.SupervisorJob() + kotlinx.coroutines.Dispatchers.IO)
    private var skriveJobb: kotlinx.coroutines.Job? = null

    /** Oppdaterer skjermen med en gang; fila skrives trygt (tmp + rename) litt etter, ikke på hovedtråden per tastetrykk. */
    private fun skriv(ctx: Context, d: Data) {
        data.value = d
        skriveJobb?.cancel()
        skriveJobb = skriveScope.launch { kotlinx.coroutines.delay(300); skrivNaa(ctx) }
    }

    /** Skriver det som ligger i minnet nå til fila. */
    fun skrivNaa(ctx: Context, konto: String? = null) = synchronized(laas) {
        val d = data.value ?: return@synchronized
        val f = konto?.let { File(ctx.filesDir, "symptomer-$it.json") } ?: fil(ctx); val tmp = File(f.path + ".tmp")
        runCatching {
            tmp.writeText(Json.tilJson(d).toString())
            if (!tmp.renameTo(f)) { f.delete(); check(tmp.renameTo(f)) { "rename" } }
        }.onFailure { e -> no.sparhell.felles.Feillogg.logg(ctx, "Lager.skriv", "Datafila ble ikke lagret: ${e.javaClass.simpleName}") }
    }

    /** Endrer, lagrer på telefonen og planlegger lagring i kontoen. */
    fun endre(ctx: Context, f: (Data) -> Data) {
        // Ingenting endret (for eksempel når Health Connect ikke har noe nytt): da er det heller ikke noe å sende.
        val endret = synchronized(laas) { val g = last(ctx); val n = f(g); if (n == g) false else { skriv(ctx, n); true } }
        if (endret) Sky.planleggPush(ctx)
    }

    /** For synk: slår sammen med det som ligger på telefonen nå, uten å planlegge ny lagring. */
    fun flettInn(ctx: Context, f: (Data) -> Data): Data = synchronized(laas) { f(last(ctx)).also { skriv(ctx, it) } }

    /** For testene: start med disse dataene. */
    fun erstatt(ctx: Context, d: Data) = synchronized(laas) { skriv(ctx, d); fraOdelagtFil = false }

    fun nullstill() = synchronized(laas) { skriveJobb?.cancel(); data.value = null }

    /** Fjerner alt fra telefonen: fila, kopien av en uleselig fil og PDF-ene hun har laget (helsedata skal ikke ligge igjen, 22.12.2026). */
    fun slettFil(ctx: Context, id: String) = synchronized(laas) {
        skriveJobb?.cancel()
        listOf("", ".bad", ".tmp").forEach { File(ctx.filesDir, "symptomer-$id.json$it").delete() }
        File(ctx.cacheDir, "rapporter").deleteRecursively()
    }
}
