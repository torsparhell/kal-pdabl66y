package no.sparhell.hjem

import no.sparhell.hjem.rn.RNHjemme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.robolectric.annotation.Config
import java.io.ByteArrayOutputStream
import java.io.File

@RunWith(AndroidJUnit4::class) @Config(sdk = [35])
class StoppsporTest {
    private class P { val o = ByteArrayOutputStream()
        fun v(x: Long) { var n = x; while (n and 127L.inv() != 0L) { o.write(((n and 127) or 128).toInt()); n = n ushr 7 }; o.write(n.toInt()) }
        fun tall(nr: Int, x: Long) = apply { v((nr shl 3).toLong()); v(x) }
        fun del(nr: Int, b: ByteArray) = apply { v(((nr shl 3) or 2).toLong()); v(b.size.toLong()); o.write(b) }
        fun tekst(nr: Int, s: String) = del(nr, s.toByteArray())
        val ut get() = o.toByteArray() }

    @Test fun baretraadenSomStoppetOgBareNavnene() {
        fun ramme(fil: String, navn: String) = P().tall(1, 0x4ec135).tekst(4, navn).tekst(6, fil).ut
        fun trad(id: Long, navn: String, vararg r: ByteArray) = P().tall(1, id).del(2, P().tall(1, id).tekst(2, navn).also { p -> r.forEach { p.del(4, it) } }.del(5, "hemmelig minne".toByteArray()).ut).ut
        val d = P().tall(1, 1).tall(6, 42).del(10, P().tall(1, 11).tekst(2, "SIGSEGV").tekst(4, "SEGV_MAPERR").ut).tekst(14, "hemmelig melding")
            .del(16, trad(7, "main", ramme("/system/lib64/libc.so", "poll"))).del(16, trad(42, "mqt_v_js", ramme("/data/app/x/base.apk!libreactnative.so", "facebook::react::Scheduler"))).ut
        val t = Stoppspor.krasj(d)
        assertEquals("mqt_v_js: SIGSEGV SEGV_MAPERR\n#00 base.apk!libreactnative.so facebook::react::Scheduler (4ec135)", t)
    }
    @Test fun frysTarBareTraadeneSomTeller() {
        val t = Stoppspor.frys("hode\n\n\"main\" prio=5\n  at a.b\n\n\"annen\" prio=5\n  at c.d\n\n\"mqt_v_js\" prio=5\n  at e.f\n\n")
        assertTrue("a.b" in t && "e.f" in t); assertFalse("c.d" in t); assertEquals("uten spor", Stoppspor.frys(""))
    }
    @Test fun usendteEndringerFinnesUtenAtSidenErApnet() {
        val f = File.createTempFile("rnrader", ".json")
        assertFalse(RNHjemme.harUsendt(File("/finnes/ikke")))
        f.writeText("""{"rader":{},"usendt":[]}"""); assertFalse(RNHjemme.harUsendt(f))
        f.writeText("""{"rader":{},"usendt":["hjem.prove.rn.vegg.gang.Tor.borte"]}"""); assertTrue(RNHjemme.harUsendt(f)); f.delete()
    }
}
