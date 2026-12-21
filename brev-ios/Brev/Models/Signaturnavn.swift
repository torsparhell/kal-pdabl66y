import SwiftUI
import SwiftMail

/// Varsel når navnet på avsenderen ikke stemmer med navnet i signaturen (Tor 5.12.2026).
/// Eksempel: «Nestleder Foreningen» <nestleder@…> som signerer «Janne L. Håkonsen».
/// Alt skjer på enheten, uten KI: signaturen finnes ut fra hilsenen («Mvh», «Hilsen», «Best regards» …)
/// eller skillelinja «-- », og navnet er linja etter.
enum Signaturnavn {
    private static let hilsener = [
        "med vennlig hilsen", "vennlig hilsen", "vennleg helsing", "med vennleg helsing", "beste hilsen",
        "med beste hilsen", "mvh", "hilsen", "hilsner", "helsing", "med hilsen", "venlig hilsen",
        "med venlig hilsen", "hälsningar", "med vänlig hälsning", "vänliga hälsningar",
        "best regards", "kind regards", "regards", "best wishes", "cheers", "takk", "tusen takk",
    ]

    /// Navnet i signaturen, eller nil hvis det ikke finnes et tydelig navn
    static func navn(i tekst: String) -> String? { kandidater(i: tekst).first }

    /// Navnet etter hilsenen først, så navnelinjer helt nederst i teksten.
    /// Varselet vises bare når ingen av dem stemmer med avsenderen: «Takk Tuva.» øverst og
    /// «Stine Høivik» nederst er Stine som takker Tuva, ikke Tuva som signerer (Tor 9.12.2026).
    static func kandidater(i tekst: String) -> [String] {
        var linjer: [String] = []
        for rå in tekst.components(separatedBy: .newlines) {
            let l = rå.trimmingCharacters(in: .whitespaces)
            let lower = l.lowercased()
            // Stopp ved sitert historikk
            if erSitatstart(l, lower) { break }
            linjer.append(l)
        }
        // Siste hilsen eller «-- » i teksten. «Takk Tuva» er en takk til mottakeren, ikke en signatur.
        guard let i = linjer.lastIndex(where: { (erHilsen($0) && !erTakkTil($0)) || $0 == "--" || $0 == "-- " })
        else { return [] }
        var navn: String?
        // «Mvh Janne» / «Hilsen, Janne» på samme linje
        if let rest = navnEtterHilsen(linjer[i]), let n = somNavn(rest) { navn = n }
        else if let l = linjer.dropFirst(i + 1).prefix(3).first(where: { !$0.isEmpty }) { navn = somNavn(l) }
        guard let navn else { return [] }
        // Navnelinjer blant de fire siste linjene med tekst (navnet over telefonnummer, tittel o.l.)
        let nederst = linjer.filter { !$0.isEmpty }.suffix(4).compactMap(somNavn)
        return [navn] + nederst.filter { $0 != navn }
    }

    /// «Takk Tuva» / «Tusen takk, Janne» – takken går til noen, navnet er ikke avsenderens
    private static func erTakkTil(_ linje: String) -> Bool {
        let l = linje.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " ,.!:-"))
        guard let t = ["tusen takk", "takk"].first(where: { l.hasPrefix($0) }) else { return false }
        return !l.dropFirst(t.count).trimmingCharacters(in: CharacterSet(charactersIn: " ,.!:-")).isEmpty
    }

    /// Starter den siterte historikken her? Da er resten skrevet av noen andre, og en hilsen der
    /// er ikke avsenderens. iPhone skriver «6. des. 2026 kl. 20:15 skrev Navn <adresse>:» uten «Den»
    /// foran, og i tekst laget fra HTML mangler «>» – da ble signaturen i sitatet lest (Tor 7.12.2026).
    private static func erSitatstart(_ l: String, _ lower: String) -> Bool {
        if l.hasPrefix(">") || lower.hasPrefix("-----original") || lower.hasPrefix("-----opprinnelig")
            || lower.hasPrefix("________________________________")
            || lower.hasPrefix("fra: ") || lower.hasPrefix("from: ") { return true }
        let skrev = [" skrev", " skreiv", " wrote", " schrieb", " a écrit", " escribió"]
        guard skrev.contains(where: { lower.contains($0) }) else { return false }
        // «… skrev Navn <adresse>:» – også når adressen har havnet på neste linje
        return lower.hasSuffix(":") || l.first?.isNumber == true
            || lower.hasPrefix("den ") || lower.hasPrefix("on ")
    }

    private static func erHilsen(_ linje: String) -> Bool {
        let l = linje.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " ,.!:-"))
        guard l.count <= 40 else { return false }
        return hilsener.contains { l == $0 || l.hasPrefix($0 + " ") || l.hasPrefix($0 + ",") }
    }

    private static func navnEtterHilsen(_ linje: String) -> String? {
        let lower = linje.lowercased()
        guard let h = hilsener.sorted(by: { $0.count > $1.count }).first(where: { lower.hasPrefix($0) }) else { return nil }
        let rest = linje.dropFirst(h.count).trimmingCharacters(in: CharacterSet(charactersIn: " ,.!:-"))
        return rest.isEmpty ? nil : rest
    }

    /// Ser linja ut som et navn? 1–5 ord med stor forbokstav, ingen tall, adresser eller lenker.
    private static func somNavn(_ linje: String) -> String? {
        let l = linje.trimmingCharacters(in: CharacterSet(charactersIn: " ,.*_"))
        guard (2...50).contains(l.count), !l.contains("@"), !l.lowercased().contains("http"),
              l.rangeOfCharacter(from: .decimalDigits) == nil else { return nil }
        let lower = l.lowercased()
        if ["sendt fra", "sent from", "hent outlook", "get outlook"].contains(where: lower.hasPrefix) { return nil }
        let ord = l.split(separator: " ")
        guard (1...5).contains(ord.count),
              ord.allSatisfy({ $0.first?.isUppercase == true || $0.count <= 3 }),
              ord.first?.first?.isUppercase == true else { return nil }
        return l
    }

    /// Ord i navnet, uten aksenter og tegn («Håkonsen» = «hakonsen»)
    private static func ord(_ s: String) -> Set<String> {
        let renset = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "nb"))
        return Set(renset.components(separatedBy: CharacterSet.letters.inverted).filter { $0.count >= 2 })
    }

    /// Stemmer navnet med signaturen? Ett felles ord holder («Janne» = «Janne L. Håkonsen»).
    /// Ordene i adressen teller også (janne.hakonsen@… signert «Janne»).
    static func stemmer(navn: String, adresse: String, signatur: String) -> Bool {
        let sig = ord(signatur)
        guard !sig.isEmpty else { return true }
        let lokal = adresse.split(separator: "@").first.map(String.init) ?? ""
        return !sig.isDisjoint(with: ord(navn)) || !sig.isDisjoint(with: ord(lokal))
    }

    /// Signaturen finnes én gang per e-post (teksten fra HTML er dyr å lage på nytt hver gang)
    @MainActor private static var funnet: [String: [String]] = [:]

    @MainActor static func kandidater(id: String, tekst: () -> String) -> [String] {
        if let k = funnet[id] { return k }
        let k = kandidater(i: tekst())
        funnet[id] = k
        return k
    }

    // MARK: «Ikke vis igjen»

    private static let ignorerKey = "brev.signaturIgnorer"

    /// Varselet for denne adressen og dette signaturnavnet er skjult
    static func ignorert(_ adresse: String, _ signatur: String) -> Bool {
        let alle = UserDefaults.standard.dictionary(forKey: ignorerKey) as? [String: String]
        return alle?[adresse.lowercased()] == signatur
    }

    static func ignorer(_ adresse: String, _ signatur: String) {
        var alle = (UserDefaults.standard.dictionary(forKey: ignorerKey) as? [String: String]) ?? [:]
        alle[adresse.lowercased()] = signatur
        UserDefaults.standard.set(alle, forKey: ignorerKey)
    }

    /// Varsel for e-posten: (navnet som vises, navnet i signaturen) – eller nil
    @MainActor static func avvik(_ item: MailItem, tekst: () -> String) -> (vist: String, signatur: String)? {
        guard let fra = item.sender, !MailItem.egneAdresser.contains(fra.address.lowercased()),
              case let alle = kandidater(id: item.id, tekst: tekst), let sig = alle.first else { return nil }
        let vist = NameBook.display(fra, dato: item.date)
        let navn = vist == fra.address ? "" : vist
        guard !alle.contains(where: { stemmer(navn: navn, adresse: fra.address, signatur: $0) }),
              !ignorert(fra.address, sig) else { return nil }
        return (vist, sig)
    }
}

/// Raden over teksten i leseren: «Signert Janne L. Håkonsen – navnet er Nestleder Foreningen». Endre navn / Ikke vis igjen.
struct SignaturVarsel: View {
    let item: MailItem
    let tekst: () -> String
    @State private var endrer = false
    @State private var skjult = false
    @State private var versjon = 0

    var body: some View {
        let _ = versjon
        if !skjult, let fra = item.sender, let avvik = Signaturnavn.avvik(item, tekst: tekst) {
            HStack(spacing: 10) {
                Image(systemName: "person.crop.circle.badge.exclamationmark")
                    .foregroundStyle(.orange)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Signert «\(avvik.signatur)»").fontWeight(.semibold)
                    Text(avvik.vist == fra.address ? "Avsenderen har ikke noe navn." : "Navnet er «\(avvik.vist)».")
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button("Endre navn") { endrer = true }
                    .buttonStyle(.borderless)
                Menu {
                    Button { endrer = true } label: { Label("Endre navn", systemImage: "pencil") }
                    Button {
                        Signaturnavn.ignorer(fra.address, avvik.signatur)
                        withAnimation(.snappy) { skjult = true }
                    } label: { Label("Ikke vis igjen for \(fra.address)", systemImage: "eye.slash") }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(minWidth: 30, minHeight: 30)
                        .padding(7).contentShape(Rectangle()).padding(-7)   // 44 pt trykkflate (feiljakt b06-12)
                }
                .menuIndicator(.hidden)
                .buttonStyle(.borderless)
                .accessibilityLabel("Flere valg")
            }
            .font(.subheadline)
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityElement(children: .contain)
            .sheet(isPresented: $endrer) {
                EndreNavnArk(adresse: fra.address,
                             navnNå: avvik.vist == fra.address ? nil : avvik.vist,
                             signaturNavn: avvik.signatur,
                             forslag: avvik.signatur)
                    #if os(iOS)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    #endif
            }
            .onReceive(NotificationCenter.default.publisher(for: .brevNavnEndret)) { _ in versjon += 1 }
        }
    }
}
