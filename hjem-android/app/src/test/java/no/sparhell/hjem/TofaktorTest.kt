package no.sparhell.hjem

import androidx.test.ext.junit.runners.AndroidJUnit4
import no.sparhell.tofaktor.HalvInnlogging
import no.sparhell.tofaktor.KodeFeil
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** Koden fra kode-appen (29.12.2026): riktig passord er bare halve innloggingen. Oppdiktede svar, ikke noe nett. */
@RunWith(AndroidJUnit4::class)
@org.robolectric.annotation.Config(sdk = [35])
class TofaktorTest {
    private fun nokkel(innhold: String) = "e30." + java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(innhold.toByteArray()) + ".x"
    private fun svar(aal: String, metode: String = "password", status: String = "verified") = JSONObject()
        .put("access_token", nokkel("""{"aal":"$aal","amr":[{"method":"$metode"}]}"""))
        .put("user", JSONObject("""{"email":"kari@example.com","factors":[{"id":"f1","factor_type":"totp","status":"$status"}]}"""))

    @Test
    fun bareUbekreftetOktMedKodeAppErHalv() {
        assertNotNull(HalvInnlogging.fra(svar("aal1"), null))
        assertNull("bekreftet med kode", HalvInnlogging.fra(svar("aal2", "totp"), null))
        assertNull("passkey", HalvInnlogging.fra(svar("aal1", "passkey"), null))
        assertNull("kode-appen er ikke bekreftet", HalvInnlogging.fra(svar("aal1", status = "unverified"), null))
        assertNull("uten kode-app", HalvInnlogging.fra(JSONObject().put("access_token", "x").put("user", JSONObject()), null))
        assertFalse(HalvInnlogging.bekreftet("ikke en nøkkel"))
    }

    @Test
    fun feilKodeProvesIgjenOgUtgattMaaLoggeInnPaaNytt() {
        val halv = HalvInnlogging.fra(svar("aal1"), null)!!
        var status = 422
        val post = { sti: String, innhold: JSONObject, _: String ->
            if (sti.endsWith("/challenge")) 200 to """{"id":"u1"}"""
            else if (innhold.getString("code") == "123456" && innhold.getString("challenge_id") == "u1") 200 to svar("aal2").toString()
            else status to "{}"
        }
        assertFalse(assertThrows(KodeFeil::class.java) { halv.bekreft("999999", post) }.utgatt)
        status = 403
        assertTrue(assertThrows(KodeFeil::class.java) { halv.bekreft("999999", post) }.utgatt)
        assertTrue(HalvInnlogging.bekreftet(halv.bekreft("123456", post).getString("access_token")))
        assertEquals("kari@example.com", halv.epost)
    }
}
