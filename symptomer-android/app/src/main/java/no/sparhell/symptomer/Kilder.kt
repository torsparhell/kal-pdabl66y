package no.sparhell.symptomer

import android.content.Context
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.MenstruationPeriodRecord
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import kotlinx.coroutines.flow.MutableStateFlow
import no.sparhell.felles.nettKall
import org.json.JSONArray
import org.json.JSONObject
import java.time.Duration
import java.time.LocalDate

/** Det andre apper vet om en dag. Null = ukjent (ikke logget eller ikke koblet til). */
data class Dagsfakta(val vannMl: Int? = null, val kaffe: Int? = null, val sovnMin: Int? = null)

/**
 * Vann og kaffe fra Vaner (samme konto, Tor 21.12.2026: hun skal ikke logge noe to ganger).
 * Finner teller-vanene med «vann» og «kaffe» i navnet. Uten slike vaner: ingenting, uten feilmelding.
 */
object Vaner {
    val perDag = MutableStateFlow<Map<LocalDate, Dagsfakta>>(emptyMap())

    private fun mlPerEnhet(enhet: String): Int = when (enhet.trim().lowercase()) {
        "dl" -> 100; "l", "liter" -> 1000; "ml" -> 1; else -> 250
    }

    /** Leser Vaners data (ren funksjon, så den kan testes med oppdiktede data). */
    fun tolk(data: JSONObject): Map<LocalDate, Dagsfakta> {
        val vaner = data.optJSONArray("vaner") ?: return emptyMap()
        val logg = data.optJSONObject("logg") ?: return emptyMap()
        var vann: Pair<String, Int>? = null; var kaffe: String? = null
        for (i in 0 until vaner.length()) {
            val v = vaner.optJSONObject(i) ?: continue
            if (v.optString("type") != "TELL") continue
            val navn = v.optString("navn").lowercase()
            if (vann == null && "vann" in navn) vann = v.optString("id") to mlPerEnhet(v.optString("enhet"))
            if (kaffe == null && "kaffe" in navn) kaffe = v.optString("id")
        }
        val ut = mutableMapOf<LocalDate, Dagsfakta>()
        // -1 i Vaner betyr «hoppet over»: da vet vi ikke hvor mye hun drakk (22.12.2026: ble regnet som under 1 liter).
        vann?.let { (id, ml) ->
            logg.optJSONObject(id)?.let { o -> o.keys().asSequence().filter { o.optInt(it) >= 0 }.forEach { k -> runCatching { LocalDate.parse(k) }.getOrNull()?.let { d -> ut[d] = (ut[d] ?: Dagsfakta()).copy(vannMl = o.optInt(k) * ml) } } }
        }
        kaffe?.let { id ->
            logg.optJSONObject(id)?.let { o -> o.keys().asSequence().filter { o.optInt(it) >= 0 }.forEach { k -> runCatching { LocalDate.parse(k) }.getOrNull()?.let { d -> ut[d] = (ut[d] ?: Dagsfakta()).copy(kaffe = o.optInt(k)) } } }
        }
        return ut
    }

    private var sistHentet = 0L
    fun glem() { sistHentet = 0L; perDag.value = emptyMap() }

    /** Henter vann og kaffe fra Vaner – høyst hvert tiende minutt, ikke ved hver gjenåpning (gk 21.12.2026). */
    suspend fun hent(ctx: Context, tving: Boolean = false) {
        if (!tving && System.currentTimeMillis() - sistHentet < 10 * 60_000) return
        val s = nettKall(ctx, "GET", "/rest/v1/vaner_data?select=data") ?: return
        sistHentet = System.currentTimeMillis()
        if (!s.ok) return
        val data = runCatching { JSONArray(s.tekst).getJSONObject(0).getJSONObject("data") }.getOrNull() ?: return
        perDag.value = tolk(data)
    }
}

/**
 * Health Connect (Android og Samsung Helse deler gjennom den): søvn og mensperioder, bare lesing, bare når hun har
 * slått det på i Innstillinger. Virker ikke på telefonen (mangler, eller stoppet av jobbens MDM): appen virker som før.
 */
object Helse {
    val TILLATELSER = setOf(
        HealthPermission.getReadPermission(SleepSessionRecord::class),
        HealthPermission.getReadPermission(MenstruationPeriodRecord::class),
    )
    val sovn = MutableStateFlow<Map<LocalDate, Int>>(emptyMap())
    /** Sist feil fra Health Connect, vist i Innstillinger. */
    val feil = MutableStateFlow<String?>(null)

    fun tilgjengelig(ctx: Context): Boolean =
        runCatching { HealthConnectClient.getSdkStatus(ctx) == HealthConnectClient.SDK_AVAILABLE }.getOrDefault(false)

    suspend fun harTillatelse(ctx: Context): Boolean = runCatching {
        HealthConnectClient.getOrCreate(ctx).permissionController.getGrantedPermissions().containsAll(TILLATELSER)
    }.getOrDefault(false)

    fun medNySlutt(mens: List<Mens>, slutt: Map<String, LocalDate>): List<Mens> = mens.map { m ->
        val s = slutt[m.id]
        if (s != null && m.fraHelse && !m.slettet && m.slutt != null && s.isAfter(m.slutt)) m.copy(slutt = s, endret = stempel()) else m
    }

    /** Henter søvn og mensperioder for de siste 120 dagene. Mensperiodene legges inn i appen (fraHelse). */
    suspend fun hent(ctx: Context) {
        if (!Lager.last(ctx).inn.helsePa || !tilgjengelig(ctx)) return
        runCatching {
            val k = HealthConnectClient.getOrCreate(ctx)
            if (!k.permissionController.getGrantedPermissions().containsAll(TILLATELSER)) return
            val fra = Klokke.naa().minus(Duration.ofDays(120))
            val omrade = TimeRangeFilter.between(fra, Klokke.naa())
            val okter = k.readRecords(ReadRecordsRequest(SleepSessionRecord::class, omrade)).records
            // Søvn regnes til dagen hun våknet.
            sovn.value = okter.groupBy { it.endTime.dato() }.mapValues { (_, l) -> l.sumOf { Duration.between(it.startTime, it.endTime).toMinutes() }.toInt() }
            val perioder = k.readRecords(ReadRecordsRequest(MenstruationPeriodRecord::class, omrade)).records
            if (perioder.isNotEmpty()) Lager.endre(ctx) { d0 ->
                // En periode som pågår, blir lengre i Health Connect: oppdater slutten (før ble den stående på første dag).
                val slutt = perioder.associate { p -> "hc-${p.startTime.dato()}" to p.endTime.dato() }
                val d = d0.copy(mens = medNySlutt(d0.mens, slutt))
                val finnes = d.mens.map { it.id }.toSet()
                val nye = perioder.map { p -> Mens("hc-${p.startTime.dato()}", p.startTime.dato(), p.endTime.dato(), fraHelse = true, endret = stempel()) }
                    .filter { it.id !in finnes && d.aktiveMens().none { m -> m.start == it.start } }
                d.copy(mens = d.mens + nye)
            }
            feil.value = null
        }.onFailure {
            feil.value = "Health Connect svarte ikke. Søvn og mens hentes neste gang du åpner appen."
            no.sparhell.felles.Feillogg.logg(ctx, "Helse.hent", "Health Connect: ${it.javaClass.simpleName}")
        }
    }
}

/** Alt appen vet om en dag fra andre kilder (Vaner og Health Connect). */
fun dagsfakta(d: LocalDate): Dagsfakta {
    val v = Vaner.perDag.value[d]
    return Dagsfakta(v?.vannMl, v?.kaffe, Helse.sovn.value[d])
}
