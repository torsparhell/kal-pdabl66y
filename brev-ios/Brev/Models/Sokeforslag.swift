import SwiftUI

/// Forslagene under søkefeltet og linja med antall treff. Felles for iPhone og Mac (S24, 23.12.2026); hver app tegner radene selv.
enum Søkeforslag {
    enum Slag: Equatable { case nylig, person(navn: String, adresse: String), snever }
    struct Rad: Identifiable, Equatable {
        var slag: Slag
        var tittel: String
        var ikon: String
        /// Søketeksten når raden velges
        var tekst: String
        /// Nylig søk: slik det er lagret, til «Fjern»
        var lagret = ""
        var id: String { "\(ikon)|\(tekst)" }
    }
    struct Gruppe: Identifiable, Equatable {
        var tittel: String
        var rader: [Rad]
        /// «Tøm nylige søk» står under
        var kanTømmes = false
        var id: String { tittel }
    }

    /// `felt`: det som står i selve feltet. iPhone har boblene med i teksten, Mac har dem for seg selv
    static func grupper(_ felt: String, bobler: String = "", nylige: [String], personer: (String) -> [(name: String, address: String)]) -> [Gruppe] {
        let skrevet = (bobler + felt).trimmingCharacters(in: .whitespaces)
        func nylig(_ s: String) -> Rad {
            let l = SokeBobler.lesbart(s)
            return Rad(slag: .nylig, tittel: l.tekst, ikon: l.ikon ?? "clock.arrow.circlepath", tekst: SokeBobler.ferdig(s), lagret: s)
        }
        guard !skrevet.isEmpty else {
            return nylige.isEmpty ? [] : [Gruppe(tittel: "Nylige søk", rader: nylige.map(nylig), kanTømmes: true)]
        }
        // Kontaktene først: over tastaturet er det bare plass til et par rader (Tor 23.12.2026)
        let folk = personer(felt).map { p in
            let token = MailStore.fromToken(name: p.name, address: p.address)
            return Rad(slag: .person(navn: p.name, adresse: p.address), tittel: p.name, ikon: "person.crop.circle",
                       tekst: erstattSisteOrd(i: felt, med: token + " "))
        }
        let like = nylige.filter {
            (Kontaktforslag.nyligPasser(skrevet, $0) || Kontaktforslag.nyligPasser(skrevet, SokeBobler.lesbart($0).tekst))
                && $0.caseInsensitiveCompare(skrevet) != .orderedSame
        }
        var snevre: [Rad] = []
        if !skrevet.contains("\""), !skrevet.contains(":"), !skrevet.hasPrefix("-") {
            snevre = [Rad(slag: .snever, tittel: "«\(skrevet)» som eksakt frase", ikon: "quote.opening", tekst: "\"\(skrevet)\" "),
                      Rad(slag: .snever, tittel: "«\(skrevet)» i emnefeltet", ikon: "textformat", tekst: "emne:\"\(skrevet)\" "),
                      Rad(slag: .snever, tittel: "E-post fra «\(skrevet)»", ikon: "person", tekst: "fra:\"\(skrevet)\" "),
                      Rad(slag: .snever, tittel: "E-post til «\(skrevet)»", ikon: "paperplane", tekst: "til:\"\(skrevet)\" ")]
        }
        return [Gruppe(tittel: "Kontakter", rader: folk), Gruppe(tittel: "Nylige søk", rader: like.prefix(3).map(nylig)),
                Gruppe(tittel: "Søk etter", rader: snevre)].filter { !$0.rader.isEmpty }
    }

    /// Navnet på personen huskes når raden velges, så boblen viser det
    static func valgt(_ rad: Rad) {
        if case .person(let navn, let adresse) = rad.slag { SokeBobler.husk(navn: navn, for: MailStore.fromToken(name: navn, address: adresse)) }
    }

    /// Ordet Tor holder på å skrive, byttes med personen. Personen står rett etter de andre boblene, før ordene: bare da blir
    /// den en boble. Tastaturet setter ofte et mellomrom etter ordet, og da ble ordet stående i søket (kontroll 23.12.2026)
    static func erstattSisteOrd(i tekst: String, med token: String) -> String {
        let (bobler, rest) = SokeBobler.del(tekst)
        let ord = rest.split(separator: " ").dropLast().joined(separator: " ")
        return SokeBobler.sett(bobler.map(\.tekst), token.trimmingCharacters(in: .whitespaces) + " " + ord)
    }
}

/// Hvor komplett svaret er
struct Søkestatus: Equatable, Sendable {
    /// Det som ikke svarte: kontoer og e-postkopien
    var uten: [String] = []
    /// Ingen av e-postserverne svarte
    var bareEnheten = false
    /// Søkeindeksen på enheten er ikke ferdig. Sies bare når serverne ikke svarte; ellers fant de det indeksen mangler (S25)
    var indeksMangler = false

    /// PC-en med e-postkopien sover ofte. At den ikke svarte, sies bare når det betyr noe: Tor søker i vedlegg, eller ingen
    /// andre svarte (23.12.2026)
    static func av(kontoer: [String], kilder: [String], iVedlegg: Bool, bareEnheten: Bool, indeksMangler: Bool) -> Søkestatus {
        Søkestatus(uten: kontoer + (iVedlegg || bareEnheten ? kilder : []), bareEnheten: bareEnheten, indeksMangler: indeksMangler)
    }

    static let enhet: String = {
        #if os(iOS)
        "telefonen"
        #else
        "Mac-en"
        #endif
    }()

    /// Kort, ved antallet treff. nil = alt er med
    var kort: String? {
        guard !uten.isEmpty else { return nil }
        if bareEnheten { return indeksMangler ? "bare deler av e-posten" : "bare fra \(Self.enhet)" }
        return uten.count == 1 ? "uten \(uten[0])" : "uten \(uten.count) kilder"
    }

    /// Hele forklaringen, til VoiceOver, verktøytips og tomt resultat
    var forklaring: String? {
        guard !uten.isEmpty else { return nil }
        guard bareEnheten else { return "Fikk ikke svar fra \(uten.formatted(.list(type: .and).locale(Locale(identifier: "nb_NO"))))." }
        return "E-postserveren svarte ikke. Du ser bare det som ligger på \(Self.enhet)" + (indeksMangler ? ", og ikke alt er lagt inn der ennå." : ".")
    }

    static func antall(_ n: Int, flere: Bool, søker: Bool) -> String {
        if søker && n == 0 { return "Søker" }
        return flere ? "\(n)+ treff" : n == 1 ? "1 treff" : "\(n) treff"
    }

    /// `sted`: «alle mapper», «innboks og arkiv»
    static func lang(_ n: Int, flere: Bool, søker: Bool, sted: String) -> String {
        if søker { return n == 0 ? "Søker i \(sted)" : "\(n) treff så langt i \(sted)" }
        if flere { return "\(n) treff i \(sted) så langt. Flere kommer når du ruller" }
        return n == 1 ? "1 treff i \(sted)" : "\(n) treff i \(sted)"
    }

    static func sted(alle: Bool, iMappe: Bool, tittel: String) -> String {
        alle ? "alle mapper" : iMappe ? tittel.lowercased() : "\(tittel.lowercased()) og arkiv"
    }
}

/// Ingen treff. Er svaret ikke komplett, står det hvorfor, med «Prøv igjen» (S23)
struct IngenTreff: View {
    let søk: String
    let status: Søkestatus
    let prøvIgjen: () -> Void

    var body: some View {
        if let forklaring = status.forklaring {
            ContentUnavailableView {
                Label("Ingen treff på «\(SokeBobler.lesbart(søk).tekst)»", systemImage: "magnifyingglass")
            } description: {
                Text(forklaring)
            } actions: {
                Button("Prøv igjen", systemImage: "arrow.clockwise", action: prøvIgjen)
            }
        } else {
            ContentUnavailableView.search(text: SokeBobler.lesbart(søk).tekst)
        }
    }
}

/// «uten e-postkopien ↻» ved antallet treff. Trykk prøver igjen
struct SøkMangler: View {
    let status: Søkestatus
    let prøvIgjen: () -> Void

    var body: some View {
        if let kort = status.kort {
            Button(action: prøvIgjen) {
                Text("\(kort) \(Image(systemName: "arrow.clockwise"))")
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .tint(Theme.accent)
            .accessibilityLabel(status.forklaring ?? kort)
            .accessibilityHint("Prøver igjen")
            .help((status.forklaring ?? "") + " Klikk for å prøve igjen.")
        }
    }
}
