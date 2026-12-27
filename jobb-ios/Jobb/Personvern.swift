import Felles
import Foundation
import WebKit
import WidgetKit

/// Jobb kan deles med kolleger (Tor 30.11.2026). Alt sensitivt – telefonlisten, TPO-kopien med hvem som er på jobb,
/// innlogginger og informasjonskapslene fra jobbsidene – lagres bare på denne telefonen:
/// - Filene ligger i Application Support, er tatt ut av iCloud-sikkerhetskopien og er kryptert av iOS når
///   telefonen er låst (filbeskyttelse «complete unless open»).
/// - Innlogginger ligger i nøkkelringen med «bare denne enheten» (synkes ikke med iCloud-nøkkelringen).
/// - Widgetene og live-aktiviteten får tognummer, tider, stasjoner, oppgavene i økta og lok via den delte
///   nøkkelringen (bare denne enheten). Apple Watch får det samme direkte fra telefonen (WatchConnectivity).
/// - Unntak (Tor 27.12.2026): de neste vaktene og Dagsverk-skjermen går gjennom brukerens egen iCloud-nøkkelring
///   til Hjemme (`JobbDeling`). Fortsatt ingenting til noen server.
/// - Ingenting sendes til Tors server eller andre steder enn jobbsidene selv. Krasjrapportene er slått av (Tor 22.12.2026) –
///   Jobb kaller ikke Krasjrapport eller Feillogg fra felles/, og skal aldri gjøre det.
/// - Har brukeren også Almanakk, får den vaktene og TPO-endringene via den delte nøkkelringen (JobbEksport, JobbSvar) og
///   legger dem i brukerens egen kalender.
/// - Unntak, bare når Tor selv har lagt inn en API-nøkkel og trykker «Spør» i Lokhjelp (0.4.20): spørsmålet, de håndboksidene som
///   passer og eventuelt bildet sendes til Anthropic (Claude). Håndbøkene importerer han selv; de og nøkkelen ligger bare på telefonen
///   (nøkkelen i nøkkelringen, håndbøkene i Application Support/lokhjelp med samme filbeskyttelse som resten).
/// «Slett alt på denne telefonen» i Innstillinger fjerner alt.
enum Personvern {
    /// Tar fila ut av iCloud-sikkerhetskopien og krypterer den når telefonen er låst
    static func beskytt(_ url: URL) {
        var u = url
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUnlessOpen], ofItemAtPath: url.path)
    }

    /// Sletter alt appen har lagret: telefonliste, TPO-kopi, innlogginger, innstillinger og informasjonskapsler.
    @MainActor
    static func slettAlt() async {
        Phonebook.clear()
        TPOStore.clear()
        JobbEksport.slett()
        DagsverkCache.clear()
        JobbDeling.slett()                      // det Hjemme har fått gjennom iCloud
        UserDefaults.standard.removeObject(forKey: HjemmeDeling.statusNokkel)
        UserDefaults.standard.removeObject(forKey: HjemmeDeling.skjermDatoNokkel)
        TogVarsel.shared.stopp()                // togfølging og ventende togvarsler (gjennomgang 12.12.2026)
        WebStore.slettNedlastinger()            // filer åpnet i forhåndsvisningen
        DagsverkCache.topasDager = [:]
        DagsverkCache.kjoreTog = [:]
        Oppsett.skjema = ""; Oppsett.spOmrade = ""; Oppsett.voMappe = ""; Oppsett.innsettUttak = ""; Oppsett.atc = ""
        JobbSvar.slettAlle()                    // Godta/Avvis som Almanakk ikke har hentet ennå
        for host in Innlogginger.alle() { Innlogginger.slett(host) }
        KINokkel.slett()                        // Lokhjelp: API-nøkkelen, håndbøkene og sidetekstene
        LokhjelpLager.slettAlt()
        Lokhjelp.shared.nullstill()
        Innstillinger.shared.kiNokkel = false
        StedLager.slett()                       // dørkoder og telefonnumre under Steder
        JobbWidgetLager.slett()                 // widgetene
        WidgetCenter.shared.reloadAllTimelines()
        await LiveAktivitet.avsluttAlle()       // live-aktiviteten under vakta
        JobbKlokkeSynk.shared.slett()           // klokka
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        let typer = WKWebsiteDataStore.allWebsiteDataTypes()
        await WKWebsiteDataStore.default().removeData(ofTypes: typer, modifiedSince: .distantPast)
    }
}
