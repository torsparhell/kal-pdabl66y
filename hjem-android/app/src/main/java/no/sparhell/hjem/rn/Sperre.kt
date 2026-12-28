package no.sparhell.hjem.rn

/**
 * Hva profilen på telefonen får. Alle telefonene bruker samme innlogging, så dette må ligge her og ikke i React Native, der
 * koden kan komme over nett. Samme regler som `RNBro.kanBruke` på iPhone, og strengere på to punkter: Elisabeths egne apper
 * hentes aldri på Android, og e-post og penger hentes ikke for noen (siden viser tydelige eksempler).
 */
class Sperre(private val profil: () -> String, private val rad: () -> Kart?, private val tillatt: () -> Tillatt) {
    val tor get() = profil() == "Tor"

    private fun liste(n: String) = (rad()?.get(n) as? List<*>)?.filterIsInstance<String>().orEmpty()

    fun kanBruke(kilde: String): Boolean {
        if (aldri(kilde)) return false
        if (tor) return true
        if (kilde in liste("av")) return false
        if (kilde in liste("paa")) return true
        // «loft.okter» følger «loft»
        val grunn = kilde.takeWhile { it != '.' && it != ':' }
        if (grunn != kilde && !kanBruke(grunn)) return false
        return kilde !in HENNES_AV && tillatt().kilder[kilde]?.kunTor != true
    }

    /** Kilden en tabell hører til. En ukjent tabell er bare for Tor. */
    fun kanBrukeTabell(t: String): Boolean {
        if (aldriTabell(t)) return false
        if (tor || t.startsWith("gjory_") || t in LESBARE) return true
        val navn = tillatt().kilder.filterValues { it.tabell == t }.keys
        return navn.isNotEmpty() && navn.all(::kanBruke)
    }

    companion object {
        /** Ligger fast i appen. Raden på serveren kan ikke åpne dette. */
        fun aldri(kilde: String) = kilde.startsWith("elisabeth") || kilde.startsWith("helse") || kilde.startsWith("epost") || kilde in LAAST
        private val LAAST = setOf("post", "postantall", "penger", "pengeframdrift", "formuehistorikk", "formueretning", "bilag")
        /** Av for Elisabeth til Tor slår det på: jobb og forening, huset, bilen og treningen hans */
        private val HENNES_AV = setOf("gjoremaltall", "vakter", "kalender", "kalendere", "gjoremal", "moter", "posisjoner", "hjemsted", "poeng", "kjeder", "plakat", "dagsverk",
            "bil", "biler", "hus", "loft", "okter", "frikjop", "avvik", "seogse", "printer", "romstasjon", "stovsugerkart", "ki", "regnskap")
        /** Tabellene koden over nett kan lese uten at serveren sier det */
        val LESBARE = setOf("hjem_liste", "hjem_beskjed", "hjem_fullfort")
        val GJORY = setOf("gjory_oppgaver", "gjory_historikk", "gjory_rom", "gjory_oppsett", "gjory_personer")
        /** Aldri, uansett hva raden «hjem.tillatt» sier */
        fun aldriTabell(t: String) = listOf("vaner", "elisabeth", "trening", "mat_", "config", "ctx", "brev_", "konto", "token", "nokkel", "hjem_innstillinger", "symptom", "hard75", "budsjett", "fiken").any { it in t.lowercase() }
        fun gyldigTabell(t: String) = Regex("[A-Za-z0-9_/]{1,79}").matches(t)
    }
}

/** Raden «hjem.tillatt»: det siden får lese ut over det som ligger i appen. Siden kan ikke skrive den. */
data class Tillatt(val kilder: Map<String, Kilde> = emptyMap(), val tabeller: Set<String> = emptySet()) {
    data class Kilde(val tabell: String, val valg: Map<String, String>, val hvert: Double, val kunTor: Boolean)
    companion object {
        fun av(v: Any?): Tillatt {
            val o = Json.kart(v) ?: return Tillatt()
            val kilder = Json.kart(o["kilder"]).orEmpty().mapNotNull { (navn, x) ->
                val k = Json.kart(x) ?: return@mapNotNull null
                val tabell = k["tabell"] as? String ?: return@mapNotNull null
                // «vern» er e-post, penger eller Elisabeths egne ting. Ingen av dem hentes på Android.
                if ((k["vern"] as? String) != null || Sperre.aldri(navn) || Sperre.aldriTabell(tabell) || !Sperre.gyldigTabell(tabell)) return@mapNotNull null
                val valg = Json.kart(k["valg"]).orEmpty().mapNotNull { (n, w) -> (w as? String)?.let { n to it } }.toMap()
                navn to Kilde(tabell, valg, (k["hvert"] as? Double) ?: 300.0, k["kunTor"] == true)
            }.toMap()
            return Tillatt(kilder, (o["tabeller"] as? List<*>)?.filterIsInstance<String>()?.filter { !Sperre.aldriTabell(it) && Sperre.gyldigTabell(it) }?.toSet().orEmpty())
        }
    }
}
