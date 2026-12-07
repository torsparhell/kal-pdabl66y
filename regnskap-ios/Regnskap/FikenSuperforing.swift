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

    private var synlige: [Banklinje] {
        m.linjer.filter { visIgnorerte || !$0.ignorert }.sorted { ($0.dato, $0.id) < ($1.dato, $1.id) }
    }
    private var dager: [(dato: String, linjer: [Banklinje])] {
        var rek: [String] = []
        var per: [String: [Banklinje]] = [:]
        for l in synlige {
            if per[l.dato] == nil { rek.append(l.dato) }
            per[l.dato, default: []].append(l)
        }
        return rek.map { ($0, per[$0] ?? []) }
    }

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
                    if dager.isEmpty && !m.laster && m.feil == nil && !m.kontoer.isEmpty {
                        ContentUnavailableView("Alt er ført", systemImage: "checkmark.circle",
                                               description: Text("Ingen banklinjer venter på denne kontoen."))
                            .listRowBackground(Color.clear)
                    }
                    ForEach(dager, id: \.dato) { dag in
                        Section {
                            ForEach(dag.linjer) { l in rad(l) }
                        } header: {
                            Text(langDato(dag.dato)).font(.headline).foregroundStyle(.primary).textCase(nil)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .animation(.spring(duration: 0.3), value: apen)
            .navigationTitle("Superføring")
            .navigationSubtitle(m.laster ? "Henter fra Fiken …" : undertittel)
            .navigationDestination(for: Banklinje.self) { BanklinjeView(linje: $0) }
            .refreshable { await m.last(samleNye: true) }
            .toolbar {
                if web.innlogget == true {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if m.kontoer.count > 1 {
                                Picker("Bankkonto", selection: $m.valgt) {
                                    ForEach(m.kontoer) { k in
                                        Text(k.nye > 0 ? "\(k.navn) (\(k.nye))" : k.navn).tag(Bankkontovalg?.some(k))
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
            }
        }
    }

    private var undertittel: String {
        let n = m.linjer.filter { !$0.ignorert }.count
        return [m.valgt?.navn, "\(n) ikke ført · eldste først"].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Rad

    @ViewBuilder private func rad(_ l: Banklinje) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                apen = apen == l.id ? nil : l.id
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: ikon(l))
                        .foregroundStyle(.secondary)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if antatt(l) {
                                Label("Antatt", systemImage: "questionmark.circle")
                                    .labelStyle(.titleAndIcon)
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Color.yellow.opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
                                    .foregroundStyle(Color.orange)
                            }
                            Text(l.mottaker ?? l.tittel).font(.subheadline.weight(.semibold)).lineLimit(1)
                        }
                        Text(l.tekst.isEmpty ? l.tittel : l.tekst)
                            .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Text(kr(l.belop))
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(l.belop > 0 ? .green : .primary)
                    Image(systemName: apen == l.id ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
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
                    if !k.tekst.isEmpty { Text(k.tekst).font(.footnote).foregroundStyle(.secondary).lineLimit(2) }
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
            Text(t).font(.subheadline.weight(.semibold)).lineLimit(2)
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

    /// Fiken merker mottakeren «Antatt» når den er gjenkjent fra kontonummeret, ikke skrevet i nettbanken
    private func antatt(_ l: Banklinje) -> Bool {
        guard let d = m.detaljer[l.id] else { return false }
        return d["motpartInfo"]["kontaktId"].i != nil && l.mottaker != nil
    }

    private func ikon(_ l: Banklinje) -> String {
        let t = l.linjetype.lowercased()
        if t.contains("kort") || t.contains("varekj") { return "creditcard" }
        if l.tittel.localizedCaseInsensitiveContains("vipps") { return "iphone" }
        return "arrow.left.arrow.right"
    }

    private func langDato(_ s: String) -> String {
        guard let d = dag(s) else { return s }
        return d.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "nb_NO")))
    }
}
