package no.sparhell.hjem.rn

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** Det forhåndsvisningene kan hente. Byttes ut i prøvene. */
interface RNKilder {
    /** Navnet på kilden → dataene i formen fra hjem-rn/fliser/data.ts. null: finnes ikke her («mangler»). */
    suspend fun hent(navn: String): Any?
    /** En kilde fra raden «hjem.tillatt» */
    suspend fun tabell(k: Tillatt.Kilde): Any?
}

/**
 * Data til de levende forhåndsvisningene. En kilde hentes bare når en flis på skjermen ønsker den, og bare når profilen har
 * tilgang (`Sperre`). Formene er de samme som `RNData` på iPhone sender.
 */
class RNData(
    private val scope: CoroutineScope,
    private val sperre: Sperre,
    private val tillatt: () -> Tillatt,
    private val kilder: RNKilder,
    private val si: (Kart) -> Unit,
    private val feiltekst: (Exception) -> Pair<String, String>,
) {
    private val jobber = HashMap<String, Job>()
    private var onsket: Set<String> = emptySet()

    fun onsk(navn: List<String>) {
        val ny = navn.filter { it.length < 80 }.toSet()
        for (n in jobber.keys.toList()) if (n !in ny) jobber.remove(n)?.cancel()
        onsket = ny
        for (n in ny) if (jobber[n]?.isActive != true) start(n)
    }
    /** Siden er startet på nytt, eller tilgangen er endret: alt sendes igjen */
    fun paaNytt() { val n = onsket.toList(); stopp(); onsk(n) }
    fun oppdater(n: String) { jobber.remove(n)?.cancel(); if (n in onsket) start(n) }
    fun stopp() { jobber.values.forEach { it.cancel() }; jobber.clear(); sendt.clear(); onsket = emptySet() }

    /** Det siden sist fikk om hver kilde. Det samme sendes aldri to ganger: siden tegner på nytt av hver melding, og en flis som da ber
     *  om kilden igjen, ville ellers gått i ring med appen. */
    private val sendt = HashMap<String, Kart>()
    private fun meld(n: String, resten: Kart) {
        if (sendt[n] == resten) return
        sendt[n] = resten
        si(mapOf("type" to "kilde", "navn" to n) + resten + (if (resten["status"] == "klar") mapOf("hentet" to System.currentTimeMillis().toDouble()) else emptyMap()))
    }

    private fun start(n: String) {
        val egen = tillatt().kilder[n]
        // Spørres før noe hentes. Det som ikke er lov, kommer aldri inn i appen.
        if (!sperre.kanBruke(n) || (egen == null && n !in NAVN)) { meld(n, mapOf("status" to "mangler")); return }
        jobber[n] = scope.launch {
            var har = sendt[n]?.get("status") == "klar"
            if (!har) meld(n, mapOf("status" to "henter"))
            while (isActive) {
                try {
                    val d = if (egen != null) kilder.tabell(egen) else kilder.hent(n)
                    // Tilgangen kan være tatt bort mens svaret var på vei
                    if (!sperre.kanBruke(n)) { meld(n, mapOf("status" to "mangler")); return@launch }
                    if (d == null) meld(n, mapOf("status" to "mangler")) else meld(n, mapOf("status" to "klar", "data" to d))
                    har = d != null
                } catch (e: CancellationException) { throw e } catch (e: Exception) {
                    if (!har) meld(n, mapOf("status" to "feil", "feil" to feiltekst(e).first))
                }
                delay(((egen?.hvert ?: HVERT[n] ?: 300.0).coerceIn(15.0, 3600.0) * 1000).toLong())
            }
        }
    }

    companion object {
        val NAVN = listOf("vaer", "handleliste", "handleliste.pleier", "huskeliste", "beskjeder", "hus", "skjerm")
        private val HVERT = mapOf("vaer" to 900.0, "hus" to 60.0, "skjerm" to 3600.0)
    }
}
