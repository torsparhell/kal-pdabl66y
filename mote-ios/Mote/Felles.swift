import Felles
import SwiftUI
import QuickLook

// MARK: - Innlogging

struct LoginView: View {
    var ferdig: () -> Void
    @State private var epost = ""
    @State private var passord = ""
    @State private var opptatt = false
    /// Riktig passord, men koden fra Proton mangler (29.12.2026)
    @State private var halv: HalvInnlogging?

    var body: some View {
        NavigationStack {
            Form {
                if let halv {
                    KodeDel(halv, farge: .indigo, tilbake: { self.halv = nil }) { inne($0) }
                } else {
                    felter
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Møter")
        }
        .feilbanner()
        // Kontoen er kjent, men økta mangler koden: spør om den med en gang
        .onAppear { if halv == nil { halv = API.shared.venterPaKode } }
    }

    @ViewBuilder private var felter: some View {
        Section {
            Text("Logg inn med samme konto som i Gjøreliste og de andre appene dine.")
                .foregroundStyle(.secondary)
        }
        Section {
            PasskeyDel(farge: .indigo) { inne($0) }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        }
        Section {
            TextField("E-post", text: $epost)
                .epostFelt()
                .autocorrectionDisabled()
            SecureField("Passord", text: $passord)
                .textContentType(.password)
        }
        Section {
            Button(opptatt ? "Logger inn" : "Logg inn") { Task { await loggInn() } }
                .disabled(opptatt || epost.isEmpty || passord.isEmpty)
        }
    }

    /// Ferdig innlogget: først nå lagres økta, og møtene hentes
    private func inne(_ okt: SupabaseOkt) {
        API.shared.taInn(okt)
        passord = ""
        ferdig()
    }

    private func loggInn() async {
        opptatt = true
        defer { opptatt = false }
        do {
            if let h = try await API.shared.signIn(email: epost.trimmingCharacters(in: .whitespaces).lowercased(), password: passord) {
                passord = ""
                halv = h
                return
            }
            ferdig()
        } catch {
            Feilbanner.shared.vis(tjeneste: "Innloggingen i Supabase", feil: error, sted: "Innlogging")
        }
    }
}

// MARK: - Angre-boble (som i Mail)

struct AngreBoble: View {
    @Environment(Store.self) private var store
    @State private var vis: Store.Angre?

    var body: some View {
        Group {
            if let a = vis {
                HStack(spacing: 16) {
                    Text(a.tekst).font(.subheadline)
                    Button("Angre") { a.handling(); store.angre = nil }
                        .font(.subheadline.bold())
                }
                .padding(.horizontal, 18).padding(.vertical, 12)
                .glassEffect(.regular, in: .capsule)
                .padding(.bottom, 70)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring, value: vis?.id)
        .onChange(of: store.angre?.id) { _, _ in vis = store.angre }
        .task(id: vis?.id) {
            guard vis != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { vis = nil; store.angre = nil }
        }
    }
}

// MARK: - Tekst med Markdown

/// Viser saksframstillingen som lesbar tekst på mobilen: avsnitt, fet skrift og punktlister.
struct MarkdownTekst: View {
    let tekst: String
    /// Avsnittene deles opp én gang per tekst, ikke for hver tegning (feiljakt 2026-12-22-yt-mote-2)
    @State private var delt: (tekst: String, avsnitt: [String])?
    private var avsnittNaa: [String] { delt?.tekst == tekst ? (delt?.avsnitt ?? []) : avsnitt }
    var body: some View {
        // Ikke LazyVStack: teksten står i listerader, der lat tegning gir feil radhøyde og hopp i rullingen
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(avsnittNaa.enumerated()), id: \.offset) { _, a in
                if let t = Tabell(a) {
                    TabellListe(tabell: t)
                } else if a.hasPrefix("### ") || a.hasPrefix("## ") {
                    Text(a.drop { $0 == "#" || $0 == " " }).font(.headline).padding(.top, 6)
                } else if a == "---" {
                    Divider()
                } else {
                    Text(attr(a))
                }
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: tekst) { delt = (tekst, avsnitt) }
    }

    private var avsnitt: [String] {
        tekst.replacingOccurrences(of: "\r", with: "")
            .components(separatedBy: "\n\n")
            .flatMap(Self.skillUtOverskrifter)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("<!--") }
    }

    /// En overskrift uten tomlinje etter seg blir et eget avsnitt, så teksten under ikke vises som overskrift (feiljakt b28-10)
    private static func skillUtOverskrifter(_ a: String) -> [String] {
        var ut: [String] = []
        var naa: [String] = []
        for l in a.components(separatedBy: "\n") {
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("## ") || t.hasPrefix("### ") {
                if !naa.isEmpty { ut.append(naa.joined(separator: "\n")); naa = [] }
                ut.append(t)
            } else {
                naa.append(l)
            }
        }
        if !naa.isEmpty { ut.append(naa.joined(separator: "\n")) }
        return ut
    }
    private func attr(_ s: String) -> AttributedString {
        let linjer = s.components(separatedBy: "\n").map { l -> String in
            let t = l.trimmingCharacters(in: .whitespaces)
            return t.hasPrefix("- ") ? "•\u{00A0}" + t.dropFirst(2) : t
        }.joined(separator: "\n")
        return (try? AttributedString(markdown: linjer, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(linjer)
    }
}

// MARK: - Tabeller som liste (Tor 9.12.2026, valg A)

/// En Markdown-tabell («| a | b |»). Hver rad vises som en rad i Innstillinger-stil:
/// navnet til venstre, de midterste kolonnene under, siste kolonne til høyre.
struct Tabell {
    let hode: [String]
    let rader: [[String]]
    init?(_ avsnitt: String) {
        let linjer = avsnitt.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        guard linjer.count >= 2, linjer.allSatisfy({ $0.hasPrefix("|") }) else { return nil }
        func celler(_ l: String) -> [String] {
            var c = l.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            if c.first == "" { c.removeFirst() }
            if c.last == "" { c.removeLast() }
            return c
        }
        let alle = linjer.map(celler)
        let erSkille: ([String]) -> Bool = { $0.allSatisfy { $0.allSatisfy { "-: ".contains($0) } && !$0.isEmpty } }
        guard let h = alle.first, h.count >= 2 else { return nil }
        hode = h
        var r: [[String]] = []
        var forrige = ""
        for c in alle.dropFirst() where !erSkille(c) {
            var c = c
            // «… + alle tillitsvalgte» betyr raden over pluss noe – skriv det helt ut (ingen ellipser)
            if let f = c.first, f.hasPrefix("…") || f.hasPrefix("...") {
                let rest = f.drop { $0 == "…" || $0 == "." || $0 == " " }
                c[0] = forrige.isEmpty ? String(rest) : "\(forrige) \(rest)"
            } else if let f = c.first { forrige = f }
            r.append(c)
        }
        guard !r.isEmpty else { return nil }
        rader = r
    }
}

struct TabellListe: View {
    let tabell: Tabell
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(tabell.rader.enumerated()), id: \.offset) { i, r in
                if i > 0 { Divider() }
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(md(r.first ?? "")).fixedSize(horizontal: false, vertical: true)
                        let midt = Array(r.dropFirst().dropLast().enumerated()).map { j, v in
                            let h = j + 1 < tabell.hode.count ? tabell.hode[j + 1] : ""
                            return h.isEmpty ? v : "\(h): \(v)"
                        }
                        if !midt.isEmpty {
                            Text(midt.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 8)
                    if r.count > 1 { Text(md(r.last ?? "")).multilineTextAlignment(.trailing).monospacedDigit() }
                }
                .padding(.vertical, 8)
            }
        }
    }
    private func md(_ s: String) -> AttributedString { (try? AttributedString(markdown: s)) ?? AttributedString(s) }
}

// MARK: - Kort fortalt og forslag delt i linjer (Tor 9.12.2026)

/// Deler en tett tekst i linjer: én setning per linje, «Forslag:» med eget merke og egen linje,
/// og korte «Etikett: verdi» som rad med etiketten til venstre og verdien til høyre.
struct OppdeltTekst: View {
    let tekst: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(biter.enumerated()), id: \.offset) { i, b in
                if i > 0 { Divider().padding(.vertical, 8) }
                switch b {
                case .forslag(let t):
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Forslag").font(.caption.bold()).foregroundStyle(.tint)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(.tint.opacity(0.15), in: .rect(cornerRadius: 6))
                        Text(t)
                    }
                case .rad(let e, let v):
                    HStack { Text(e).foregroundStyle(.secondary); Spacer(minLength: 8); Text(v).multilineTextAlignment(.trailing) }
                case .linje(let t):
                    Text(t)
                }
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    enum Bit { case linje(String), forslag(String), rad(String, String) }

    var biter: [Bit] { OppdeltTekst.del(tekst) }

    static func del(_ tekst: String) -> [Bit] {
        var ut: [Bit] = []
        for linje in tekst.components(separatedBy: "\n") {
            let l = linje.trimmingCharacters(in: .whitespaces)
            if l.isEmpty { continue }
            // «Forslag:» starter alltid en ny bit, også midt i en setning
            let deler = l.components(separatedBy: "Forslag:")
            for (i, d) in deler.enumerated() {
                let d = d.trimmingCharacters(in: .whitespaces)
                // Forslaget er første setning etter «Forslag:»; resten blir vanlige linjer
                var ss = setninger(d)
                if i > 0, !ss.isEmpty { let f = ss.removeFirst(); ut.append(.forslag(f.prefix(1).uppercased() + f.dropFirst())) }
                for s in ss {
                    if let k = s.firstIndex(of: ":"), s.distance(from: s.startIndex, to: k) <= 20,
                       !s[..<k].contains(where: { $0.isNumber || $0 == "." }) {
                        let e = String(s[..<k]), v = s[s.index(after: k)...].trimmingCharacters(in: .whitespaces)
                        if !v.isEmpty && v.count <= 40 { ut.append(.rad(e, v.hasSuffix(".") ? String(v.dropLast()) : v)); continue }
                    }
                    ut.append(.linje(s))
                }
            }
        }
        return ut
    }

    /// Deler etter punktum, spørsmåls- og utropstegn når neste ord starter med stor bokstav
    /// (så «ca. 38 000» og «inkl. mva» blir stående).
    static func setninger(_ t: String) -> [String] {
        var ut: [String] = [], cur = ""
        let tegn = Array(t)
        let punkter = listepunkter(tegn)
        var i = 0
        while i < tegn.count {
            // Nytt nummerert punkt («… vedtar: 1. …», «… fornyes. 2. …») begynner på ny linje
            if punkter.contains(i), !cur.trimmingCharacters(in: .whitespaces).isEmpty {
                ut.append(cur.trimmingCharacters(in: .whitespaces)); cur = ""
            }
            cur.append(tegn[i])
            if ".?!".contains(tegn[i]), i + 2 < tegn.count, tegn[i + 1] == " ", tegn[i + 2].isUppercase,
               !erPunktnummer(cur) {
                ut.append(cur.trimmingCharacters(in: .whitespaces)); cur = ""
            }
            i += 1
        }
        if !cur.trimmingCharacters(in: .whitespaces).isEmpty { ut.append(cur.trimmingCharacters(in: .whitespaces)) }
        return ut
    }

    /// Biten er bare tallet foran et punkt («2.») – det hører til setningen etter, ikke til linja for seg selv
    private static func erPunktnummer(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces).dropLast()
        return (1...2).contains(t.count) && t.allSatisfy(\.isNumber)
    }

    /// Der punktene i en nummerert liste begynner: 1, 2, 3 … i rekkefølge, først i teksten eller etter tegnsetting.
    private static func listepunkter(_ tegn: [Character]) -> Set<Int> {
        var ut: Set<Int> = [], neste = 1
        for i in tegn.indices where tegn[i].isNumber {
            let tall = Array(String(neste))
            let punktum = i + tall.count
            guard punktum + 2 < tegn.count, Array(tegn[i..<punktum]) == tall, tegn[punktum] == ".",
                  tegn[punktum + 1] == " ", tegn[punktum + 2].isUppercase else { continue }
            let foran = tegn[..<i].last { $0 != " " }
            guard i == 0 || (tegn[i - 1] == " " && foran.map { ".:;?!".contains($0) } == true) else { continue }
            ut.insert(i); neste += 1
        }
        return ut
    }
}

// MARK: - Felt med lang tekst

extension View {
    /// Feltet vokser over flere linjer så hele teksten synes (aldri «…»), men teksten er fortsatt én linje:
    /// Retur lukker tastaturet som før i stedet for å sette inn linjeskift.
    func utenLinjeskift(_ tekst: Binding<String>) -> some View { modifier(UtenLinjeskift(tekst: tekst)) }
}

struct UtenLinjeskift: ViewModifier {
    @Binding var tekst: String
    @FocusState private var skriver: Bool
    func body(content: Content) -> some View {
        content.focused($skriver).submitLabel(.done)
            .onChange(of: tekst) { gammel, ny in
                guard ny.contains(where: \.isNewline) else { return }
                tekst = Self.enLinje(ny, foer: gammel)
                // Bare Retur lukker tastaturet, ikke en tekst som limes inn
                if tekst == gammel { skriver = false }
            }
    }

    /// Teksten på én linje. Retur setter ikke inn noe, men i en tekst som limes inn over flere linjer, blir linjeskiftene
    /// til mellomrom – før ble ordene klistret sammen («Styremøte\nOslo» → «StyremøteOslo», kontroll 25.12.2026)
    static func enLinje(_ ny: String, foer: String) -> String {
        let uten = ny.filter { !$0.isNewline }
        return uten == foer ? uten : ny.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}

// MARK: - Symbol og tekst

/// Bilde og tekst side om side. Brukes der `Label` i en listerad mistet teksten og bare ikonet sto igjen
/// (knappene i saken og brikkene i Magasin, etterkontroll 25.12.2026). `enLinje` gir full bredde så ViewThatFits
/// måler riktig; ellers brytes teksten – den kuttes aldri.
struct SymbolTekst: View {
    let tekst: String
    let symbol: String
    var enLinje = false
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(tekst).multilineTextAlignment(.leading)
                .fixedSize(horizontal: enLinje, vertical: true)
        }
    }
}

// MARK: - Lang tittel

/// Navigasjonslinja har én linje. En tittel som ikke får plass der, står hel øverst i innholdet (som i saken),
/// og linja får et kort navn – aldri «…».
struct LangTittel {
    let tittel: String
    let stor: Bool
    var erLang: Bool { tittel.count > (stor ? 18 : 32) }
    func iLinja(_ kort: String) -> String { erLang ? kort : tittel }
}

struct HelTittel: View {
    let tittel: String
    var body: some View {
        Section {
            Text(tittel).font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }
}

// MARK: - Merker

struct StatusMerke: View {
    let status: String
    var body: some View {
        switch status {
        case "ny": merke("Ny", .blue)
        case "endret": merke("Endret", .orange)
        case "trukket": merke("Trukket", .secondary)
        case "utsatt": merke("Utsatt", .secondary)
        default: EmptyView()
        }
    }
    private func merke(_ t: String, _ farge: Color) -> some View {
        Text(t).font(.caption2.bold()).foregroundStyle(farge)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(farge.opacity(0.15), in: .capsule)
    }
}

// MARK: - Åpne originaldokument

/// Åpner originalen i Kvikkvisning (lagret fil) eller e-posten/Drive-dokumentet i nettleseren.
struct DokumentRad: View {
    let dok: Dokument

    #if os(macOS)
    static let metaSkrift: Font = .callout          // 12 pt
    static let sammendragSkrift: Font = .body       // 13 pt
    #else
    static let metaSkrift: Font = .footnote         // 13 pt
    static let sammendragSkrift: Font = .subheadline // 15 pt
    #endif

    var body: some View {
        #if os(macOS)
        // Blyanten ved siden av raden åpner PDF-en for markering (iPhone har den inne i forhåndsvisningen)
        HStack { rad; MarkerDokumentKnapp(dok: dok) }
        #else
        rad
        #endif
    }

    @ViewBuilder private var metaDeler: some View {
        Text(dok.rolleNavn)
        Text(Dato.kort(Dato.les(dok.mottatt)))
        if dok.status == "behandles" || dok.status == "ny" { Text("· Leses av KI") }
        if dok.status == "feilet" { Text("· Kunne ikke leses").foregroundStyle(.orange) }
    }

    private var rad: some View {
        DokumentApner(dok: dok) { henter in
            HStack(spacing: 12) {
                Image(systemName: dok.symbol).foregroundStyle(.tint).frame(width: 28)
                // Lesbar skrift og venstrejustert tekst (Tor 10.12.2026: «for liten og uleselig»;
                // .caption ble 10 pt på Mac, og knappen midtstilte sammendraget).
                VStack(alignment: .leading, spacing: 3) {
                    Text(dok.filnavn).font(.body.weight(.medium))
                    // Får ikke alt plass på én linje (stor skrift), står delene under hverandre – ikke i smale spalter
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) { metaDeler }.fixedSize()
                        VStack(alignment: .leading, spacing: 2) { metaDeler }
                    }
                    .font(DokumentRad.metaSkrift).foregroundStyle(.secondary)
                    if let s = dok.sammendrag {
                        Text(s).font(DokumentRad.sammendragSkrift).foregroundStyle(.secondary).lineLimit(4)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
                if henter { ProgressView() }
            }
        }
        .foregroundStyle(.primary)
    }
}

/// Knapp som åpner originaldokumentet (Kvikkvisning for lagrede filer, ellers e-posten/Drive).
/// Felles for dokumentlistene, «Nytt siden sist» og forslagene (Tor 10.12.2026 – samme åpning overalt).
struct DokumentApner<Innhold: View>: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let dok: Dokument
    let innhold: (Bool) -> Innhold
    @State private var forhand: URL?
    @State private var henter = false

    init(dok: Dokument, @ViewBuilder innhold: @escaping (Bool) -> Innhold) {
        self.dok = dok; self.innhold = innhold
    }
    init(dok: Dokument, @ViewBuilder etikett: @escaping () -> Innhold) {
        self.dok = dok; self.innhold = { _ in etikett() }
    }

    var body: some View {
        Button { apne() } label: { innhold(henter) }
        .quickLookPreview($forhand)
        .accessibilityHint("Åpner originaldokumentet")
    }

    /// Feil vises i banneret øverst med «Prøv igjen» og lagres i app_feil (designgjennomgang 20.12.2026 – før en popup)
    private func apne() {
        guard !henter else { return }
        Task {
            henter = true
            defer { henter = false }
            do {
                if let u = try await store.apne(dok) {
                    if u.isFileURL {
                        #if os(iOS)
                        Markering.vis(u, dok: dok, store: store)   // Apples forhåndsvisning med markeringsverktøyet (20.12.2026)
                        #else
                        forhand = u
                        #endif
                    } else { openURL(u) }
                } else {
                    Feilbanner.shared.vis(tjeneste: "Kunne ikke åpne «\(dok.filnavn)»", feil: nil,
                                          melding: "originalen ble ikke funnet i dokumentlageret.", sted: "DokumentApner") { apne() }
                }
            } catch {
                // Fikk ikke hentet filen: åpne e-posten/Drive i stedet, ellers si fra.
                if let k = dok.kilde.flatMap(URL.init(string:)), k.scheme?.hasPrefix("http") == true { openURL(k) } else {
                    Feilbanner.shared.vis(tjeneste: "Kunne ikke åpne «\(dok.filnavn)» fra dokumentlageret", feil: error, sted: "DokumentApner") { apne() }
                }
            }
        }
    }
}

// MARK: - KI-svar

struct SamtaleBoble: View {
    let s: Samtale
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(s.sporsmal).font(.subheadline.bold())
            if let svar = s.svar { MarkdownTekst(tekst: svar).font(.subheadline) }
        }
        .padding(.vertical, 4)
    }
}

/// Ark for å stille KI et spørsmål om et møte eller en sak, med forslag til vanlige spørsmål.
struct KIArk: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var lukk
    var moteId: String?
    var sakId: String?
    /// Politikk-temaet (TemaView): spørsmålet får linja og kildene med, og samtalene lagres per tema (14.12.2026)
    var tema: String? = nil
    var tittel: String
    var forslag: [String]
    var startSporsmal: String?

    @State private var samtaler: [Samtale] = []
    @State private var tekst = ""
    @State private var venter = false
    @Environment(\.dynamicTypeSize) private var skriftstorrelse
    private var langTittel: LangTittel { LangTittel(tittel: tittel, stor: skriftstorrelse.isAccessibilitySize) }

    var body: some View {
        NavigationStack {
            List {
                if langTittel.erLang { HelTittel(tittel: tittel) }
                if samtaler.isEmpty && !venter {
                    Section("Forslag") {
                        ForEach(forslag, id: \.self) { f in
                            Button(f) { Task { await send(f) } }
                        }
                    }
                }
                ForEach(samtaler) { s in Section { SamtaleBoble(s: s).kiSvarInn() } }
                if venter {
                    Section { KIVenter(tekst: "Claude leser sakspapirene") }
                }
                Section {
                    TextField("Spør om noe", text: $tekst, axis: .vertical)
                        .lineLimit(1...5)
                        .onSubmit { Task { await send(tekst) } }
                    Button("Send", systemImage: "paperplane") { Task { await send(tekst) } }
                        .disabled(tekst.trimmingCharacters(in: .whitespaces).isEmpty || venter)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(langTittel.iLinja("Spør"))
            .innebygdTittel()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Lukk", systemImage: "xmark") { lukk() }
                }
            }
            .sensoryFeedback(.success, trigger: samtaler.count) { g, n in n == g + 1 }   // svaret er klart (gk-mote-1-11)
            .task {
                samtaler = await store.samtaler(moteId: moteId, sakId: sakId, tema: tema)
                if let s = startSporsmal { await send(s) }
            }
        }
        .feilbanner()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .macArk()
    }

    private func send(_ q: String) async {
        let q = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !venter else { return }
        tekst = ""
        venter = true
        defer { venter = false }
        do {
            let svar = try await store.spor(q, moteId: moteId, sakId: sakId, tema: tema)
            withAnimation(.spring(duration: 0.35, bounce: 0.45)) { samtaler.append(svar) }
        }
        catch {
            Feilbanner.shared.vis(tjeneste: "Claude (Spør)", feil: error, sted: "KIArk") { Task { await send(q) } }
            if tekst.isEmpty { tekst = q }   // spørsmålet skal ikke forsvinne når kallet feiler (feiljakt b28-04)
        }
    }
}

// MARK: - Import fra «Del»

struct ImportArk: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var lukk
    let fil: URL
    @State private var valgt: String? = nil
    @State private var sender = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label(fil.lastPathComponent, systemImage: "doc")
                } footer: {
                    Text("Claude leser dokumentet, finner sakene og legger dem inn i møtet. Originalen lagres, så du kan åpne den senere.")
                }
                Section("Hvilket møte?") {
                    Picker("Møte", selection: $valgt) {
                        Text("La Claude finne møtet").tag(String?.none)
                        ForEach(store.kommende + store.tidligere.prefix(10)) { m in
                            Text("\(m.tittel) – \(Dato.kort(m.startDato))").tag(Optional(m.id))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }
            .navigationTitle("Sakspapir")
            .innebygdTittel()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(sender ? "Sender" : "Legg til") {
                        Task {
                            sender = true
                            defer { sender = false }
                            do {
                                try await store.lastOpp(fil: fil, moteId: valgt)
                                lukk()
                                try? await Task.sleep(for: .seconds(20))
                                await store.lastMoter()
                            } catch {
                                Feilbanner.shared.vis(tjeneste: "Opplastingen til dokumentlageret", feil: error, sted: "ImportArk")
                            }
                        }
                    }
                    .disabled(sender)
                }
            }
            .task { if store.moter.isEmpty { await store.lastMoter() } }
        }
        .feilbanner()
        .macArk()
    }
}


/// Lenkene moter://mote/<id> og moter://dokument/<id> (Tor 7.12.2026), brukt av «Åpne i Møter» i Brev.
/// mote: åpner møtet rett. dokument: venter til Claude har lest dokumentet og funnet møtet, og åpner det.
@MainActor @Observable
final class Dokumentlenke {
    static let shared = Dokumentlenke()
    var venter = false

    /// Gir false hvis lenka ikke er en dokumentlenke
    @discardableResult
    func apne(_ url: URL, store: Store) -> Bool {
        guard url.scheme == "moter", url.host == "dokument" || url.host == "mote",
              let id = url.pathComponents.dropFirst().first, !id.isEmpty else { return false }
        NotificationCenter.default.post(name: .visFane, object: "moter")
        // moter://mote/<id>: møtet finnes allerede (f.eks. protokollen er lest inn av innboks-kjøringen)
        if url.host == "mote" {
            Task {
                if store.mote(id) == nil { await store.lastMoter() }
                NotificationCenter.default.post(name: .apneMote, object: id)
            }
            return true
        }
        Task {
            venter = true
            defer { venter = false }
            // Claude bruker vanligvis 20–60 sekunder; gi opp etter 3 minutter
            for _ in 0..<36 {
                if let m = await store.moteFor(dokument: id) {
                    if store.mote(m) == nil { await store.lastMoter() }
                    NotificationCenter.default.post(name: .apneMote, object: m)
                    return
                }
                try? await Task.sleep(for: .seconds(5))
            }
            await store.lastMoter()
        }
        return true
    }
}

extension View {
    /// Liten boble nederst mens Møter venter på at Claude har lest dokumentet fra Brev
    func dokumentlenkeStatus() -> some View {
        overlay(alignment: .bottom) {
            if Dokumentlenke.shared.venter {
                Label("Claude leser dokumentet", systemImage: "sparkles")
                    .font(.subheadline)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 70)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring, value: Dokumentlenke.shared.venter)
    }
}

// MARK: - KI-venting som er gøy (Tors smak 18.12.2026, gk-mote-1-11)

/// Spinnende ring i appens farge og teksten i vanlig farge – ikke en liten grå spinner med grå tekst.
struct KIVenter: View {
    let tekst: String
    var liten = false
    @State private var vinkel = 0.0

    var body: some View {
        HStack(spacing: liten ? 8 : 10) {
            Circle()
                .trim(from: 0.08, to: 0.92)
                .stroke(AngularGradient(colors: [Color.accentColor.opacity(0.15), Color.accentColor], center: .center),
                        style: StrokeStyle(lineWidth: liten ? 2.5 : 3, lineCap: .round))
                .frame(width: liten ? 14 : 18, height: liten ? 14 : 18)
                .rotationEffect(.degrees(vinkel))
                .onAppear { withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { vinkel = 360 } }
            Image(systemName: "sparkles")
                .foregroundStyle(.tint)
                .symbolEffect(.pulse, options: .repeating)
            Text(tekst).foregroundStyle(.primary)
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Svaret fra Claude spretter inn (lite hopp) – brukes på svarboblene. Ingen lyd, ingen konfetti.
    func kiSvarInn() -> some View {
        transition(.asymmetric(insertion: .scale(scale: 0.9, anchor: .bottom).combined(with: .opacity), removal: .opacity))
    }
}
