package no.sparhell.handlefelles

import android.content.SharedPreferences
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.materialIcon
import androidx.compose.material.icons.materialPath
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL

/** Sidetitlene. Hentes av enheten selv: bare https, 8 sekunder, høyst 256 kB, uten informasjonskapsler, og huskes. */
object HandleLenker {
    private const val STORST = 256 * 1024
    private val titler = mutableStateMapOf<String, String>()
    /** Det som ikke ga noen tittel, prøves ikke igjen før appen startes på nytt */
    private val provd = mutableSetOf<String>()
    private var prefs: SharedPreferences? = null

    fun init(p: SharedPreferences) {
        prefs = p
        p.all.forEach { (adresse, tittel) -> if (tittel is String) titler[adresse] = tittel }
    }

    /** Det korte navnet: det man skrev selv, ellers sidetittelen, ellers adressen, ellers domenet. */
    fun navn(l: HandleLenke): String = l.egenTekst.ifEmpty {
        val a = l.adresser[0]
        titler[a] ?: HandleLenke.fraSti(a) ?: HandleLenke.domene(a)
    }

    /** Vareteksten slik den vises der det ikke er en lenke å trykke på. Varer uten lenke står som de er. */
    fun kortnavn(tekst: String): String = HandleLenke.les(tekst)?.let { navn(it) } ?: tekst

    suspend fun hent(adresse: String) {
        val vert = HandleLenke.vert(adresse)
        // Ikke adresser i hjemmenettet, og ikke adresser med brukernavn i
        if (adresse in titler || adresse in provd || vert.endsWith(".local") || vert.none { it.isLetter() }) return
        if (runCatching { URL(adresse).userInfo }.getOrNull() != null) return
        provd.add(adresse)
        val raa = try {
            withContext(Dispatchers.IO) { last("https://" + adresse.substringAfter("://")) }
        } catch (e: java.io.IOException) {
            provd.remove(adresse)   // uten nett: navnet fra adressen står, og neste visning prøver igjen
            return
        } catch (e: kotlinx.coroutines.CancellationException) {
            provd.remove(adresse)
            throw e
        } catch (e: Exception) {
            return
        }
        val tittel = raa?.let { HandleLenke.ryddTittel(it, adresse) } ?: return
        if (titler.size >= 200) titler.keys.firstOrNull()?.let { titler.remove(it); prefs?.edit()?.remove(it)?.apply() }
        titler[adresse] = tittel
        prefs?.edit()?.putString(adresse, tittel)?.apply()
    }

    private fun last(adresse: String): String? {
        val frist = System.currentTimeMillis() + 8_000
        val c = URL(adresse).openConnection() as HttpURLConnection
        try {
            c.connectTimeout = 8_000
            c.readTimeout = 8_000
            c.setRequestProperty("Accept", "text/html")
            if (c.responseCode != 200 || c.contentType?.lowercase()?.startsWith("text/html") != true) return null
            val ut = ByteArrayOutputStream()
            val bit = ByteArray(8 * 1024)
            val tegnsett = if (c.contentType.lowercase().contains("8859")) Charsets.ISO_8859_1 else Charsets.UTF_8
            c.inputStream.use { inn ->
                while (ut.size() < STORST && System.currentTimeMillis() < frist) {
                    val n = inn.read(bit, 0, minOf(bit.size, STORST - ut.size()))
                    if (n < 0) break
                    ut.write(bit, 0, n)
                    // Tittelen står i hodet: slutt å laste når det er ferdig
                    if (String(bit, 0, n, Charsets.ISO_8859_1).contains("</head>", ignoreCase = true)) break
                }
            }
            return HandleLenke.tittelI(ut.toString(tegnsett.name()))
        } finally {
            c.disconnect()
        }
    }
}

/** «Åpne i ny fane»-symbolet (ligger ikke i material-icons-core). */
private val AapneSymbol = materialIcon("Filled.OpenInNew") {
    materialPath {
        moveTo(19f, 19f); horizontalLineTo(5f); verticalLineTo(5f); horizontalLineToRelative(7f); verticalLineTo(3f)
        horizontalLineTo(5f); curveToRelative(-1.11f, 0f, -2f, 0.9f, -2f, 2f); verticalLineToRelative(14f)
        curveToRelative(0f, 1.1f, 0.89f, 2f, 2f, 2f); horizontalLineToRelative(14f); curveToRelative(1.1f, 0f, 2f, -0.9f, 2f, -2f)
        verticalLineToRelative(-7f); horizontalLineToRelative(-2f); verticalLineToRelative(7f); close()
        moveTo(14f, 3f); verticalLineToRelative(2f); horizontalLineToRelative(3.59f); lineToRelative(-9.83f, 9.83f)
        lineToRelative(1.41f, 1.41f); lineTo(19f, 6.41f); verticalLineTo(10f); horizontalLineToRelative(2f); verticalLineTo(3f); close()
    }
}

/**
 * Varens navn i en rad. Uten lenke: bare teksten, som før. Med lenke: navnet og domenet i lenkefargen, og hele feltet
 * åpner adressen (avkryssing og Slett er egne knapper ved siden av).
 */
@Composable
fun HandleVareNavn(tekst: String, modifier: Modifier = Modifier) {
    val lenke = HandleLenke.les(tekst)
    if (lenke == null) {
        Text(tekst, modifier)
        return
    }
    LaunchedEffect(tekst) { if (lenke.egenTekst.isEmpty()) HandleLenker.hent(lenke.adresser[0]) }
    val aapne = LocalUriHandler.current
    val farge = MaterialTheme.colorScheme.primary
    val navn = HandleLenker.navn(lenke)
    Column(modifier) {
        lenke.adresser.forEachIndexed { nr, adresse ->
            val domene = HandleLenke.domene(adresse)
            Column(
                Modifier.fillMaxWidth().heightIn(min = 48.dp)
                    .clickable(onClickLabel = "Åpne lenken", role = Role.Button) {
                        // Ingen nettleser på enheten: ikke krasj
                        runCatching { aapne.openUri(adresse) }
                    },
                verticalArrangement = Arrangement.Center,
            ) {
                if (nr == 0 && navn != domene) Text(navn, color = farge, textDecoration = TextDecoration.Underline)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(AapneSymbol, contentDescription = null, tint = farge, modifier = Modifier.size(14.dp))
                    Text(domene, color = farge, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(start = 4.dp))
                }
            }
        }
    }
}
