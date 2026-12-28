package no.sparhell.hjem.rn

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.json.JSONObject

/** Det broen trenger fra telefonen rundt. Byttes ut i prøvene. */
interface RNTelefon {
    val profil: String
    val innlogget: Boolean
    val frakoblet: String?
    val versjon: String
    /** Trygge kanter i punkter: topp, bunn, venstre, hoyre */
    val kant: Kart
    val mork: Boolean
    val kodeinfo: Kart
    fun husk(): Kart
    fun husk(navn: String, verdi: String?)
    fun lukkSide()
    /** Androids egen datovelger. null: avbrutt. */
    suspend fun velgDato(ms: Double): Double?
    /** Tabellene siden får lese. Kalles først etter at `Sperre` har sagt ja. */
    suspend fun rest(metode: String, tabell: String, valg: Map<String, String>): Any?
    fun logg(sted: String, melding: String)
}

/**
 * Broen mellom React Native og Hjemme for Android (Tor 28.12.2026). Samme meldinger og svar som `RNBro` på iPhone, så siden
 * «Fliser til iPaden» er den samme koden. Koden kan komme over nett og får derfor bare det som står her: sine egne rader,
 * kildene profilen har tilgang til, og å lukke siden. Innloggingen gis aldri fra seg. Kalles bare på hovedtråden.
 */
class RNBro(
    private val scope: CoroutineScope,
    private val telefon: RNTelefon,
    nett: RadNett,
    lager: RadLager,
    kilder: RNKilder,
    private val send: (JSONObject) -> Unit,
    iso: () -> String,
    private val feiltekst: (Exception) -> Pair<String, String>,
    private val oppe: () -> Unit,
    private val feilet: () -> Unit,
) {
    private var klar = false
    var dybde = 0; private set
    var tillatt = Tillatt(); private set
    /** Radene om veggene: navn, mål, hva de viser, og flisene på den vanlige veggen */
    private var vegger: Kart = Json.kart(lager.les()?.get("vegger")).orEmpty()
    val rader = RNRader(nett, object : RadLager {
        override fun les() = lager.les()
        override fun skriv(v: Kart) = lager.skriv(v + ("vegger" to vegger))
    }, scope, ::si, telefon::logg, iso, feiltekst)
    val sperre = Sperre({ telefon.profil }, { Json.kart(rader.rader[Rad.HENNES]) }, { tillatt })
    private val data = RNData(scope, sperre, { tillatt }, kilder, ::si, feiltekst)
    private var sistMeldt: Kart? = null

    init { rader.etterRad = { id -> if (id == Rad.HENNES) data.paaNytt() } }

    private fun si(o: Kart) { if (klar) send(Json.ut(o) as JSONObject) }
    private fun svar(nr: Int, v: Any? = true) { if (nr != 0) si(mapOf("type" to "svar", "nr" to nr, "svar" to v)) }
    private fun svarFeil(nr: Int, hva: String) { if (nr != 0) si(mapOf("type" to "svar", "nr" to nr, "feil" to hva)) }

    // ---------- veggene ----------

    /** Radene som ikke er sidens egne: «hjem.vegger.…», de gamle «hjem.vegg.…», og hva siden får lese */
    fun taAndre(nye: Kart) {
        val t = Tillatt.av(Json.kart(nye[Rad.TILLATT])?.get("v"))
        if (t != tillatt) { tillatt = t; si(mapOf("type" to "tillatt", "kilder" to t.kilder.keys.sorted())); data.paaNytt() }
        val v = nye.filterKeys { it.startsWith(Rad.VEGGER) || it.startsWith("hjem.vegg.") || it == "hjem.prove.valg" }
        if (v != vegger) { vegger = v; rader.lagre(); startrader().forEach { (id, f) -> if (id !in rader.rader) si(mapOf("type" to "rad", "id" to id, "v" to f)) }; meldTilstand() }
    }
    fun taAndre(id: String, d: Any?) = taAndre(vegger + mapOf(Rad.TILLATT to (if (id == Rad.TILLATT) d else null)).filterValues { it != null } + (if (id == Rad.TILLATT) emptyMap() else mapOf(id to d)))

    private fun v(id: String): Any? = Json.kart(vegger[id])?.get("v")
    /** Id → navn, i den rekkefølgen de ble laget */
    private fun alle(): List<Triple<String, String, Boolean>> {
        val l = vegger.keys.filter { it.startsWith(Rad.VEGGER) }.map { it.removePrefix(Rad.VEGGER) }.filter { Regex("[A-Za-z0-9]+").matches(it) }
            .mapNotNull { id -> Json.kart(v(Rad.VEGGER + id))?.let { Triple(id, it["navn"] as? String ?: "iPad", it["laget"] as? String ?: "") } }
            .sortedWith(compareBy({ it.third }, { it.first })).map { Triple(it.first, it.second, false) }
        // Veggen fra før det kunne være flere har bare de gamle radene
        return if (l.none { it.first == Rad.FORSTE } && "hjem.vegg.fliser" in vegger) listOf(Triple(Rad.FORSTE, "Gang", true)) + l else l
    }
    private fun veggrad(id: String, n: String, gammel: Boolean) = v(if (gammel) "hjem.vegg.$n" else "${Rad.VEGGER}$id.$n")

    /** Er ikke React Native-veggen lagret ennå, viser iPaden flisene fra den vanlige veggen. Siden må bygge på dem, ellers ville
     *  den første sendingen tatt bort resten av veggen. */
    private fun startrader(): Map<String, List<Kart>> = alle().filter { (id, _, _) ->
        PROFILER.none { p -> OPPSETT.any { o -> p == telefon.profil && (Rad.vegg(id, p, o) in rader.rader || (id == Rad.FORSTE && Rad.vegg(null, p, o) in rader.rader)) } }
    }.associate { (id, _, gammel) -> Rad.vegg(id, telefon.profil, "borte") to startFor(id, gammel) }

    private fun startFor(id: String, gammel: Boolean): List<Kart> {
        val lagret = Json.kartliste(veggrad(id, "fliser" + if (telefon.profil == "Tor") "" else "." + telefon.profil, gammel))
        return (lagret ?: STANDARD.getValue(telefon.profil)).filter { it["type"] != "profil" }.map { f -> if (f["id"] is String) f else f + ("id" to (f["type"] as? String ?: "")) }
    }

    // ---------- til React Native ----------

    private fun tilstand(): Kart {
        val l = alle(); val vist = l.firstOrNull { it.first == Rad.FORSTE } ?: l.firstOrNull()
        return mapOf(
            // aapen: e-post og penger er aldri synlige på Android. naer: oppsettet som vises først.
            "type" to "tilstand", "profil" to telefon.profil, "naer" to false, "aapen" to false, "besok" to false, "rediger" to false,
            "start" to (vist?.let { startFor(it.first, it.third) } ?: STANDARD.getValue(telefon.profil)), "typer" to TYPER,
            "profiler" to PROFILER.map { p -> mapOf("id" to p, "navn" to p, "ikon" to if (p == "Tor") "tram.fill" else "moon.stars.fill", "bunn" to if (p == "Tor") "#007AFF" else "#1C1224", "tekst" to if (p == "Tor") "#FFFFFF" else "#FFA8D9") },
            "enhet" to "android", "vegg" to vist?.first, "veggNavn" to (vist?.second ?: ""),
            "vegger" to l.map { (id, navn, gammel) ->
                val m = Json.kart(veggrad(id, "skjerm", gammel))
                mapOf("id" to id, "navn" to navn, "vist" to (id == vist?.first), "b" to (m?.get("b") ?: 1080.0), "h" to (m?.get("h") ?: 810.0),
                    "viser" to (if (gammel) v("hjem.prove.valg") else v("${Rad.VEGGER}$id.valg")).let { it as? String ?: "vanlig" })
            },
            "apning" to "vend", "aktivModus" to null, "innstillinger" to emptyList<Any>(), "kan" to KAN, "kilder" to RNData.NAVN + tillatt.kilder.keys.sorted(),
            "innlogget" to telefon.innlogget, "frakoblet" to telefon.frakoblet, "naerhet" to "borte", "mork" to telefon.mork, "lytter" to false, "tale" to false,
            "kode" to telefon.kodeinfo, "kant" to telefon.kant, "versjon" to telefon.versjon, "bro" to RNKode.BRO,
        )
    }
    fun meldTilstand() { if (!klar) return; val t = tilstand(); if (t == sistMeldt) return; sistMeldt = t; si(t) }

    /** Ny kode starter, eller siden er borte: den gamle får ikke mer */
    fun nyKode() { klar = false; sistMeldt = null; dybde = 0; data.stopp() }

    // ---------- fra React Native ----------

    fun ta(json: String) {
        val o = Json.kart(Json.les(json)) ?: return
        val nr = (o["nr"] as? Double)?.toInt() ?: 0
        when (o["type"]) {
            "start" -> {
                klar = true
                data.stopp()
                val t = tilstand(); sistMeldt = t
                si(t + mapOf("rader" to startrader() + rader.rader, "husk" to telefon.husk()))
            }
            "oppe" -> oppe()
            "lagre" -> {
                val id = o["id"] as? String; val v = o["v"]
                // Hva Elisabeth får bruke, bestemmer bare Tor fra iPhonen sin
                if (id == null || !Rad.egen(id) || id == Rad.HENNES || v == null || v == JSONObject.NULL) return svarFeil(nr, "Ikke tillatt")
                if (Json.tekst(v).length > if (id.startsWith(Rad.VALG)) 60_000 else 250_000) return svarFeil(nr, "For stort")
                svar(nr)
                rader.sett(id, medLaas(id, v), o["grunn"]?.takeIf { it != JSONObject.NULL })
            }
            "slett" -> {
                val id = o["id"] as? String
                if (id == null || !Rad.egen(id) || id == Rad.HENNES) return svarFeil(nr, "Ikke tillatt")
                svar(nr); rader.slett(id)
            }
            "husk" -> { val n = o["navn"] as? String ?: return; val v = o["verdi"] as? String; if (n.length <= 120 && (v?.length ?: 0) < 60_000) telefon.husk(n, v) }
            "ferske" -> medSvar(nr) { rader.ferske((o["rader"] as? List<*>)?.filterIsInstance<String>().orEmpty()) }
            "abonner" -> { data.onsk((o["kilder"] as? List<*>)?.filterIsInstance<String>().orEmpty()); svar(nr, RNData.NAVN + tillatt.kilder.keys.sorted()) }
            "oppdater" -> { (o["hva"] as? String)?.let(data::oppdater); svar(nr) }
            "rest", "les" -> {
                val metode = if (o["type"] == "les") "GET" else o["metode"] as? String ?: "GET"; val tabell = o["tabell"] as? String ?: ""
                val valg = Json.kart(o["valg"]).orEmpty().mapNotNull { (k, v) -> (v as? String)?.let { k to it } }.toMap()
                // Bare lesing herfra: ingenting i en forhåndsvisning skal endre noe. «select» med parenteser kan hente fra andre tabeller.
                val lov = metode == "GET" && o["som"] == null && Sperre.gyldigTabell(tabell) && tabell in Sperre.LESBARE + Sperre.GJORY + tillatt.tabeller && sperre.kanBrukeTabell(tabell) && valg["select"]?.contains('(') != true
                if (!lov) return svarFeil(nr, "Ikke tillatt")
                medSvar(nr) { telefon.rest("GET", tabell, valg) }
            }
            "dybde" -> dybde = ((o["n"] as? Double)?.toInt() ?: 0).coerceAtLeast(0)
// Avbrutt: siden får ikke noe svar, ellers ville den lagret datoen som sto i velgeren
            "dato" -> scope.launch { telefon.velgDato(o["verdi"] as? Double ?: System.currentTimeMillis().toDouble())?.let { svar(nr, it) } }
            "lukkSide" -> telefon.lukkSide()
            "puls" -> {}
            "proevIgjen" -> scope.launch { rader.proevIgjen() }
            "feil" -> { telefon.logg("vegg.rn.kode", (o["tekst"] as? String ?: "").take(1500)); feilet() }
            "logg" -> (o["tekst"] as? String)?.let { telefon.logg("vegg.rn.kode", it.take(1000)) }
            "topp", "tast", "fang", "rammer" -> svar(nr)
            // Flisene i en forhåndsvisning kan be om noe når de tegnes. Ingenting utføres herfra.
            "utfor" -> svar(nr, mapOf("ok" to false, "feil" to "Virker på iPaden"))
            else -> svarFeil(nr, "ukjent")
        }
    }

    private fun medSvar(nr: Int, f: suspend () -> Any?) {
        scope.launch {
            try { svar(nr, f() ?: emptyList<Any>()) } catch (e: CancellationException) { throw e }
            catch (e: RNRader.Avvist) { svarFeil(nr, e.message ?: "Ikke tillatt") }
            catch (e: Exception) { svarFeil(nr, feiltekst(e).first) }
        }
    }

    /**
     * Hva en flis viser når veggen er låst, kan bare endres der noen har låst opp med fingeren. Telefonen her er alltid låst for
     * det: å skjule mer er lov, «Vis alltid» er det ikke. De samme reglene som `medLåsvalg` og `medLåstInnhold` på iPhone.
     */
    private fun medLaas(id: String, v: Any): Any {
        if (id.startsWith(Rad.VEGG)) {
            val fliser = Json.kartliste(v) ?: return v
            val foer = Json.kartliste(rader.rader[id]).orEmpty() + rader.rader.filterKeys { it.startsWith(Rad.VEGG) && it != id }.values.flatMap { Json.kartliste(it).orEmpty() }
            return fliser.map { f -> val sto = foer.firstOrNull { it["id"] != null && it["id"] == f["id"] }?.get("laast"); if (sto == null) f - "laast" else f + ("laast" to sto) }
        }
        val gjelder = id.startsWith(Rad.INNHOLD) || id.startsWith(Rad.EGNE + "minstd.")
        val ny = Json.kart(v)
        if (!gjelder || ny == null) return v
        val sto = Json.kart(rader.rader[id]); val ut = LinkedHashMap(ny)
        fun tilbake(n: String) { val s = sto?.get(n); if (s == null) ut.remove(n) else ut[n] = s }
        for (n in listOf("naarLaast", "naarBesok")) if (ut[n] != sto?.get(n) && ut[n] != "skjul") tilbake(n)
        if (ut["naarLaast"] == "alltid" || ut["naarBesok"] == "alltid") for (n in listOf("post", "epostId", "kilder", "beskrivelse")) if (ut[n] != null || sto?.get(n) != null) tilbake(n)
        return ut
    }

    fun slutt() { nyKode() }
    fun tomAlt() { nyKode(); vegger = emptyMap(); tillatt = Tillatt(); rader.tomAlt() }

    companion object {
        val PROFILER = listOf("Tor", "Elisabeth")
        private val OPPSETT = listOf("borte", "naer")
        /** Det siden kan be om. Den spør i stedet for å gjette. */
        val KAN = listOf("abonner", "oppdater", "rest", "ferske", "kant", "veggfletting", "kvittering", "telefonside", "hennes", "kode")

        private fun f(type: String, x: Int, y: Int, b: Int, h: Int): Kart = mapOf("type" to type, "x" to x.toDouble(), "y" to y.toDouble(), "b" to b.toDouble(), "h" to h.toDouble())
        /** `Vegg.startFor` på iPhone: det en ny vegg viser før noen har endret den */
        private val STANDARD: Map<String, List<Kart>> = mapOf(
            "Tor" to listOf(f("klokke", 0, 0, 1, 1), f("vaer", 0, 1, 1, 3), f("gjoremal", 1, 0, 1, 3), f("beskjed", 1, 3, 1, 1), f("kalender", 2, 0, 1, 2), f("brev", 2, 2, 1, 2)),
            "Elisabeth" to listOf(f("klokke", 0, 0, 1, 2), f("vaer", 1, 0, 2, 2), f("handle", 0, 2, 1, 2), f("beskjed", 1, 2, 1, 2), f("bilder", 2, 2, 1, 2)),
        )
        /** `FlisType` på iPhone: flisene appen tegner selv på iPaden */
        private val TYPER: List<Kart> = listOf("klokke" to "Klokke", "vaer" to "Vær", "gjoremal" to "Gjøreliste", "kalender" to "Almanakk", "prikkalender" to "Kalender", "brev" to "Brev", "handle" to "Handleliste",
            "beskjed" to "Beskjeder", "bilder" to "Bilder", "jobb" to "Jobb", "sparemal" to "Sparemål", "formue" to "Formue", "budsjett" to "Budsjett", "husarbeid" to "Husarbeid", "smarthus" to "Hjemmet",
            "spotify" to "Spotify", "huske" to "Huskeliste", "smart" to "Smartflis").map { (t, n) ->
            mapOf("type" to t, "navn" to n, "tittel" to (t !in setOf("klokke", "prikkalender", "bilder", "smart")), "kunTor" to (t in setOf("gjoremal", "husarbeid", "kalender", "prikkalender", "brev", "jobb", "sparemal", "formue", "budsjett")),
                "kunNaer" to (t in setOf("sparemal", "formue", "budsjett")), "innstillinger" to true, "stiler" to (t !in setOf("bilder", "kalender", "prikkalender", "smart")),
                "livlig" to (t in setOf("vaer", "jobb", "sparemal", "formue", "gjoremal", "husarbeid", "spotify")))
        }
    }
}
