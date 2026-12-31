import Felles
import Foundation
import WidgetKit

/// Skriver bildet widgeten viser: etter hver endring i lista, og når appen legges bort eller tas fram.
@MainActor
enum HandleWidgetSkriver {
    private static var sist: Int?

    static func skriv() {
        Task {
            let lager = HandleLager.felles
            let tilgang = lager.utlogget ? nil : await HandleKonto.innlogging.tilgang()
            // Leses etter ventingen, så det nyeste vinner når flere skriver tett
            let innlogget = !lager.utlogget
            let navn = innlogget ? lager.varer.map { HandleLenke.kortnavn($0.tekst) } : []
            var lenker: [String: String] = [:]
            for v in lager.varer where innlogget {
                let kort = HandleLenke.kortnavn(v.tekst)
                if kort != v.tekst { lenker[v.tekst] = kort }
            }
            let venter = !lager.ko.isEmpty || lager.angre?.art == .slettet
            HandleWidgetBilde(varer: navn, lenker: lenker, hentet: lager.oppdatert, skrevet: Date(), venter: venter,
                              innlogget: innlogget, adresse: Supabase.url, apinokkel: Supabase.nokkel,
                              tilgang: innlogget ? tilgang : nil).lagre()
            // Widgeten tegnes bare på nytt når det den viser, er endret
            var h = Hasher()
            h.combine(navn); h.combine(venter); h.combine(innlogget)
            let avtrykk = h.finalize()
            guard avtrykk != sist else { return }
            sist = avtrykk
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
