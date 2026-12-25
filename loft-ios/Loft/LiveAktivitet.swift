import ActivityKit
import Foundation

/// Låseskjermen og Dynamic Island under økta (OktAktivitet i Delt/). Startes når økta starter,
/// oppdateres når settet, hvilen, pulsen, coachen eller sangen endrer seg, og avsluttes når økta er ferdig.
@MainActor
enum LiveAktivitet {
    private static var aktivitet: Activity<OktAktivitet>?
    private static var sist: OktAktivitet.ContentState?

    static func koble(_ lager: Lager) {
        Laaseknapper.utfor = { [weak lager] h in
            guard let lager else { return }
            switch h {
            case "pluss15": if let s = lager.hvileSlutt { lager.hvileSlutt = max(s, Date()).addingTimeInterval(15) }
            case "klar": lager.hvileSlutt = nil
            case "sett": if lager.aktiv?.slutt == nil { lager.settFerdigFraKnapp(boble: false) }
            case "coach": Coach.delt.veksle()
            default:
                if h.hasPrefix("spotify-") { Spotify.delt.handling(String(h.dropFirst(8))) }
            }
        }
        aktivitet = Activity<OktAktivitet>.activities.first
        // En aktivitet som ble igjen da appen ble avsluttet: tas bort når ingen økt pågår, ellers vises det som gjelder nå
        for gammel in Activity<OktAktivitet>.activities.dropFirst() { Task { await gammel.end(nil, dismissalPolicy: .immediate) } }
        oppdater(lager)
    }

    static func oppdater(_ lager: Lager) {
        if Skjermtest.paa { return }
        guard let o = lager.aktiv, o.slutt == nil, let ov = o.aktivOvelse else { avslutt(); return }
        let neste = ov.nesteSett ?? Sett(kg: ov.mal.kg, reps: ov.mal.reps)
        let s = OktAktivitet.ContentState(
            ovelse: ov.navn, sett: min(ov.ferdigeSett.count + 1, ov.sett.count), av: ov.sett.count,
            kg: neste.kg, reps: neste.reps, hvileSlutt: lager.hvileSlutt, puls: lager.puls.map { Int(($0 / 5).rounded()) * 5 },   // nærmeste 5 slag: færre oppdateringer av låseskjermen (yt-loft-1)
            coachLytter: Coach.delt.tilstand != .av, sang: Spotify.delt.sang)
        guard s != sist else { return }
        sist = s
        let innhold = ActivityContent(state: s, staleDate: s.hvileSlutt.flatMap { $0 > Date() ? $0 : nil })   // låseskjermen går fra hvile til «Sett ferdig» av seg selv
        if let a = aktivitet {
            Task { await a.update(innhold) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            aktivitet = try? Activity.request(attributes: OktAktivitet(navn: o.navn), content: innhold)
        }
    }

    static func avslutt() {
        guard let a = aktivitet else { return }
        aktivitet = nil
        sist = nil
        Task { await a.end(nil, dismissalPolicy: .immediate) }
    }
}
