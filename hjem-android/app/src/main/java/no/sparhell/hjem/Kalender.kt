package no.sparhell.hjem

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.ContentUris
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.CalendarContract
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

// «Kalenderen» på forsiden: kalenderne på telefonen (22.12.2026).
// ALT BLIR PÅ TELEFONEN. Hendelsene ligger bare i minnet: de lagres ikke, sendes ikke, og ingenting herfra – heller ikke
// feil – går til Feillogg, Krasj eller systemloggen. Appen har bare lesetilgang (READ_CALENDAR).

/** Kalenderne på enheten. Byttes ut med en oppdiktet i testene. */
interface KalenderKilde {
    fun harTilgang(): Boolean
    /** Leser fra telefonen. Kalles aldri på hovedtråden. */
    fun les(fra: Instant, til: Instant): List<RaaHendelse>
    /** Sier fra når noe endres i kalenderen. Svaret stopper lyttingen. */
    fun lytt(endret: () -> Unit): () -> Unit
}

@SuppressLint("StaticFieldLeak")   // appens egen kontekst
object TelefonKalender : KalenderKilde {
    private var ctx: Context? = null
    fun init(c: Context) { ctx = c.applicationContext }

    private val felter = arrayOf(
        CalendarContract.Instances.EVENT_ID, CalendarContract.Instances.TITLE,
        CalendarContract.Instances.BEGIN, CalendarContract.Instances.END,
        CalendarContract.Instances.ALL_DAY, CalendarContract.Instances.DISPLAY_COLOR,
        CalendarContract.Instances.STATUS, CalendarContract.Instances.SELF_ATTENDEE_STATUS,
    )

    override fun harTilgang(): Boolean =
        ctx?.checkSelfPermission(Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED

    override fun les(fra: Instant, til: Instant): List<RaaHendelse> {
        val c = ctx ?: return emptyList()
        // Instances gir hver gjentakelse for seg. Bare kalenderne som er synlige i telefonens kalenderapp.
        val uri = CalendarContract.Instances.CONTENT_URI.buildUpon()
            .also { ContentUris.appendId(it, fra.toEpochMilli()); ContentUris.appendId(it, til.toEpochMilli()) }.build()
        val svar = c.contentResolver.query(uri, felter, "${CalendarContract.Instances.VISIBLE} = 1", null, "${CalendarContract.Instances.BEGIN} ASC")
            ?: throw IllegalStateException("Kalenderen svarte ikke")
        return svar.use { k ->
            buildList {
                while (k.moveToNext()) add(RaaHendelse(
                    id = k.getLong(0), tittel = k.getString(1), fra = k.getLong(2), til = k.getLong(3),
                    heldag = k.getInt(4) == 1, farge = k.getInt(5),
                    avlyst = !k.isNull(6) && k.getInt(6) == CalendarContract.Events.STATUS_CANCELED,
                    avslatt = !k.isNull(7) && k.getInt(7) == CalendarContract.Attendees.ATTENDEE_STATUS_DECLINED,
                ))
            }
        }
    }

    override fun lytt(endret: () -> Unit): () -> Unit {
        val r = ctx?.contentResolver ?: return {}
        val o = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) = endret()
        }
        r.registerContentObserver(CalendarContract.CONTENT_URI, true, o)
        return { r.unregisterContentObserver(o) }
    }
}

/**
 * Tilstanden bak «Kalenderen». `aktiv`: innlogget og «Vanlig» visning – veggskjerm og e-ink leser og spør aldri.
 * Valget ligger på enheten («kalender» = «av» når noen har sagt nei eller slått den av). Hendelser lagres aldri.
 */
class Kalender(
    private val scope: CoroutineScope,
    private val kilde: KalenderKilde,
    private val aktiv: () -> Boolean,
    private val lesValg: (String) -> String?,
    private val skrivValg: (String, String) -> Unit,
    private val arbeid: CoroutineDispatcher = Dispatchers.IO,
    private val naa: () -> Instant = { Instant.now() },
    private val sone: () -> ZoneId = { ZoneId.systemDefault() },
) {
    var tilgang by mutableStateOf(kilde.harTilgang())
        private set
    var av by mutableStateOf(lesValg("kalender") == "av")
        private set
    /** null: ikke lest ennå. */
    var rader by mutableStateOf<List<KalenderRad>?>(null)
        private set
    /** Siste lesing gikk ikke. Det som sto der, blir stående. */
    var lesefeil by mutableStateOf(false)
        private set

    /** Bryteren i Innstillinger */
    val pa get() = tilgang && !av
    private val skalLese get() = pa && aktiv()
    /** Kalenderen skal vises, men er ikke lest: les før den første skjermen, så raden ikke spretter inn etterpå. */
    val maaLeses get() = skalLese && rader == null

    private var raa: List<RaaHendelse> = emptyList()
    private var lestDag: LocalDate? = null
    private var nr = 0
    private var synlig = false
    private var stoppLytting: (() -> Unit)? = null
    private var ventendeLesing: Job? = null

    /** Går så lenge appen er synlig: leser når den åpnes og når kalenderen endres, og tar bort det som er over hvert minutt. */
    suspend fun folg() {
        synlig = true
        try {
            tilgang = kilde.harTilgang()
            // Tilbake fra telefonens tillatelser: slå på hvis tilgangen ble gitt der
            if (venterPaTillatelse) { venterPaTillatelse = false; if (tilgang) settAv(false) }
            oppdater()
            while (true) {
                delay(60_000 - Math.floorMod(naa().toEpochMilli(), 60_000L))
                if (!skalLese) continue
                if (naa().atZone(sone()).toLocalDate() != lestDag) les() else {
                    val n = nr; val r = raa
                    val ny = withContext(arbeid) { kalenderRader(r, naa(), sone()) }
                    if (n == nr && rader != null) rader = ny
                }
            }
        } finally { synlig = false; stopp() }
    }

    /** Leser på nytt, eller tømmer alt når kalenderen ikke skal vises (slått av, veggskjerm, e-ink, logget ut). */
    fun oppdater() { scope.launch { lesNaa() } }

    suspend fun lesNaa() {
        tilgang = kilde.harTilgang()
        if (!skalLese) { tom(); return }
        les()
    }

    private suspend fun les() {
        val n = ++nr
        val t = naa(); val s = sone(); val dag = t.atZone(s).toLocalDate()
        try {
            if (synlig && stoppLytting == null) stoppLytting = kilde.lytt(::endret)
            val (r, ny) = withContext(arbeid) {
                // Ett døgn ekstra bakover: heldags hendelser ligger i UTC og kan være forskjøvet mot telefonens tid
                val r = kilde.les(t.minus(Duration.ofDays(1)), dag.plusDays(31).atStartOfDay(s).toInstant())
                r to kalenderRader(r, t, s)
            }
            if (n != nr) return   // slått av, eller en nyere lesing er i gang
            raa = r; lestDag = dag; rader = ny; lesefeil = false
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            // Logges ikke: ingenting fra kalenderen skal ut av telefonen
            if (n != nr) return
            tilgang = kilde.harTilgang()
            if (tilgang) lesefeil = true else tom()
        }
    }

    /** En synkronisering gir mange beskjeder på rad: les én gang når det blir stille. */
    private fun endret() {
        ventendeLesing?.cancel()
        ventendeLesing = scope.launch { delay(500); lesNaa() }
    }

    private fun stopp() { ventendeLesing?.cancel(); stoppLytting?.invoke(); stoppLytting = null }
    private fun tom() { nr++; stopp(); raa = emptyList(); lestDag = null; rader = null; lesefeil = false }
    private fun settAv(v: Boolean) { av = v; skrivValg("kalender", if (v) "av" else "pa") }

    // ---------- tilgangen ----------

    private var kunneSporreFor = false
    private var venterPaTillatelse = false

    fun slaPa() { settAv(false); oppdater() }
    fun slaAv() { settAv(true); tom() }

    /** Rett før Android spør. `kanSporre`: shouldShowRequestPermissionRationale. */
    fun sporNa(kanSporre: Boolean) { kunneSporreFor = kanSporre }

    /**
     * Svaret fra Android. Nei: raden forsvinner, og kalenderen kan slås på i Innstillinger.
     * Gir true når Android sa nei uten å spørre (avslått for godt): da må telefonens tillatelser åpnes.
     */
    fun svar(ja: Boolean, kanSporre: Boolean): Boolean {
        val for_ = kunneSporreFor
        kunneSporreFor = false
        val harSvartFor = lesValg("kalender-svart") != null
        if (ja || for_ || kanSporre) skrivValg("kalender-svart", "ja")
        if (ja) { slaPa(); return false }
        slaAv()
        venterPaTillatelse = !for_ && !kanSporre && harSvartFor
        return venterPaTillatelse
    }
}

// ---------- mot Android ----------

internal tailrec fun Context.aktivitet(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.aktivitet()
    else -> null
}

/** Slår på kalenderen, og spør Android om tilgang når den mangler. Brukes av raden på forsiden og av bryteren. */
@Composable
fun kalenderPa(k: Kalender): () -> Unit {
    val ctx = LocalContext.current
    fun kanSporre() = ctx.aktivitet()?.shouldShowRequestPermissionRationale(Manifest.permission.READ_CALENDAR) == true
    val spor = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ja ->
        if (k.svar(ja, kanSporre())) runCatching {
            ctx.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", ctx.packageName, null)))
        }
    }
    return {
        if (k.tilgang) k.slaPa() else {
            k.sporNa(kanSporre())
            spor.launch(Manifest.permission.READ_CALENDAR)
        }
    }
}

/** Åpner hendelsen i telefonens kalenderapp – akkurat den gjentakelsen som sto på raden. false: ingen app kunne åpne den. */
fun apneHendelse(ctx: Context, h: Hendelse): Boolean {
    val hendelse = Intent(Intent.ACTION_VIEW, ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, h.id))
        .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, h.raaFra)
        .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, h.raaTil)
    // Kan ikke appen vise én hendelse, åpnes kalenderen på dagen
    val dagen = Intent(Intent.ACTION_VIEW, CalendarContract.CONTENT_URI.buildUpon().appendPath("time")
        .also { ContentUris.appendId(it, h.start.toEpochMilli()) }.build())
    return listOf(hendelse, dagen).any { runCatching { ctx.startActivity(it) }.isSuccess }
}
