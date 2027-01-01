import ActivityKit
import Felles
import SwiftUI
import WidgetKit

@main
struct Ny1App: App {
    @UIApplicationDelegateAdaptor(VarselDelegat.self) private var delegat
    @State private var ramme: Ramme
    @Environment(\.scenePhase) private var fase

    init() {
        Krasjrapport.start(app: "ny1")
        Feillogg.tilgang = { await Konto.innlogging.tilgang() }
        let m = Motor()
        m.vekkekall = { try await Vekkesignal.send() }
        m.vedEndring = { Utenfor.oppdater($0) }
        let r = Ramme(motor: m)
        Varsel.koble(r)
        _ramme = State(initialValue: r)
    }

    var body: some Scene {
        let motor = ramme.motor
        WindowGroup {
            Rot(ramme: ramme)
                .onChange(of: fase, initial: true) { _, ny in
                    switch ny {
                    case .active: Varsel.ryddBort(); ramme.motor.iBakgrunnen = false; Bakgrunnstid.slutt(); ramme.motor.start(); ramme.motor.sjekkInk(); Task { await Feillogg.sendLagrede() }
                    case .background: ramme.motor.iBakgrunnen = true; ramme.snakk?.stopp(); tilBakgrunnen()
                    default: ramme.motor.lagreAlt()
                    }
                }
        }
        // iOS velger selv når dette kjører (ofte lenge etterpå), og aldri etter at han har sveipet bort appen
        .backgroundTask(.appRefresh(Varsel.bakgrunnsid)) {
            await motor.sjekkIBakgrunnen()
            await Varsel.planlegg(motor)
        }
    }

    /// Et svar, en innlasting eller en melding som venter, får den tiden iOS gir (rundt et halvt minutt)
    private func tilBakgrunnen() {
        let m = ramme.motor
        m.lagreAlt()
        Utenfor.oppdater(m)
        Varsel.planlegg(m)
        guard m.svarerNoen || m.valg.ventende != nil || Utenfor.laster(m) != nil else { m.pause(); return }
        Bakgrunnstid.start { if m.svarerNoen { m.stoppIBakgrunnen() }; m.lagreAlt(); m.pause() }
        Task {
            while Bakgrunnstid.holder, m.svarerNoen || m.valg.ventende != nil || Utenfor.laster(m) != nil { try? await Task.sleep(for: .seconds(1)) }
            if Bakgrunnstid.holder { m.pause(); Bakgrunnstid.slutt() }
        }
    }
}

@MainActor
enum Bakgrunnstid {
    private static var id = UIBackgroundTaskIdentifier.invalid
    static var holder: Bool { id != .invalid }
    static func start(_ tidenErUte: @escaping @MainActor () -> Void) {
        slutt()
        id = UIApplication.shared.beginBackgroundTask(withName: "svar") { MainActor.assumeIsolated { tidenErUte(); slutt() } }
    }
    static func slutt() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

/// Det som synes utenfor appen: widgeten og låst skjerm. Holdes i gang fra appen, uten egen server.
@MainActor
enum Utenfor {
    private static var aktivitet: Activity<LasteAktivitet>?
    private static var sist: LasteAktivitet.ContentState?
    private static var startet = Date()
    private static var widget = Widgetdata()

    static func laster(_ m: Motor) -> LastetModell? { m.tilstand?.lastet.first { $0.status == .laster && !m.usensurert($0.id) } }

    static func oppdater(_ m: Motor) {
        aktivitet(m)
        guard m.koblet, let t = m.tilstand else { return }
        var w = Widgetdata(totalt: t.gpu.totalt, ledig: t.gpu.ledig.rounded(), linje: m.mottaker(ink: false).map(Modellstatus.tekst) ?? "Ingen modell er lastet", tid: widget.tid)
        // Usensurerte modeller står aldri i widgeten eller på låst skjerm. De teller med i «Andre programmer».
        let vises = { (d: Minnedel) in d.type == .modell && !m.usensurert(d.modell ?? "") }
        w.deler = t.gpu.deler.filter(vises).map { .init(navn: $0.navn, gb: $0.gb.rounded(), modell: true) }
        w.deler.append(.init(navn: "Andre programmer", gb: t.gpu.deler.filter { !vises($0) }.reduce(0) { $0 + $1.gb }.rounded(), modell: false))
        if w != widget, laster(m) == nil || widget.linje.isEmpty { w.tid = Date(); widget = w; w.skriv(); WidgetCenter.shared.reloadAllTimelines() }
    }

    private static func aktivitet(_ m: Motor) {
        if let l = laster(m) {
            if aktivitet == nil {
                for g in Activity<LasteAktivitet>.activities { Task { await g.end(nil, dismissalPolicy: .immediate) } }
                startet = Date()
            }
            let sek = l.lastetidSek ?? 60
            let klar = l.framdrift.map { f in Date().addingTimeInterval(max(2, sek * (1 - f))) } ?? startet.addingTimeInterval(sek)
            var s = LasteAktivitet.ContentState(framdrift: l.framdrift.map { ($0 * 20).rounded() / 20 }, startet: startet, klar: klar, spmVenter: m.valg.ventende != nil, ferdig: false)
            if let g = sist, g.framdrift == s.framdrift, g.spmVenter == s.spmVenter, aktivitet != nil { return }
            s.ferdig = false
            sist = s
            let innhold = ActivityContent(state: s, staleDate: klar.addingTimeInterval(60))
            if let a = aktivitet { Task { await a.update(innhold) } }
            else if ActivityAuthorizationInfo().areActivitiesEnabled { aktivitet = try? Activity.request(attributes: LasteAktivitet(navn: l.navn), content: innhold) }
        } else if m.koblet, let a = aktivitet {
            aktivitet = nil
            guard var s = sist else { return }
            s.ferdig = m.tilstand?.lastet.contains { $0.navn == a.attributes.navn && $0.erKlar } == true
            sist = nil
            Task { [s] in await a.end(ActivityContent(state: s, staleDate: nil), dismissalPolicy: s.ferdig ? .after(Date().addingTimeInterval(120)) : .immediate) }
        }
    }
}
