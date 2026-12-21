import SwiftUI
import SwiftMail

/// Til/Kopi/Bcc med adressene som bobler, som i Apple Mail og Gmail (Tor 4.12.2026).
///
/// - Hver ferdige adresse er en blå boble med navnet (fra kontaktene og folk du har hatt e-post med),
///   eller adressen hvis navnet er ukjent. Ugyldige adresser er røde.
/// - Du skriver alltid bakerst: trykk hvor som helst i linja, så havner markøren etter siste boble.
///   (Før havnet den midt i en adresse når feltet var vanlig tekst.)
/// - Slett (⌫) i tomt felt markerer siste boble, ett trykk til fjerner den.
/// - Trykk på en boble: meny med navn og adresse, Kopier adressen og Fjern.
/// - Komma, semikolon, mellomrom, retur eller Tab etter en adresse gjør den til en boble.
///
/// Feltet lagres fortsatt som tekst («a@x.no, b@y.no, det du skriver nå»), så forslag,
/// kladder, utboks og sending virker som før. Brukes både på iPhone og Mac.
struct MottakerFelt<Felt: View>: View {
    @Binding var tekst: String
    /// Feltet har fokus nå (styres av skrivevinduets FocusState)
    var aktiv: Bool
    /// Gir feltet fokus (markøren havner bakerst)
    var fokuser: () -> Void
    /// De andre feltene en boble kan flyttes til (menyen på boblen og dra-og-slipp, Tor 15.12.2026)
    var flyttTil: [MottakerMål] = []
    /// Selve tekstfeltet for det du skriver nå; skrivevinduet legger på fokus, tastatur og hurtigtaster
    @ViewBuilder var felt: (Binding<String>) -> Felt

    @ObservedObject private var kontakter = ContactDirectory.shared
    /// Boblen som er markert med ⌫ (fjernes ved neste ⌫)
    @State private var markert: Int?
    /// Boblen du endrer navn på (Tor 5.12.2026)
    @State private var endrerNavn: EmailAddress?
    /// Feltet kjenner seg selv igjen når en boble slippes tilbake der den kom fra
    @State private var feltID = UUID()
    /// En boble dras over feltet nå
    @State private var målrettet = false
    /// Om feltet har fokus akkurat nå (leses i tekstfeltets setter, som kan kalles etter at fokus er flyttet)
    @State private var fokus = FokusNå()
    final class FokusNå { var aktiv = false }

    /// Usynlig tegn foran det du skriver, så ⌫ i tomt felt merkes (tekstfeltet sier ellers ikke fra)
    private static var vakt: String { "\u{200B}" }
    /// To ulike vakttegn som byttes etter hver ⌫ i tomt felt. Teksten i lista endres ikke når en boble bare
    /// markeres, så feltet fikk aldri vakttegnet tilbake – andre ⌫ traff et helt tomt felt og gjorde ingenting
    /// (Tor 21.12.2026: «kan fortsatt ikke backspace for å fjerne navnet»). Nytt tegn = feltet tegnes på nytt.
    private static var vakter: [String] { ["\u{200B}", "\u{2060}"] }
    @State private var vaktNr = 0
    private var vaktNå: String { Self.vakter[vaktNr % 2] }
    private static func harVakt(_ s: String) -> Bool { vakter.contains { s.contains($0) } }
    private static func utenVakt(_ s: String) -> String {
        vakter.reduce(s) { $0.replacingOccurrences(of: $1, with: "") }
    }

    var body: some View {
        let delt = Self.deler(tekst)
        let ferdige = delt.ferdige
        let utkast = delt.utkast
        // Uten fokus vises også det du skrev sist som boble
        let bobler = aktiv || utkast.isEmpty ? ferdige : ferdige + [utkast]
        let _ = { fokus.aktiv = aktiv }()
        MottakerLayout {
            // Adressen er ID-en (med nummer for dubletter), så menyen ikke havner på feil boble når én fjernes (feiljakt b05-06)
            ForEach(MottakerBoble.liste(bobler)) { b in
                boble(b.bit, indeks: b.indeks)
            }
            felt(utkastBinding(ferdige: ferdige, utkast: aktiv || utkast.isEmpty ? utkast : ""))
                .frame(minWidth: 40, maxWidth: .infinity, alignment: .leading)
                #if os(macOS)
                // ⌫ i tomt felt: første trykk markerer siste boble, neste fjerner den. På Mac sa ikke
                // tekstfeltet fra om ⌫ i tomt felt, så det virket ikke (Tor 17.12.2026).
                .onKeyPress(.delete) { slettTast(ferdige: ferdige, utkast: utkast) }
                #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(målrettet ? Theme.accent.opacity(0.12) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { fokuser() }
        // Slipp en boble fra et annet felt her: den flyttes (Tor 15.12.2026). Adresser dratt fra andre apper legges til.
        .dropDestination(for: String.self) { ting, _ in
            mottaDropp(ting)
        } isTargeted: { målrettet = $0 }
        .sheet(item: $endrerNavn) { a in
            EndreNavnArk(adresse: a.address, navnNå: a.name)
                #if os(iOS)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                #endif
        }
        .onChange(of: aktiv) { _, nå in
            fokus.aktiv = nå
            // Bare når du går ut: et klikk på en boble gir feltet fokus og markerer boblen samtidig
            if !nå { markert = nil }
            // Forlater du feltet, blir det du skrev en boble
            if !nå { tekst = Self.normalisert(tekst, ferdigstill: true) }
        }
    }

    // MARK: Boblene

    private func boble(_ bit: String, indeks: Int) -> some View {
        let (navn, adresse) = Self.navnOgAdresse(bit)
        let visning = navn ?? kontakter.navn(for: adresse) ?? adresse
        let gyldig = AdresseSjekk.gyldig(adresse)
        let farge: Color = gyldig ? Theme.accent : .orange
        let valgt = markert == indeks
        let etikett = Text(visning)
            // Hele navnet, brytes heller over to linjer enn å kuttes med «…» (aldri ellipser, Tor 11.12.2026)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(valgt ? Color.white : farge)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(valgt ? farge : farge.opacity(0.15),
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        #if os(macOS)
        // Mac (Tor 17.12.2026): en meny-knapp tok imot musa, så boblen kunne ikke dras til Kopi/Bcc.
        // Som i Apple Mail: klikk markerer boblen (⌫ fjerner den), høyreklikk gir menyen, og boblen kan dras.
        return etikett
            .simultaneousGesture(TapGesture().onEnded {
                fokuser()
                markert = indeks
            })
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { fokuser(); markert = indeks }
            .contextMenu { boblemeny(bit, indeks: indeks, visning: visning, adresse: adresse, gyldig: gyldig) }
            .onDrag {
                let b = $tekst
                MottakerDra.pågående = MottakerDra.Flytt(kilde: feltID, bit: bit) {
                    b.wrappedValue = Self.fjernet(bit, fra: b.wrappedValue)
                }
                return NSItemProvider(object: bit as NSString)
            }
            .help(visning == adresse ? adresse : "\(visning) <\(adresse)>")
            .accessibilityLabel(gyldig ? visning : "\(visning), ugyldig adresse")
            .accessibilityHint("Klikk for å markere, høyreklikk for adressen")
        #else
        return Menu {
            boblemeny(bit, indeks: indeks, visning: visning, adresse: adresse, gyldig: gyldig)
        } label: {
            etikett
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
        // Langt trykk og dra boblen til et annet felt, som i Apple Mail (Tor 15.12.2026)
        .draggable({ () -> String in
            let b = $tekst
            MottakerDra.pågående = MottakerDra.Flytt(kilde: feltID, bit: bit) {
                b.wrappedValue = Self.fjernet(bit, fra: b.wrappedValue)
            }
            return bit
        }())
        .accessibilityLabel(gyldig ? visning : "\(visning), ugyldig adresse")
        .accessibilityHint("Vis adressen eller fjern mottakeren")
        #endif
    }

    @ViewBuilder
    private func boblemeny(_ bit: String, indeks: Int, visning: String, adresse: String, gyldig: Bool) -> some View {
        Section(visning == adresse ? adresse : "\(visning)\n\(adresse)") {
            Button { endrerNavn = EmailAddress(name: visning == adresse ? nil : visning, address: adresse) } label: {
                Label("Endre navn", systemImage: "pencil")
            }
            .disabled(!gyldig)
            Button { Utklipp.kopier(adresse) } label: { Label("Kopier adressen", systemImage: "doc.on.doc") }
            ForEach(flyttTil) { mål in
                Button { flytt(bit, til: mål) } label: {
                    Label("Flytt til \(mål.navn)", systemImage: "arrowshape.turn.up.right")
                }
            }
            Button(role: .destructive) { fjern(indeks) } label: { Label("Fjern", systemImage: "xmark.circle") }
        }
    }

    private func flytt(_ bit: String, til mål: MottakerMål) {
        markert = nil
        mål.legg(bit)
        tekst = Self.fjernet(bit, fra: tekst)
    }

    /// En boble (eller adresser fra en annen app) er sluppet i dette feltet
    private func mottaDropp(_ ting: [String]) -> Bool {
        målrettet = false
        if let p = MottakerDra.pågående, ting.first == p.bit {
            MottakerDra.pågående = nil
            guard p.kilde != feltID else { return false }   // sluppet der den kom fra
            tekst = Self.leggTil(p.bit, i: tekst)
            p.fjern()
            return true
        }
        let adresser = ting.flatMap { $0.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" }) }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.contains("@") }
        guard !adresser.isEmpty else { return false }
        for a in adresser { tekst = Self.leggTil(a, i: tekst) }
        return true
    }

    private func fjern(_ indeks: Int) {
        var (ferdige, utkast) = Self.deler(tekst)
        if !aktiv, !utkast.isEmpty { ferdige.append(utkast); utkast = "" }
        guard ferdige.indices.contains(indeks) else { return }
        ferdige.remove(at: indeks)
        markert = nil
        tekst = Self.sett(ferdige, utkast)
    }

    #if os(macOS)
    private func slettTast(ferdige: [String], utkast: String) -> KeyPress.Result {
        if let m = markert { fjern(m); return .handled }
        guard utkast.isEmpty, let siste = ferdige.indices.last else { return .ignored }
        markert = siste
        return .handled
    }
    #endif

    // MARK: Det du skriver nå

    private func utkastBinding(ferdige: [String], utkast: String) -> Binding<String> {
        Binding(
            get: { vaktNå + utkast },
            set: { rå in
                let ny = Self.utenVakt(rå)
                // Uendret tekst (Mac skriver feltet tilbake når det mister fokus): gjør ingenting.
                // Før ble det du skrev borte når du trykket Kopi/Bcc – i det øyeblikket viser feltet tomt,
                // og den tomme teksten ble skrevet over adressen (Tor 17.12.2026).
                if Self.harVakt(rå), ny == utkast || ny == Self.deler(tekst).utkast { return }
                // Feltet har ikke fokus lenger: det er Mac som skriver tilbake, ikke deg som skriver.
                // Det skal aldri viske ut en adresse som ikke er blitt boble ennå (Tor 17.12.2026).
                if !fokus.aktiv { return }
                // ⌫ i tomt felt: vakttegnet er borte og det var ingenting skrevet
                if !Self.harVakt(rå), ny.isEmpty, utkast.isEmpty {
                    guard let siste = ferdige.indices.last else { return }
                    // Markert boble (med ⌫ eller et klikk på den) fjernes – ikke bare den siste
                    if let m = markert, ferdige.indices.contains(m) {
                        fjern(m)
                    } else {
                        markert = siste
                        tekst = Self.sett(ferdige, "")
                    }
                    vaktNr += 1   // nytt vakttegn, så feltet får det tilbake og neste ⌫ merkes
                    return
                }
                markert = nil
                tekst = Self.normalisert(Self.sett(ferdige, ny), ferdigstill: false)
            }
        )
    }

    // MARK: Tekst ↔ bobler

    /// Ferdige adresser og det som skrives nå (teksten etter siste komma/semikolon)
    static func deler(_ tekst: String) -> (ferdige: [String], utkast: String) {
        let biter = tekst.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard let siste = biter.last else { return ([], "") }
        return (biter.dropLast().filter { !$0.isEmpty }, siste)
    }

    /// Legger en adresse til som boble (foran det du skriver nå), men ikke hvis den alt står der
    static func leggTil(_ bit: String, i tekst: String) -> String {
        var (ferdige, utkast) = deler(tekst)
        let ny = navnOgAdresse(bit).adresse.lowercased()
        if ferdige.contains(where: { navnOgAdresse($0).adresse.lowercased() == ny }) { return tekst }
        ferdige.append(bit)
        return sett(ferdige, utkast)
    }

    /// Tar bort én boble (den første med akkurat denne teksten), også om den bare står som det du skrev sist
    static func fjernet(_ bit: String, fra tekst: String) -> String {
        var (ferdige, utkast) = deler(tekst)
        if let i = ferdige.firstIndex(of: bit) {
            ferdige.remove(at: i)
        } else if utkast.trimmingCharacters(in: .whitespaces) == bit {
            utkast = ""
        }
        return sett(ferdige, utkast)
    }

    /// Tar bort alle bobler med denne adressen (brukes når et forslag flytter adressen til et annet felt)
    static func utenAdresse(_ adresse: String, fra tekst: String) -> String {
        let (ferdige, utkast) = deler(tekst)
        let nøkkel = adresse.lowercased()
        let igjen = ferdige.filter { navnOgAdresse($0).adresse.lowercased() != nøkkel }
        return igjen.count == ferdige.count ? tekst : sett(igjen, utkast)
    }

    static func sett(_ ferdige: [String], _ utkast: String) -> String {
        ferdige.isEmpty ? utkast : ferdige.joined(separator: ", ") + ", " + utkast
    }

    /// Tab med noe skrevet i feltet: blir en boble som med Retur, og markøren blir stående (Tor 16.12.2026).
    /// Gir `false` i tomt felt, så Tab går videre til neste felt.
    static func tabLagerBoble(_ tekst: Binding<String>) -> Bool {
        guard !deler(tekst.wrappedValue).utkast.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        tekst.wrappedValue = normalisert(tekst.wrappedValue, ferdigstill: true)
        return true
    }

    /// Mellomrom etter en adresse gjør den ferdig. `ferdigstill`: det som skrives nå blir også ferdig.
    static func normalisert(_ tekst: String, ferdigstill: Bool) -> String {
        var (ferdige, utkast) = deler(tekst)
        let trimmet = utkast.trimmingCharacters(in: .whitespaces)
        if trimmet.contains("@"), !trimmet.contains("<") || trimmet.contains(">"),
           ferdigstill || utkast.hasSuffix(" ") {
            ferdige.append(trimmet)
            utkast = ""
        } else if ferdigstill, !trimmet.isEmpty {
            // Uten @ blir det stående som du skrev det (navn du søkte på), men vises som boble uten fokus
            return sett(ferdige, trimmet)
        }
        return sett(ferdige, utkast)
    }

    /// «Ola Nordmann <ola@x.no>» → navn og adresse; ellers bare adressen
    static func navnOgAdresse(_ bit: String) -> (navn: String?, adresse: String) {
        if let start = bit.firstIndex(of: "<"), let slutt = bit.lastIndex(of: ">"), start < slutt {
            let adresse = String(bit[bit.index(after: start)..<slutt]).trimmingCharacters(in: .whitespaces)
            let navn = bit[..<start].trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
            return (navn.isEmpty ? nil : navn, adresse)
        }
        return (nil, bit.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")))
    }
}

extension ContactDirectory {
    /// Navnet til en adresse, fra kontaktene eller folk du har hatt e-post med
    func navn(for adresse: String) -> String? {
        let nøkkel = adresse.lowercased()
        if let eget = NameBook.name(for: nøkkel) { return eget }
        if let k = kjente[nøkkel], !k.name.isEmpty, k.name.lowercased() != nøkkel { return k.name }
        if let k = stored.first(where: { $0.address.lowercased() == nøkkel }), !k.name.isEmpty { return k.name }
        return nil
    }
}

/// Boblene etter hverandre med linjeskift når det ikke er plass. Det siste elementet (tekstfeltet)
/// fyller resten av linja, eller får en ny linje hvis det er under 80 pt igjen.
struct MottakerLayout: Layout {
    var avstand: CGFloat = 5
    var linjeavstand: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let bredde = proposal.width ?? 320
        let r = plasser(bredde: bredde, subviews: subviews)
        return CGSize(width: bredde, height: r.høyde)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = plasser(bredde: bounds.width, subviews: subviews)
        for (i, ramme) in r.rammer.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + ramme.minX, y: bounds.minY + ramme.minY),
                              proposal: ProposedViewSize(width: ramme.width, height: ramme.height))
        }
    }

    private func plasser(bredde: CGFloat, subviews: Subviews) -> (rammer: [CGRect], høyde: CGFloat) {
        var rammer: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, linjehøyde: CGFloat = 0
        // Linjene sentreres i høyden etterpå, så boblene og teksten står på linje
        var linjer: [[Int]] = [[]]
        for (i, s) in subviews.enumerated() {
            // Utvidet navneboble: egen linje i full bredde (Tor 7.12.2026, skisse A)
            if s[HelLinje.self] {
                if x > 0 { x = 0; y += linjehøyde + linjeavstand; linjehøyde = 0; linjer.append([]) }
                let st = s.sizeThatFits(ProposedViewSize(width: bredde, height: nil))
                rammer.append(CGRect(x: 0, y: y, width: bredde, height: st.height))
                linjer[linjer.count - 1].append(i)
                y += st.height + linjeavstand
                linjer.append([])
                continue
            }
            let sist = i == subviews.count - 1
            var st = s.sizeThatFits(ProposedViewSize(width: sist ? nil : bredde, height: nil))
            st.width = min(st.width, bredde)
            if sist {
                if x > 0, bredde - x < 80 { x = 0; y += linjehøyde + linjeavstand; linjehøyde = 0; linjer.append([]) }
                st.width = bredde - x
            } else if x > 0, x + st.width > bredde {
                x = 0; y += linjehøyde + linjeavstand; linjehøyde = 0; linjer.append([])
            }
            rammer.append(CGRect(x: x, y: y, width: st.width, height: st.height))
            linjer[linjer.count - 1].append(i)
            x += st.width + avstand
            linjehøyde = max(linjehøyde, st.height)
        }
        for linje in linjer {
            let topp = linje.map { rammer[$0].minY }.min() ?? 0
            let høyde = linje.map { rammer[$0].height }.max() ?? 0
            for i in linje { rammer[i].origin.y = topp + (høyde - rammer[i].height) / 2 }
        }
        // Sluttet med en hel linje: avstanden under den skal ikke telles med
        let slutt = linjer.last?.isEmpty == true && linjehøyde == 0 && y > 0 ? y - linjeavstand : y + linjehøyde
        return (rammer, slutt)
    }
}

/// Én boble i Til/Kopi/Bcc med stabil ID (feiljakt b05-06)
struct MottakerBoble: Identifiable {
    let id: String
    let bit: String
    let indeks: Int

    static func liste(_ bobler: [String]) -> [MottakerBoble] {
        var sett: [String: Int] = [:]
        return bobler.enumerated().map { i, bit in
            let nøkkel = bit.trimmingCharacters(in: .whitespaces).lowercased()
            let n = sett[nøkkel, default: 0]
            sett[nøkkel] = n + 1
            return MottakerBoble(id: "\(nøkkel)#\(n)", bit: bit, indeks: i)
        }
    }
}

/// Et felt en boble kan flyttes til (Til, Kopi eller Bcc)
struct MottakerMål: Identifiable {
    let navn: String
    /// Legger boblen til i feltet (og viser feltet hvis det var skjult)
    let legg: (String) -> Void
    var id: String { navn }
}

/// Boblen som dras nå, så feltet den slippes i kan ta den bort fra feltet den kom fra (Tor 15.12.2026)
@MainActor
enum MottakerDra {
    struct Flytt {
        let kilde: UUID
        let bit: String
        let fjern: () -> Void
    }
    static var pågående: Flytt?
}
