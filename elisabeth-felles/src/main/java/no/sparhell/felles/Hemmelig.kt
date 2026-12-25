package no.sparhell.felles

import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Innloggingsnøklene (access/refresh) lagres kryptert med AES-GCM og en nøkkel i Android Keystore
 * (feiljakt 2026-12-07-gj-b38-08). Ingen nye avhengigheter. Gamle klartekst-nøkler flyttes stille over,
 * så hun blir ikke logget ut. Går krypteringen ikke (sjelden feil i Keystore), beholdes klarteksten
 * heller enn at hun logges ut.
 * Fra Vaner. Brukes når [AppInfo.krypterNokler] er sann; [les] leser både krypterte og vanlige nøkler, så ingen logges ut.
 */
object Hemmelig {
    interface Motor {
        fun krypter(data: ByteArray): ByteArray
        fun dekrypter(data: ByteArray): ByteArray
    }

    /** Android Keystore. Byttes ut i testene (Robolectric har ingen Keystore). */
    object KeystoreMotor : Motor {
        private const val ALIAS = "vaner-okt"
        private fun nokkel(): SecretKey {
            val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
            val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            gen.init(
                KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build(),
            )
            return gen.generateKey()
        }

        override fun krypter(data: ByteArray): ByteArray {
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.ENCRYPT_MODE, nokkel())
            return c.iv + c.doFinal(data)
        }

        override fun dekrypter(data: ByteArray): ByteArray {
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.DECRYPT_MODE, nokkel(), GCMParameterSpec(128, data, 0, 12))
            return c.doFinal(data, 12, data.size - 12)
        }
    }

    @Volatile var motor: Motor = KeystoreMotor

    private val NAVN = listOf("access", "refresh")

    /** Leser en nøkkel: kryptert hvis den finnes, ellers gammel klartekst. */
    fun les(p: SharedPreferences, navn: String): String? {
        p.getString("$navn.k", null)?.let { k ->
            return runCatching { String(motor.dekrypter(Base64.decode(k, Base64.NO_WRAP)), Charsets.UTF_8) }.getOrNull()
                ?: p.getString(navn, null)
        }
        return p.getString(navn, null)
    }

    /** Lagrer en nøkkel kryptert i [e]. Går krypteringen ikke, lagres den i klartekst så hun ikke logges ut. */
    fun skriv(e: SharedPreferences.Editor, navn: String, verdi: String) {
        val k = runCatching { Base64.encodeToString(motor.krypter(verdi.toByteArray(Charsets.UTF_8)), Base64.NO_WRAP) }.getOrNull()
        if (k != null) e.putString("$navn.k", k).remove(navn) else e.putString(navn, verdi).remove("$navn.k")
    }

    /** Flytter gamle klartekst-nøkler over til krypterte, uten å logge ut. Gjør ingenting når alt er kryptert. */
    fun migrer(p: SharedPreferences) {
        if (NAVN.none { p.contains(it) }) return
        val e = p.edit()
        NAVN.forEach { n -> p.getString(n, null)?.let { skriv(e, n, it) } }
        e.commit()
    }
}
