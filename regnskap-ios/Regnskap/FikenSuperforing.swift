import SwiftUI

/// Superføring slik Fiken har den (Tor 7.12.2026: «Ingen av forslagene dine ser ut som Superføring i Fiken»):
/// én liste med de ikke-førte banklinjene, eldste dag først, gruppert per dag. Trykk folder ut Fikens forslag med
/// de samme knappene som i Fiken. Føringen skjer på banklinje-siden appen har fra før (aldri samme side to ganger).
struct FikenSuperforingView: View {
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @EnvironmentObject var m: SuperforingModell
    @State private var sti = NavigationPath()
    @State private var apen: Int?
    @State private var visIgnorerte = false
    @State private var sender: Set<Int> = []
    @State private var visInnlogging = false
    /// «Alle kontoer» i kontomenyen (Tor 10.12.2026, skisse A): én blandet liste, eldste først, kontoen i grått bak navnet
    @AppStorage("regnskap-alle-kontoer") private var alleKontoer = false

    private var synlige: [Banklinje] {
        (alleKontoer ? m.samlet : m.linjer)
            .filter { visIgnorerte || !$0.ignorert }.sorted { ($0.dato, $0.id) < ($1.dato, $1.id) }
    }
    /// Kontovalget i menyen: "alle" eller bankkonto-id-en
    private var kontovalg: Binding<String> {
        Binding(
            get: { alleKontoer ? "alle" : m.valgt.map { String($0.id) } ?? "" },
            set: { v in
                if v == "alle" { alleKontoer = true; return }
                alleKontoer = false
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
        NavigationStack(path: $sti) {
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
                    if synlige.isEmpty && !m.laster && m.feil == nil && !m.kontoer.isEmpty {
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
            .listStyle(.insetGrouped)
            .environment(\.defaultMinListRowHeight, 34)
            .animation(.spring(duration: 0.3), value: apen)
            .navigationTitle("Regnskap")
            .navigationSubtitle(m.laster ? "Henter fra Fiken …" : undertittel)
            .navigationDestination(for: Banklinje.self) { BanklinjeView(linje: $0) }
            .refreshable { await m.last(samleNye: true) }
            .toolbar {
                if web.innlogget == true {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if m.kontoer.count > 1 {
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
                }
            }
            .sheet(isPresented: $visInnlogging) { FikenInnlogging { Task { await m.last(samleNye: true) } } }
            .task {
                if web.innlogget == nil { await web.sjekk(forny: true) }
                if web.innlogget == true, m.linjer.isEmpty { await m.last(samleNye: true) }
                await kort.hent()
            }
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
            Button {
                Task {
                    do { try await m.ignorer(l, !l.ignorert) }
                    catch { store.melding = "Fikk ikke endret «\(l.tittel)»: \(norskFeil(error))" }
                }
            } label: { Label(l.ignorert ? "Vis igjen" : "Ignorer", systemImage: l.ignorert ? "eye" : "eye.slash") }
                .tint(.gray)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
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
                knapper(l, hoved: "Se over") { sti.append(l) }
            case .betaling(let navn, _, let hvorfor):
                overskrift("Betaling av kjøp fra \(navn)")
                forklaring(hvorfor)
                knapper(l, hoved: "Registrer betaling") { sti.append(l) }
            case .bilag(let d, let hvorfor):
                overskrift(l.belop > 0 ? "Ny innbetaling med bilag" : "Nytt kjøp med bilag fra innboks")
                Label(d["beskrivelse"].s.flatMap { $0.isEmpty ? nil : $0 } ?? d["navn"].s ?? "Bilag",
                      systemImage: "doc.text")
                    .font(.footnote)
                forklaring(hvorfor)
                knapper(l, hoved: l.belop > 0 ? "Registrer innbetaling" : "Registrer nytt kjøp") { sti.append(l) }
            case .trenger:
                overskrift(l.belop > 0 ? "Ny innbetaling" : "Nytt kjøp\(l.mottaker.map { " fra \($0)" } ?? "")")
                forklaring(l.belop > 0
                    ? "Vi fant ingen faktura som passer. Velg bilag og konto når du registrerer."
                    : "Vi fant ikke kvittering i innboksen, men du kan velge eller lete den fram når du registrerer kjøpet.")
                knapper(l, hoved: l.belop > 0 ? "Registrer innbetaling" : "Registrer nytt kjøp") { sti.append(l) }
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
            Spacer()
            Menu {
                Button("Åpne linja – alle valg", systemImage: "list.bullet.rectangle") { sti.append(l) }
                Button(l.ignorert ? "Vis linja igjen" : "Ignorer linja", systemImage: l.ignorert ? "eye" : "eye.slash") {
                    Task {
                        do { try await m.ignorer(l, !l.ignorert); apen = nil }
                        catch { store.melding = "Fikk ikke endret «\(l.tittel)»: \(norskFeil(error))" }
                    }
                }
            } label: {
                Text("Alternativer")
            }
            .buttonStyle(.bordered)
            Button(action: handling) {
                if sender { ProgressView() } else { Text(hoved) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(sender)
        }
        .font(.subheadline)
    }

    // MARK: Handlinger og hjelpere

    private func leggTil(_ l: Banklinje, _ h: Klarhandling) {
        guard !sender.contains(l.id) else { return }
        sender.insert(l.id)
        Task {
            defer { sender.remove(l.id) }
            do {
                try await m.utfor(l, h)
                apen = nil
            } catch {
                store.melding = (error as? FikenWeb.Feil)?.uvisst == true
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
            // Butikken slik den står på kortet: «POWER Storo», «KIWI 364 BYPORT …»
            var b = t
            if let r = b.range(of: #"NOK [\d.,]+ "#, options: .regularExpression) { b = String(b[r.upperBound...]) }
            else if let r = b.range(of: #"^VARER \d{2}\.\d{2} "#, options: .regularExpression) { b = String(b[r.upperBound...]) }
            if let r = b.range(of: " Kurs:") { b = String(b[..<r.lowerBound]) }
            if let r = b.range(of: "*") , b.distance(from: b.startIndex, to: r.lowerBound) <= 4 { b = String(b[r.upperBound...]) }
            b = kortButikk(b.trimmingCharacters(in: .whitespaces))
            if !b.isEmpty, b != t { butikk = pen(b) }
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

    /// «KIWI 364 BYPORT» → «Kiwi 364 Byport» (bankens store bokstaver)
    /// Kortteksten fra banken er kuttet og full av butikknummer og adresse («KIWI 364 BYPORT JERNB»,
    /// «REMA TORGGATA TORGG», «CLAS OHL 2820 TORGGA»). Tor 10.12.2026: ingen «…» – vis bare navnet.
    /// Kutter ved første ord med siffer og ved et ord som gjentar (eller er en avkuttet kopi av) et tidligere.
    private func kortButikk(_ s: String) -> String {
        let ord = s.split(separator: " ").map(String.init)
        var ut: [String] = []
        for w in ord {
            let lw = w.lowercased()
            if !ut.isEmpty, w.contains(where: \.isNumber) { break }
            if ut.count >= 2, ut.contains(where: { $0.lowercased().hasPrefix(lw) || lw.hasPrefix($0.lowercased()) }) {
                break   // «Rema Torggata Torgg» → «Rema Torggata»
            }
            ut.append(w)
        }
        return ut.isEmpty ? s : ut.joined(separator: " ")
    }

    private func pen(_ s: String) -> String {
        s.split(separator: " ").map { w -> String in
            w == w.uppercased() && w.count > 2 ? String(w.prefix(1)) + w.dropFirst().lowercased() : String(w)
        }.joined(separator: " ")
    }

    private func kortDato(_ s: String) -> String {
        guard let d = dag(s) else { return s }
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year) ? "dd.MM" : "dd.MM.yy"
        return f.string(from: d)
    }

}
