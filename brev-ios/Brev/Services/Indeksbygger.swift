import Foundation
import Network
import SwiftMail
#if os(iOS)
import BackgroundTasks
import UIKit
#endif

/// Nett og strøm akkurat nå, så innhentingen ikke bruker mobildata eller batteri den ikke trenger
enum Nettilstand {
    private static let lås = NSLock()
    nonisolated(unsafe) private static var sti: NWPath?
    private static let vakt: NWPathMonitor = {
        let m = NWPathMonitor()
        m.pathUpdateHandler = { p in lås.withLock { sti = p } }
        m.start(queue: DispatchQueue(label: "brev.nettilstand", qos: .utility))
        return m
    }()

    static func start() { _ = vakt }
    private static var nå: NWPath? { start(); return lås.withLock { sti } }

    /// Mobilnett, delt nett fra telefonen, eller Lav datamodus. Ukjent regnes som dyrt.
    static var dyrt: Bool { nå.map { $0.isExpensive || $0.isConstrained } ?? true }
    static var lavDatamodus: Bool { nå?.isConstrained ?? false }
    /// Ikke noe nett i det hele tatt. Ukjent regnes som at det er nett
    static var uten: Bool { nå?.status == .unsatisfied }
    /// Strømsparing er på, eller enheten er varm
    static var spar: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }
}

/// Fyller søkeindeksen i bakgrunnen (Tor 22.12.2026). Egen tilkobling per konto, aldri den innboksen bruker.
/// 1. `raskt`: det nyeste i hver mappe og teksten fra de siste 30 dagene. Kjøres også på mobilnett.
/// 2. `resten`: alle eldre e-poster, nyeste først, til alt er med eller plassen er brukt opp. Bare på wifi og uten strømsparing,
///    i små biter med pause mellom. Avbrytes når appen legges bort, og fortsetter der den slapp.
actor Indeksbygger {
    static let delt = Indeksbygger(indeks: .delt)

    private let indeks: Epostindeks
    private var tjenester: [UUID: MailService] = [:]
    private var flyttet = false
    private var jobberRaskt = false
    private var resten: Task<Void, Never>?

    init(indeks: Epostindeks) { self.indeks = indeks }

    /// Så mye plass indeksen får bruke. Når den er brukt opp, hentes ikke tekst fra eldre e-poster; nye kommer alltid med.
    static var maksByte: Int64 {
        #if os(iOS)
        700_000_000
        #else
        3_000_000_000
        #endif
    }
    /// Så mye ledig plass skal det være igjen på enheten
    private static let minstLedig: Int64 = 3_000_000_000
    private static let vindu: UInt32 = 2000
    static let ferskeDager = 30.0

    func tjeneste(for konto: Account) -> MailService {
        if let t = tjenester[konto.id], t.account == konto { return t }
        if let gammel = tjenester[konto.id] { Task { await gammel.disconnect() } }
        let ny = MailService(account: konto)
        tjenester[konto.id] = ny
        return ny
    }

    // MARK: Det nyeste

    /// Svarer når det nyeste er på plass. Høyst én om gangen.
    func raskt(_ kontoer: [Account]) async {
        guard !jobberRaskt else { return }
        jobberRaskt = true
        defer { jobberRaskt = false }
        if !flyttet { flyttet = true; await indeks.flyttGamle() }
        await withTaskGroup(of: Void.self) { gruppe in
            for konto in kontoer {
                let t = tjeneste(for: konto)
                gruppe.addTask(priority: .utility) { [indeks] in
                    for (mappe, rolle) in await Self.mapper(konto, t) {
                        _ = try? await Self.synk(t, indeks, konto: konto.id, mappe: mappe, rolle: rolle, alt: mappe == "INBOX")
                    }
                    await Self.hentTekst(t, indeks, konto: konto.id, siden: Date().addingTimeInterval(-Self.ferskeDager * 86400))
                }
            }
        }
    }

    // MARK: Resten

    func startResten(_ kontoer: [Account]) {
        guard resten == nil else { return }
        resten = Task(priority: .utility) { [weak self] in
            await self?.kjørResten(kontoer)
            await self?.ferdigMedResten()
        }
    }
    private func ferdigMedResten() { resten = nil }

    /// Appen legges bort: stopp og koble fra
    func stopp() async {
        resten?.cancel()
        for t in tjenester.values { await t.disconnect() }
    }

    func glem(_ konto: UUID) async {
        if let t = tjenester.removeValue(forKey: konto) { await t.disconnect() }
    }

    func kjørResten(_ kontoer: [Account]) async {
        guard !Nettilstand.dyrt, !Nettilstand.spar else { return }
        await withTaskGroup(of: Void.self) { gruppe in
            for konto in kontoer {
                let t = tjeneste(for: konto)
                gruppe.addTask(priority: .utility) { [indeks] in
                    for (mappe, rolle) in await Self.mapper(konto, t) where mappe != "INBOX" {
                        guard !Task.isCancelled else { return }
                        guard let sist = try? await Self.sistFull(t, indeks, konto: konto.id, mappe: mappe),
                              Date().timeIntervalSince(sist) > 24 * 3600 else { continue }
                        if (try? await Self.synk(t, indeks, konto: konto.id, mappe: mappe, rolle: rolle, alt: true)) == true {
                            await indeks.merkFull(konto: konto.id, mappe: mappe)
                        }
                    }
                    // Egne mapper (S17, 23.12.2026): én gang i døgnet, på wifi. Det som er flyttet dit i mellomtiden, finner serveren
                    if let egne = try? await t.egneMapper() {
                        await indeks.beholdEgne(konto: konto.id, mapper: egne)
                        for mappe in egne {
                            guard !Task.isCancelled else { return }
                            guard let sist = try? await Self.sistFull(t, indeks, konto: konto.id, mappe: mappe),
                                  Date().timeIntervalSince(sist) > 24 * 3600 else { continue }
                            if (try? await Self.synk(t, indeks, konto: konto.id, mappe: mappe, rolle: Epostindeks.egenRolle, alt: true)) == true {
                                await indeks.merkFull(konto: konto.id, mappe: mappe)
                            }
                        }
                    }
                    await Self.hentTekst(t, indeks, konto: konto.id, siden: nil)
                }
            }
        }
    }

    // MARK: Per konto

    /// Gmail: «Alle e-poster» har arkiv, sendt og kladd. Innboksen er med for seg, så treffet derfra kan arkiveres.
    private static func mapper(_ konto: Account, _ t: MailService) async -> [(String, String)] {
        var ut = [("INBOX", "inbox")]
        for f in konto.kind == .gmail ? [SpecialFolder.archive] : [.archive, .sent, .drafts] {
            if let navn = try? await t.folderName(f), !ut.contains(where: { $0.0 == navn }) { ut.append((navn, f.rawValue)) }
        }
        return ut
    }

    private static func sistFull(_ t: MailService, _ indeks: Epostindeks, konto: UUID, mappe: String) async throws -> Date {
        let s = try await t.mappeStatus(mappe)
        return await indeks.klargjør(konto: konto, mappe: mappe, gyldighet: s.gyldighet)
    }

    /// Sammenligner mappa med indeksen, vindu for vindu fra de nyeste UID-ene: nye e-poster hentes, slettede og flyttede tas
    /// ut, og lest/festet oppdateres. `alt: false` ser bare på det nyeste vinduet. Svarer true når den kom gjennom alt.
    @discardableResult
    static func synk(_ t: MailService, _ indeks: Epostindeks, konto: UUID, mappe: String, rolle: String, alt: Bool) async throws -> Bool {
        let status = try await t.mappeStatus(mappe)
        _ = await indeks.klargjør(konto: konto, mappe: mappe, gyldighet: status.gyldighet)
        guard status.nesteUID > 1 else { return false }
        var til = status.nesteUID - 1
        while true {
            try Task.checkCancellation()
            let fra = til > vindu ? til - vindu + 1 : 1
            let server = try await t.flagg(in: mappe, fra: fra, til: til)
            let har = await indeks.uider(konto: konto, mappe: mappe, fra: fra, til: til)
            let plan = sammenlign(server: server, indeks: har)
            // Et tomt svar fra en mappe som ikke er tom i dette vinduet kan være en feil hos serveren: slett ikke alt på det
            if !(server.isEmpty && har.count > 50 && status.antall > 0) { await indeks.fjern(konto: konto, mappe: mappe, uider: plan.borte) }
            await indeks.settFlagg(konto: konto, mappe: mappe, plan.endret)
            _ = try await t.hoder(plan.nye, in: mappe) { items in
                await indeks.leggTil(items.map { Epostindeks.Post(item: $0, rolle: rolle) })
            }
            if fra == 1 { return true }
            guard alt else { return false }
            if mappe != "INBOX", Nettilstand.dyrt || Nettilstand.spar { return false }
            til = fra - 1
            if !plan.nye.isEmpty { try await Task.sleep(for: .milliseconds(200)) }
        }
    }

    /// Hva som må gjøres for at indeksen skal bli lik serveren (testes for seg)
    static func sammenlign(server: [(uid: UInt32, sett: Bool, festet: Bool)], indeks: [UInt32: (sett: Bool, festet: Bool)])
        -> (nye: [UInt32], borte: [UInt32], endret: [(uid: UInt32, sett: Bool, festet: Bool)]) {
        let finnes = Set(server.map(\.uid))
        return (server.map(\.uid).filter { indeks[$0] == nil },
                indeks.keys.filter { !finnes.contains($0) }.sorted(),
                server.filter { s in indeks[s.uid].map { $0.sett != s.sett || $0.festet != s.festet } ?? false })
    }

    /// Teksten i e-postene som mangler den, nyeste først. Aldri vedlegg.
    private static func hentTekst(_ t: MailService, _ indeks: Epostindeks, konto: UUID, siden: Date?) async {
        var før = Double.greatestFiniteMagnitude
        var feil = 0
        while !Task.isCancelled {
            if siden == nil {
                guard !Nettilstand.dyrt, !Nettilstand.spar, plassIgjen(indeks) else { return }
            } else if Nettilstand.lavDatamodus { return }
            let liste = await indeks.manglerTekst(konto: konto, siden: siden, før: før, høyst: 40)
            guard let siste = liste.last else { return }
            før = siste.date.timeIntervalSince1970
            for (mappe, items) in Dictionary(grouping: liste, by: \.folder) {
                do {
                    let svar = try await t.tekster(items, in: mappe)
                    await indeks.settTekst(items.compactMap { i in svar[i.id].map { (item: i, tekst: $0) } })
                    feil = 0
                } catch {
                    feil += 1   // nettfeil: neste runde tar den
                    if feil >= 3 || Task.isCancelled { return }
                }
            }
            // Pusten mellom bitene holder telefonen kjølig; på lading går det raskere
            try? await Task.sleep(for: .milliseconds(siden != nil ? 100 : (lader ? 150 : 700)))
        }
    }

    private static func plassIgjen(_ indeks: Epostindeks) -> Bool {
        guard indeks.byte < maksByte else { return false }
        let hjem = URL(fileURLWithPath: NSHomeDirectory())
        let ledig = (try? hjem.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? .max
        return ledig > minstLedig
    }

    private static var lader: Bool {
        #if os(iOS)
        ladeStatus
        #else
        true
        #endif
    }

    #if os(iOS)
    nonisolated(unsafe) private static var ladeStatus = false

    // MARK: Om natta (iPhone)

    static let nattID = "no.sparhell.brev.indeks"

    /// Kalles i App.init: iOS lar Brev fylle indeksen mens telefonen lader og har wifi, også når appen ikke er åpen
    @MainActor static func registrerNatt(_ kontoer: @escaping @MainActor () -> [Account]) {
        Nettilstand.start()
        UIDevice.current.isBatteryMonitoringEnabled = true
        oppdaterLading()
        NotificationCenter.default.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { oppdaterLading() }
        }
        BGTaskScheduler.shared.register(forTaskWithIdentifier: nattID, using: .main) { oppgave in
            let boks = Oppgaveboks(oppgave)
            let jobb = Task { @MainActor in
                bestillNatt()
                let liste = kontoer()
                await delt.raskt(liste)
                await delt.kjørResten(liste)
                await delt.stopp()
                boks.oppgave.setTaskCompleted(success: !Task.isCancelled)
            }
            oppgave.expirationHandler = { jobb.cancel() }
        }
    }

    /// Oppgaven fra iOS brukes bare på hovedtråden
    private final class Oppgaveboks: @unchecked Sendable {
        let oppgave: BGTask
        init(_ o: BGTask) { oppgave = o }
    }

    @MainActor private static func oppdaterLading() {
        let s = UIDevice.current.batteryState
        ladeStatus = s == .charging || s == .full
    }

    /// Når appen går i bakgrunnen
    static func bestillNatt() {
        let b = BGProcessingTaskRequest(identifier: nattID)
        b.requiresNetworkConnectivity = true
        b.requiresExternalPower = true
        b.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
        try? BGTaskScheduler.shared.submit(b)
    }
    #endif
}
