package no.sparhell.hjem

import android.Manifest
import android.app.Application
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.ProviderInfo
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.provider.CalendarContract
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZoneOffset

/** Oppdiktet kalender. */
class FalskKalender(var tilgang: Boolean = true, var hendelser: List<RaaHendelse> = emptyList()) : KalenderKilde {
    var lest = 0
    var lyttere = 0
    var feil: Exception? = null
    var endret: () -> Unit = {}
    override fun harTilgang() = tilgang
    override fun les(fra: Instant, til: Instant): List<RaaHendelse> { lest++; feil?.let { throw it }; return hendelser }
    override fun lytt(endret: () -> Unit): () -> Unit { lyttere++; this.endret = endret; return { lyttere-- } }
}

private val oslo = ZoneId.of("Europe/Oslo")
fun raaTid(t: String, start: String, slutt: String, sone: ZoneId = oslo, id: Long = t.hashCode().toLong()) = RaaHendelse(id, t,
    LocalDateTime.parse(start).atZone(sone).toInstant().toEpochMilli(), LocalDateTime.parse(slutt).atZone(sone).toInstant().toEpochMilli(), false, 0xFF2F5D8A.toInt())
/** Heldags slik telefonen lagrer det: midnatt UTC, og sluttdagen er dagen etter den siste */
fun raaDag(t: String, fra: String, til: String) = RaaHendelse(t.hashCode().toLong(), t, LocalDate.parse(fra).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
    LocalDate.parse(til).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(), true, 0xFF1E7D3C.toInt())

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class KalenderTest {
    private fun kl(t: String, sone: ZoneId = oslo) = LocalDateTime.parse(t).atZone(sone).toInstant()
    private fun vist(naa: String, vararg r: RaaHendelse, sone: ZoneId = oslo) =
        kalenderRader(r.toList(), kl(naa, sone), sone).map { it.naar + " " + it.h.tittel }

    // ---------- utvelgelsen ----------

    @Test fun `i dag og i morgen, uten det som er over og det som er senere`() {
        assertEquals(listOf("11:00 Pågår", "17:00 Middag", "i morgen Tur"), vist("2027-03-02T12:00",
            raaTid("Tur", "2027-03-03T09:00", "2027-03-03T10:00"), raaTid("Middag", "2027-03-02T17:00", "2027-03-02T18:00"),
            raaTid("Over", "2027-03-02T08:00", "2027-03-02T12:00"), raaTid("Pågår", "2027-03-02T11:00", "2027-03-02T13:00"),
            raaTid("Senere", "2027-03-04T00:00", "2027-03-04T01:00")))
    }

    @Test fun `ingen i dag eller i morgen gir den neste, og ingen hendelser gir ingen rader`() {
        assertEquals(listOf("5. mars Neste"), vist("2027-03-02T12:00", raaTid("Etter", "2027-03-06T10:00", "2027-03-06T11:00"), raaTid("Neste", "2027-03-05T10:00", "2027-03-05T11:00")))
        assertEquals(emptyList<String>(), vist("2027-03-02T12:00"))
        assertEquals(emptyList<String>(), vist("2027-03-02T12:00", raaTid("Over", "2027-03-02T08:00", "2027-03-02T09:00")))
    }

    @Test fun `heldags staar foerst, hele dagen, og er borte ved midnatt`() {
        val b = raaDag("Bursdag", "2027-03-02", "2027-03-03"); val m = raaTid("Middag", "2027-03-02T17:00", "2027-03-02T18:00")
        assertEquals(listOf("i dag Bursdag", "17:00 Middag"), vist("2027-03-02T00:00", m, b))
        assertEquals(listOf("i dag Bursdag"), vist("2027-03-02T23:59", m, b))   // 23:59 i Oslo: UTC-døgnet varer en time til
        assertEquals(emptyList<String>(), vist("2027-03-03T00:00", m, b))       // og 00:00 i Oslo er før midnatt UTC
        assertEquals(listOf("i morgen Bursdag"), vist("2027-03-01T23:59", b))
    }

    @Test fun `heldags er riktig dag ogsaa vest og oest for oss`() {
        for (s in listOf("America/Los_Angeles", "Pacific/Auckland")) {
            val z = ZoneId.of(s); val b = raaDag("Bursdag", "2027-03-02", "2027-03-03")
            assertEquals(s, listOf("i dag Bursdag"), vist("2027-03-02T00:00", b, sone = z))
            assertEquals(s, listOf("i dag Bursdag"), vist("2027-03-02T23:59", b, sone = z))
            assertEquals(s, emptyList<String>(), vist("2027-03-03T00:00", b, sone = z))
        }
    }

    @Test fun `flerdagers staar paa i dag til den er slutt`() {
        val f = raaDag("Ferie", "2027-03-01", "2027-03-04"); val r = raaTid("Nattog", "2027-03-02T22:00", "2027-03-03T07:00")
        assertEquals(listOf("i morgen Ferie"), vist("2027-02-28T10:00", f, r))
        assertEquals(listOf("i dag Ferie", "22:00 Nattog"), vist("2027-03-02T10:00", f, r))
        assertEquals(setOf("i dag Ferie", "i dag Nattog"), vist("2027-03-03T06:00", f, r).toSet())
        assertEquals(listOf("i dag Ferie"), vist("2027-03-03T12:00", f, r))
        assertEquals(emptyList<String>(), vist("2027-03-04T00:00", f, r))
    }

    @Test fun `doegnene der klokka stilles`() {
        // Sommertid 28.03.2027 (23 timer) og vintertid 31.10.2027 (25 timer)
        for ((d, neste) in listOf("2027-03-28" to "2027-03-29", "2027-10-31" to "2027-11-01")) {
            val b = raaDag("Heldags", d, neste); val i = raaTid("I morgen", "${neste}T00:30", "${neste}T01:30")
            assertEquals(d, listOf("i dag Heldags", "i morgen I morgen"), vist("${d}T00:00", b, i))
            assertEquals(d, listOf("i dag Heldags", "i morgen I morgen"), vist("${d}T23:59", b, i))
            assertEquals(d, listOf("00:30 I morgen"), vist("${neste}T00:00", b, i))
            val h = tilHendelser(listOf(b), oslo).single()
            assertEquals(LocalDate.parse(d).atStartOfDay(oslo).toInstant(), h.start); assertEquals(LocalDate.parse(neste).atStartOfDay(oslo).toInstant(), h.slutt)
        }
    }

    @Test fun `avlyst og avslaatt er borte, gjentakelser staar hver for seg, og farge og navn er alltid der`() {
        val a = raaTid("A", "2027-03-02T14:00", "2027-03-02T15:00")
        val r = kalenderRader(listOf(a.copy(id = 1, avlyst = true), a.copy(id = 2, avslatt = true), a.copy(id = 3, tittel = "  ", farge = 0x00112233),
            raaTid("Trening", "2027-03-02T18:00", "2027-03-02T19:00", id = 4), raaTid("Trening", "2027-03-03T18:00", "2027-03-03T19:00", id = 4)), kl("2027-03-02T12:00"), oslo)
        assertEquals(listOf("14:00 Uten tittel", "18:00 Trening", "i morgen Trening"), r.map { it.naar + " " + it.h.tittel })
        assertEquals(3, r.map { it.id }.toSet().size)
        assertEquals(0xFF112233.toInt(), r[0].h.farge)
    }

    // ---------- tilgang og oppdatering ----------

    private val valg = mutableMapOf<String, String>()
    private var aktiv = true
    private fun TestScope.kalender(k: KalenderKilde, start: Instant = kl("2027-03-02T12:00")) = Kalender(backgroundScope, k, { aktiv }, { valg[it] }, { n, v -> valg[n] = v },
        StandardTestDispatcher(testScheduler), { start.plusMillis(testScheduler.currentTime) }, { oslo })
    private val middag = raaTid("Middag", "2027-03-02T17:00", "2027-03-02T18:00")

    @Test fun `uten tilgang leses ingenting, ja leser, og nei tar bort raden til bryteren brukes`() = runTest {
        val f = FalskKalender(tilgang = false, hendelser = listOf(middag)); val k = kalender(f)
        backgroundScope.launch { k.folg() }; runCurrent()
        assertFalse(k.tilgang); assertFalse(k.av); assertEquals(0, f.lest); assertEquals(0, f.lyttere)
        k.sporNa(false); assertFalse(k.svar(ja = false, kanSporre = true)); runCurrent()
        assertTrue(k.av); assertEquals("av", valg["kalender"])
        assertTrue(kalender(f).av)   // husket til neste gang appen åpnes
        f.tilgang = true; k.sporNa(true); assertFalse(k.svar(ja = true, kanSporre = false)); runCurrent()
        assertTrue(k.pa); assertEquals(listOf("Middag"), k.rader?.map { it.h.tittel })
        k.slaAv(); assertNull(k.rader); assertFalse(k.pa); assertEquals(0, f.lyttere)
    }

    @Test fun `avslaatt for godt aapner tillatelsene, og kalenderen er paa naar tilgangen ble gitt der`() = runTest {
        val f = FalskKalender(tilgang = false, hendelser = listOf(middag)); val k = kalender(f)
        k.sporNa(false); assertFalse(k.svar(false, true))    // første nei
        k.sporNa(true); assertFalse(k.svar(false, false))    // andre nei: brukeren svarte nettopp, ikke send videre
        k.sporNa(false); assertTrue(k.svar(false, false))    // nå spør ikke Android lenger
        assertTrue(k.av)
        f.tilgang = true
        backgroundScope.launch { k.folg() }; runCurrent()    // tilbake i appen
        assertTrue(k.pa); assertEquals(1, k.rader?.size)
    }

    @Test fun `bare lukket sporsmaalet sender ingen til tillatelsene`() = runTest {
        val k = kalender(FalskKalender(tilgang = false))
        repeat(2) { k.sporNa(false); assertFalse(k.svar(false, false)) }
    }

    @Test fun `leser naar kalenderen endres, og tar bort det som er over`() = runTest {
        val f = FalskKalender(hendelser = listOf(middag)); val k = kalender(f, kl("2027-03-02T17:58"))
        val j = backgroundScope.launch { k.folg() }; runCurrent()
        assertEquals(1, f.lest); assertEquals(1, f.lyttere); assertEquals(1, k.rader?.size)
        f.hendelser = listOf(middag, raaTid("Kino", "2027-03-02T20:00", "2027-03-02T22:00"))
        repeat(5) { f.endret() }; advanceTimeBy(600)
        assertEquals(2, f.lest); assertEquals(listOf("Middag", "Kino"), k.rader?.map { it.h.tittel })
        advanceTimeBy(120_000)
        assertEquals(2, f.lest); assertEquals(listOf("Kino"), k.rader?.map { it.h.tittel })
        j.cancel(); runCurrent(); assertEquals(0, f.lyttere)
    }

    @Test fun `ved midnatt leses den nye dagen`() = runTest {
        val f = FalskKalender(hendelser = listOf(raaTid("Tur", "2027-03-03T09:00", "2027-03-03T10:00"))); val k = kalender(f, kl("2027-03-02T23:59"))
        backgroundScope.launch { k.folg() }; runCurrent()
        assertEquals("i morgen", k.rader?.single()?.naar)
        advanceTimeBy(60_100)
        assertEquals("09:00", k.rader?.single()?.naar); assertEquals(2, f.lest)
    }

    @Test fun `veggskjerm, e-ink og utlogget leser aldri og tømmer det som sto der`() = runTest {
        val f = FalskKalender(hendelser = listOf(middag)); val k = kalender(f)
        k.lesNaa(); assertEquals(1, k.rader?.size)
        aktiv = false; k.lesNaa()
        assertNull(k.rader); assertEquals(1, f.lest); assertFalse(k.maaLeses)
    }

    @Test fun `en feil lar det som sto der staa`() = runTest {
        val f = FalskKalender(hendelser = listOf(middag)); val k = kalender(f)
        k.lesNaa(); f.feil = IllegalStateException("oppdiktet"); k.lesNaa()
        assertTrue(k.lesefeil); assertEquals(1, k.rader?.size)
        f.feil = null; k.lesNaa(); assertFalse(k.lesefeil)
        f.feil = SecurityException("oppdiktet"); f.tilgang = false; k.lesNaa()
        assertFalse(k.lesefeil); assertNull(k.rader)
    }

    @Test fun `bare valget lagres, aldri noe fra kalenderen`() = runTest {
        val k = kalender(FalskKalender(hendelser = listOf(middag)))
        k.slaPa(); runCurrent(); k.slaAv(); k.sporNa(true); k.svar(true, false); runCurrent()
        assertEquals(mapOf("kalender" to "pa", "kalender-svart" to "ja"), valg)
    }

    // ---------- mot Android, med en oppdiktet kalender på telefonen ----------

    class Telefon : ContentProvider() {
        override fun onCreate() = true
        override fun query(uri: Uri, felt: Array<String>?, utvalg: String?, a: Array<String>?, sort: String?): Cursor {
            spurt = uri; Companion.utvalg = utvalg
            return MatrixCursor(felt!!).apply { rader.forEach { r -> addRow(felt.map { r[it] }) } }
        }
        override fun getType(uri: Uri): String? = null
        override fun insert(uri: Uri, v: ContentValues?): Uri = throw AssertionError("skriver")
        override fun delete(uri: Uri, s: String?, a: Array<String>?): Int = throw AssertionError("sletter")
        override fun update(uri: Uri, v: ContentValues?, s: String?, a: Array<String>?): Int = throw AssertionError("endrer")
        companion object { var rader = listOf<Map<String, Any?>>(); var spurt: Uri? = null; var utvalg: String? = null }
    }

    @Test fun `telefonens felter leses riktig`() {
        val app = ApplicationProvider.getApplicationContext<Application>()
        TelefonKalender.init(app)
        assertFalse(TelefonKalender.harTilgang())
        shadowOf(app).grantPermissions(Manifest.permission.READ_CALENDAR)
        assertTrue(TelefonKalender.harTilgang())
        Robolectric.buildContentProvider(Telefon::class.java).create(ProviderInfo().apply { authority = CalendarContract.AUTHORITY })
        fun rad(id: Long, vararg f: Pair<String, Any?>) = mapOf<String, Any?>("event_id" to id, "title" to "Oppdiktet $id", "begin" to 1000L, "end" to 2000L,
            "allDay" to 0, "displayColor" to -65536, "eventStatus" to null, "selfAttendeeStatus" to null) + f
        Telefon.rader = listOf(rad(1), rad(2, "eventStatus" to 2), rad(3, "selfAttendeeStatus" to 2), rad(4, "allDay" to 1, "eventStatus" to 1, "selfAttendeeStatus" to 1, "title" to null))
        val r = TelefonKalender.les(Instant.ofEpochMilli(500), Instant.ofEpochMilli(9000))
        assertEquals("content://com.android.calendar/instances/when/500/9000", Telefon.spurt.toString())
        assertEquals("visible = 1", Telefon.utvalg)
        assertEquals(RaaHendelse(1, "Oppdiktet 1", 1000, 2000, false, -65536), r[0])
        assertEquals(listOf(false, true, false, false), r.map { it.avlyst }); assertEquals(listOf(false, false, true, false), r.map { it.avslatt })
        assertTrue(r[3].heldag); assertNull(r[3].tittel)
    }

    @Test fun `trykk aapner akkurat den gjentakelsen`() {
        val app: Context = ApplicationProvider.getApplicationContext<Application>()
        val akt = Robolectric.buildActivity(android.app.Activity::class.java).setup().get()
        assertTrue(apneHendelse(akt, tilHendelser(listOf(raaTid("Trening", "2027-03-03T18:00", "2027-03-03T19:00", id = 4)), oslo).single()))
        val i = shadowOf(app as Application).nextStartedActivity
        assertEquals(Intent.ACTION_VIEW, i.action); assertEquals("content://com.android.calendar/events/4", i.data.toString())
        assertEquals(kl("2027-03-03T18:00").toEpochMilli(), i.getLongExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, 0))
        assertEquals(kl("2027-03-03T19:00").toEpochMilli(), i.getLongExtra(CalendarContract.EXTRA_EVENT_END_TIME, 0))
    }
}
