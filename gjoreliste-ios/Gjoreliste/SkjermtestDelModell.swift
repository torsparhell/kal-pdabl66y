import Foundation
import Combine

// «Del til Gjøreliste» (skisse 8, Tor 12.12.2026). Delt mellom del-utvidelsen på iPhone (DelViewController.swift)
// og på Mac (gjoreliste-mac/GjorelisteMacDel): det arket viser, og oppgaven som legges i køen i app-gruppa.

/// Det arket viser. Fylles fra det som ble delt.
final class DelModell: ObservableObject {
    @Published var tittel = ""
    @Published var lenke: URL? = nil
    @Published var bilder: [String] = []
    /// Hele teksten når den er lengre enn tittelen (legges i notatet).
    var helTekst: String? = nil

    var domene: String? {
        guard let h = lenke?.host else { return nil }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
    var tom: Bool { tittel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Foreslår en tittel hvis feltet er tomt (eller bare har domenet som nødløsning).
    func foresla(_ s: String?) {
        guard let s, tom || tittel == domene else { return }
        let ren = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if !ren.isEmpty { tittel = ren }
    }

    /// Tekst som fulgte med: første linje blir tittelen, hele teksten går i notatet hvis den er lengre.
    func settTekst(_ s: String?) {
        guard let s else { return }
        let ren = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ren.isEmpty else { return }
        // Teksten er bare en lenke (for eksempel en kopiert adresse)
        if lenke == nil, !ren.contains(" "), !ren.contains("\n"),
           let u = URL(string: ren), u.scheme == "http" || u.scheme == "https" {
            settLenke(u)
            return
        }
        let linjer = ren.components(separatedBy: .newlines)
        let forsteLinje = linjer.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ren
        let forslag = forsteLinje.trimmingCharacters(in: .whitespaces)
        if helTekst == nil, ren != forslag { helTekst = ren }
        foresla(forslag)
    }

    func settLenke(_ url: URL?) {
        guard let url, lenke == nil else { return }
        guard url.scheme == "http" || url.scheme == "https" else { return }
        let hadde = tom
        lenke = url
        // Ingen tittel fulgte med: bruk domenet, så feltet ikke står tomt
        if hadde, let d = domene { tittel = d }
    }
}

extension DelModell {
    /// Oppgaven som legges i køen (Shared.addDelt). nil når tittelen er tom.
    func oppgave() -> DeltOppgave? {
        let tittel = self.tittel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tittel.isEmpty else { return nil }
        var notat: [String] = []
        if let hel = helTekst, hel != tittel { notat.append(hel) }
        if !bilder.isEmpty { notat.append("Bilde: " + bilder.joined(separator: ", ")) }
        let ms = Int(Date().timeIntervalSince1970 * 1000)
        let id = "d" + String(ms, radix: 36) + String(Int.random(in: 0..<1296), radix: 36)
        return DeltOppgave(id: id, t: tittel,
                           url: lenke?.absoluteString, domene: domene,
                           notat: notat.isEmpty ? nil : notat.joined(separator: "\n\n"),
                           at: DelModell.naa())
    }

    /// «12.12 kl. 13:30», som de andre kildene i «Hvor kommer dette fra».
    static func naa() -> String {
        let k = Calendar.current.dateComponents([.day, .month, .hour, .minute], from: Date())
        return String(format: "%d.%d kl. %02d:%02d", k.day ?? 1, k.month ?? 1, k.hour ?? 0, k.minute ?? 0)
    }
}
