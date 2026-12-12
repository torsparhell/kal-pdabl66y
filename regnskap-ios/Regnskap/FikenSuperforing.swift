import SwiftUI

/// Superføring slik Fiken har den (Tor 7.12.2026: «Ingen av forslagene dine ser ut som Superføring i Fiken»):
/// én liste med de ikke-førte banklinjene, eldste dag først, gruppert per dag. Trykk folder ut Fikens forslag med
/// de samme knappene som i Fiken. Føringen skjer på banklinje-siden appen har fra før (aldri samme side to ganger).
struct FikenSuperforingView: View {
    @State private var sti = NavigationPath()

    var body: some View {
        NavigationStack(path: $sti) {
            Banklinjeliste(tittel: "Regnskap") { sti.append($0) }
                .navigationDestination(for: Banklinje.self) { BanklinjeView(linje: $0) }
        }
    }
}

/// Lista over banklinjer som ikke er ført. Én liste, ett design (Tor 12.12.2026: aldri samme side to ganger):
/// fanen «Regnskap» og «Alle linjer» på forsiden viser begge denne. Den som viser lista eier stien og åpner linja.
struct Banklinjeliste: View {
    let tittel: String
    /// Forsiden viser alltid alle bankkontoene – da gjør «Alle linjer» det også, uten kontovalg
    var alltidAlleKontoer = false
    let aapne: (Banklinje) -> Void

    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @EnvironmentObject var m: SuperforingModell
    @State private var apen: Int?
    @State private var sok = ""
    @State private var visLeggTilAlle = false
    @State private var visIgnorerte = false
    @State private var sender: Set<Int> = []
    @State private var visInnlogging = false
    /// «Alle kontoer» i kontomenyen (Tor 10.12.2026, skisse A): én blandet liste, eldste først, kontoen i grått bak navnet
    @AppStorage("regnskap-alle-kontoer") private var valgtAlleKontoer = false
    private var alleKontoer: Bool { alltidAlleKontoer || valgtAlleKontoer }

    private func passer(_ l: Banklinje) -> Bool {
        sok.isEmpty || "\(l.tittel) \(l.tekst) \(belopTekst(abs(l.belop)))".localizedCaseInsensitiveContains(sok)
    }
    private var synlige: [Banklinje] {
        (alleKontoer ? m.samlet : m.linjer)
            .filter { (visIgnorerte || !$0.ignorert) && passer($0) }.sorted { ($0.dato, $0.id) < ($1.dato, $1.id) }
    }
    /// Linjene «Legg til alle klare» kan ta (alt unntatt kontingent og ignorerte), og hvor mange som er klare nå
    private var kandidater: [Banklinje] {
        (alleKontoer ? m.samlet : m.linjer).filter { !$0.ignorert && !m.erKontingent($0) }
    }
    private var antallKlare: Int { kandidater.filter { m.status($0).erKlar }.count }
    /// Kontovalget i menyen: "alle" eller bankkonto-id-en
    private var kontovalg: Binding<String> {
        Binding(
            get: { valgtAlleKontoer ? "alle" : m.valgt.map { String($0.id) } ?? "" },
            set: { v in
                if v == "alle" { valgtAlleKontoer = true; return }
                valgtAlleKontoer = false
                if let k = m.kontoer.first(where: { String($0.id) == v }) { m.valgt = k }
            })
    }
    private var alleIkkeFort: Int { m.kontoer.compactMap { m.ikkeFort[$0.id] }.reduce(0, +) }
    /// Kort kontonavn i raden: Driftskonto → Drift, Kortkonto → Kort
    private func kortKonto(_ l: Banklinje) -> String? {
        guard alleKontoer, let n = m.konto(for: l)?.navn else { return nil }
        for slutt in ["skonto", "konto"] where n.lowercased().hasSuffix(slutt) && n.count > slutt.count {
            return String(n.dropLast(slutt.count))
        }
        return n
    }
    @ObservedObject private var kort = Kortbruk.delt

    var body: some View {
        List {
            if web.innlogget != true {
                Section {
                    Button { visInnlogging = true } label: {
                        Label("Logg inn på Fiken", systemImage: "person.crop.circle.badge.checkmark")
                    }
                } footer: {
                    Text("Banklinjene hentes fra Fiken med din vanlige Fiken-innlogging.")
                }
            } else {
                if let f = m.feil { Section { Text(f).foregroundStyle(.red) } }
                if synlige.isEmpty && !sok.isEmpty {
                    ContentUnavailableView.search(text: sok)
                        .listRowBackground(Color.clear)
                } else if synlige.isEmpty && !m.laster && m.feil == nil && !m.kontoer.isEmpty {
                    ContentUnavailableView("Alt er ført", systemImage: "checkmark.circle",
                                           description: Text(alleKontoer ? "Ingen banklinjer venter på noen konto." : "Ingen banklinjer venter på denne kontoen."))
                        .listRowBackground(Color.clear)
                }
                // Kompakt (Tor 10.12.2026, skisse B): én linje per banklinje, datoen i raden
                if !synlige.isEmpty {
                    Section { ForEach(synlige) { l in rad(l) } }
                }
            }
        }
        .listeGruppert()
        .environment(\.defaultMinListRowHeight, 34)
        .animation(.spring(duration: 0.3), value: apen)
        .navigationTitle(tittel)
        .navigationSubtitle(m.laster ? "Henter fra Fiken …" : undertittel)
        .searchable(text: $sok, prompt: "Tekst eller beløp")
        .refreshable { await m.last(samleNye: true) }
        .toolbar {
            if web.innlogget == true {
                ToolbarItem(placement: .soyleTopp) {
                    Menu {
                        if m.kontoer.count > 1 && !alltidAlleKontoer {
                            Picker("Bankkonto", selection: kontovalg) {
                                Text(alleIkkeFort > 0 ? "Alle kontoer (\(alleIkkeFort))" : "Alle kontoer").tag("alle")
                                ForEach(m.kontoer) { k in
                                    Text(m.menynavn(k)).tag(String(k.id))
                                }
                            }
                            Divider()
                        }
                        Toggle("Vis ignorerte linjer", isOn: $visIgnorerte)
                    } label: {
                        Label("Bankkonto og filter", systemImage: "line.3.horizontal.decrease.circle")
                    }
                }
                // «Legg til alle klare» fulgte med fra den gamle «Alle linjer»-lista (samme ark som før)
                if antallKlare > 0 {
                    ToolbarItem(placement: .soyleBunn) {
                        Button("Legg til alle klare (\(antallKlare))", systemImage: "checkmark.circle") { visLeggTilAlle = true }
                    }
                }
            }
        }
        .sheet(isPresented: $visInnlogging) { FikenInnlogging { Task { await m.last(samleNye: true) } }.arkStorrelse() }
        .sheet(isPresented: $visLeggTilAlle) { LeggTilAlleView(kandidater: kandidater).arkStorrelse() }
        .task {
            if web.innlogget == nil { await web.sjekk(forny: true) }
            if web.innlogget == true, m.linjer.isEmpty { await m.last(samleNye: true) }
            await kort.hent()
        }
    }

    private var undertittel: String {
        let n = (alleKontoer ? m.samlet : m.linjer).filter { !$0.ignorert }.count
        return [alleKontoer ? "Alle kontoer" : m.valgt?.navn, "\(n) ikke ført · eldste først"].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Rad

    @ViewBuilder private func rad(_ l: Banklinje) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                apen = apen == l.id ? nil : l.id
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(kortDato(l.dato))
                        .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 38, alignment: .leading)
                    let h = hvem(l)
                    (Text(h.butikk).fontWeight(.semibold)
                     + Text(h.person.map { " · \($0)" } ?? "").foregroundStyle(.secondary)
                     + Text(kortKonto(l).map { " · \($0)" } ?? "").foregroundStyle(.secondary))
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true) // Tor 10.12.2026: aldri «…», bryt heller linja
                    Spacer(minLength: 6)
                    Text(kr(l.belop))
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(l.belop > 0 ? .green : .primary)
                        .fixedSize()
                }
                .contentShape(Rectangle())
                .opacity(l.ignorert ? 0.5 : 1)
            }
            .buttonStyle(.plain)
            .accessibilityHint(apen == l.id ? "Folder sammen forslaget" : "Viser Fikens forslag")

            if apen == l.id {
                forslag(l)
                    .padding(.top, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .listRowBackground(apen == l.id ? Color.accentColor.opacity(0.08) : Color(.secondarySystemGroupedBackground))
        .swipeActions(edge: .trailing) {
            Button { ignorer(l) } label: { Label(l.ignorert ? "Vis igjen" : "Ignorer", systemImage: l.ignorert ? "eye" : "eye.slash") }
                .tint(.gray)
        }
        // Tor 12.12.2026: fullt sveip fører ikke lenger i Fiken (kan ikke angres) – sveipet viser knappen, trykket fører
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if case .klar(_, let h) = m.status(l) {
                Button { leggTil(l, h) } label: { Label(h.etikett, systemImage: "checkmark") }
                    .tint(.green)
            }
        }
    }

    // MARK: Utfoldet forslag, som i Fiken

    @ViewBuilder private func forslag(_ l: Banklinje) -> some View {
        let s = m.status(l)
        VStack(alignment: .leading, spacing: 8) {
            switch s {
            case .henter:
                HStack(spacing: 8) { ProgressView(); Text("Henter Fikens forslag …").foregroundStyle(.secondary) }
                    .font(.footnote)
            case .klar(let navn, let h):
                overskrift("Registrert kjøp fra \(navn)")
                if let k = m.kobling(l) {
                    Text([k.hva, k.dato.map { datoTekst($0) }, k.belop.map { kr($0) }].compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary)
                    if !k.tekst.isEmpty { Text(k.tekst).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                    HStack(spacing: 6) {
                        ForEach(k.sjekker.indices, id: \.self) { i in
                            let c = k.sjekker[i]
                            Label(c.tekst, systemImage: c.ok ? "checkmark" : "exclamationmark.triangle")
                                .font(.caption2).foregroundStyle(c.ok ? .green : .orange)
                        }
                    }
                }
                knapper(l, hoved: h.etikett, sender: sender.contains(l.id)) { leggTil(l, h) }
            case .kobleSjekk(let navn, _, let hvorfor):
                overskrift("Kanskje registrert kjøp fra \(navn)")
                forklaring(hvorfor)
                knapper(l, hoved: "Se over") { aapne(l) }
            case .betaling(let navn, _, let hvorfor):
                overskrift("Betaling av kjøp fra \(navn)")
                forklaring(hvorfor)
                knapper(l, hoved: "Registrer betaling") { aapne(l) }
            case .bilag(let d, let hvorfor):
                overskrift(l.belop > 0 ? "Ny innbetaling med bilag" : "Nytt kjøp med bilag fra innboks")
                Label(Bilagsnavn.tittel(d),
                      systemImage: "doc.text")
                    .font(.footnote)
                forklaring(hvorfor)
                knapper(l, hoved: l.belop > 0 ? "Registrer innbetaling" : "Registrer nytt kjøp") { aapne(l) }
            case .trenger:
                overskrift(l.belop > 0 ? "Ny innbetaling" : "Nytt kjøp\(l.mottaker.map { " fra \($0)" } ?? "")")
                forklaring(l.belop > 0
                    ? "Vi fant ingen faktura som passer. Velg bilag og konto når du registrerer."
                    : "Vi fant ikke kvittering i innboksen, men du kan velge eller lete den fram når du registrerer kjøpet.")
                knapper(l, hoved: l.belop > 0 ? "Registrer innbetaling" : "Registrer nytt kjøp") { aapne(l) }
            }
        }
    }

    private func overskrift(_ t: String) -> some View {
        HStack(spacing: 6) {
            Text("Forslag")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Color.purple.opacity(0.15), in: RoundedRectangle(cornerRadius: 5))
                .foregroundStyle(.purple)
            Text(t).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func forklaring(_ t: String) -> some View {
        Text(t).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    /// «Alternativer» og hovedknappen, som i Fiken. Alternativene åpner banklinje-siden (alle valg) eller ignorerer linja.
    private func knapper(_ l: Banklinje, hoved: String, sender: Bool = false, _ handling: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            // Synlig, kort knapp for det som før bare var sveip og menyvalg (Tor 11.12.2026: «sveip er usynlig»).
            // Blir raden for trang, vises bare symbolet – aldri kuttet tekst.
            ViewThatFits(in: .horizontal) {
                ignorerKnapp(l).labelStyle(.titleAndIcon)
                ignorerKnapp(l).labelStyle(.iconOnly)
            }
            Spacer(minLength: 0)
            Menu {
                Button("Åpne linja – alle valg", systemImage: "list.bullet.rectangle") { aapne(l) }
                Button(l.ignorert ? "Vis linja igjen" : "Ignorer linja", systemImage: l.ignorert ? "eye" : "eye.slash") { ignorer(l) }
            } label: {
                Text("Alternativer")
            }
            .buttonStyle(.bordered)
            .fixedSize()
            Button(action: handling) {
                if sender { ProgressView() } else { Text(hoved) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(sender)
            .fixedSize()
        }
        .font(.subheadline)
    }

    private func ignorerKnapp(_ l: Banklinje) -> some View {
        Button { ignorer(l) } label: {
            Label(l.ignorert ? "Vis igjen" : "Ignorer", systemImage: l.ignorert ? "eye" : "eye.slash")
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(l.ignorert ? "Vis linja igjen" : "Ignorer linja")
    }

    // MARK: Handlinger og hjelpere

    /// Ignorerer linja (eller viser den igjen) med angre-boble – samme handling fra knappen, menyen og sveipet
    private func ignorer(_ l: Banklinje) {
        let ja = !l.ignorert
        Task {
            do {
                try await m.ignorer(l, ja)
                apen = nil
                store.vis(.init(tekst: ja ? "«\(l.tittel)» er ignorert" : "«\(l.tittel)» vises igjen") {
                    do { try await m.ignorer(l, !ja) }
                    catch {
                        let tekst = "Fikk ikke angret for «\(l.tittel)»: \(norskFeil(error))"
                        await MainActor.run { store.feil = tekst }
                    }
                })
            } catch { store.feil = "Fikk ikke endret «\(l.tittel)»: \(norskFeil(error))" }
        }
    }

    private func leggTil(_ l: Banklinje, _ h: Klarhandling) {
        guard !sender.contains(l.id) else { return }
        sender.insert(l.id)
        Task {
            defer { sender.remove(l.id) }
            do {
                try await m.utfor(l, h)
                apen = nil
            } catch {
                store.feil = (error as? FikenWeb.Feil)?.uvisst == true
                    ? "«\(l.tittel)»: \(norskFeil(error))"
                    : "Fikk ikke ført «\(l.tittel)» i Fiken. Prøv igjen, eller åpne linja."
            }
        }
    }

    /// Butikken/leverandøren kjøpet er gjort i, og hvem som la ut eller hadde kortet (Tor 10.12.2026)
    private func hvem(_ l: Banklinje) -> (butikk: String, person: String?) {
        let t = l.tekst.trimmingCharacters(in: .whitespaces)
        let tt = t.uppercased()
        var butikk = l.mottaker.flatMap { $0.isEmpty ? nil : $0 } ?? l.tittel
        if butikk.hasPrefix("Overføring: ") { butikk = String(butikk.dropFirst(12)) }
        var person: String?
        if tt.hasPrefix("VISA VARE") || tt.hasPrefix("VARER ") || l.linjetype.lowercased().contains("kort") {
            // Butikken slik den står på kortet: «POWER Storo», «KIWI 364 BYPORT …» (Butikk.fraKorttekst, delt med kvitteringene)
            if let b = Butikk.fraKorttekst(t) { butikk = b.navn }
            if let k = Kortbruk.kort(i: t), let n = kort.eier(k, dato: l.dato), !n.hasPrefix("Tor ") {
                person = n.split(separator: " ").first.map(String.init)
            }
        } else if let r = t.range(of: "Til: ") {
            let til = t[r.upperBound...].trimmingCharacters(in: .whitespaces)
            if !til.isEmpty, til.lowercased() != butikk.lowercased(), til.first?.isLetter == true {
                person = til.split(separator: " ").first.map(String.init)
            }
        }
        return (butikk, person)
    }

    private func kortDato(_ s: String) -> String {
        guard let d = dag(s) else { return s }
        return (Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year) ? Self.kortIAar : Self.kortMedAar).string(from: d)
    }
    private static let kortIAar: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "dd.MM"; return f }()
    private static let kortMedAar: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "dd.MM.yy"; return f }()

}
