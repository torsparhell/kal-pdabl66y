import SwiftUI

/// Endre programmet og sakslista underveis: flytte tider, legge til eller ta bort punkter, stryke og legge til saker (Tor 3.12.2026)
/// Hver endring lagres av seg selv – ingen Avbryt/Lagre som kan kaste endrede tider (Tor 12.12.2026).
struct ProgramRedigering: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var lukk
    let moteId: String

    struct Punkt: Identifiable, Hashable {
        let id = UUID()
        var tid: Date
        var tekst: String
        var type: String
        var saker: [String]
    }

    @State private var punkter: [Punkt] = []
    @State private var nyNr = ""
    @State private var nyTittel = ""
    @State private var nyType = "vedtak"
    @State private var hentet = false
    /// Programmet slik det sist ble lagret – bare endringer skrives
    @State private var lagret: [Punkt] = []
    @State private var lagreOppgave: Task<Void, Never>?
    @State private var angreId: UUID?
    @State private var leggerTil = false

    private var saker: [Sak] { store.saker[moteId] ?? [] }
    private static let typer: [(String, String)] = [("sak", "Sak"), ("pause", "Pause"), ("maltid", "Måltid"), ("slutt", "Slutt for dagen")]
    private static let saksTyper: [(String, String)] = [("vedtak", "Vedtak"), ("orientering", "Orientering"), ("diskusjon", "Diskusjon"), ("valg", "Valg"), ("annet", "Annet")]

    private func tidVelger(_ tid: Binding<Date>) -> some View {
        DatePicker("Tid", selection: tid, displayedComponents: [.date, .hourAndMinute]).labelsHidden()
    }

    private func typeVelger(_ type: Binding<String>) -> some View {
        Picker("Type", selection: type) {
            ForEach(Self.typer, id: \.0) { Text($0.1).tag($0.0) }
        }
        .labelsHidden().fixedSize()
    }

    /// Synlig knapp i tillegg til sveip (Tor 11.12.2026: sveip er usynlig)
    private func taBortKnapp(_ id: Punkt.ID) -> some View {
        Button("Ta bort punktet", systemImage: "trash", role: .destructive) { taBort(id) }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Ta bort punktet")
    }

    var body: some View {
        Form {
            Section {
                ForEach($punkter) { $p in
                    VStack(alignment: .leading, spacing: 8) {
                        // Typen går på egen linje når raden ikke får plass («Slutt for dagen», stor skrift)
                        ViewThatFits(in: .horizontal) {
                            HStack {
                                tidVelger($p.tid)
                                typeVelger($p.type)
                                Spacer(minLength: 0)
                                taBortKnapp(p.id)
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    tidVelger($p.tid)
                                    Spacer(minLength: 0)
                                    taBortKnapp(p.id)
                                }
                                typeVelger($p.type)
                            }
                        }
                        TextField("Hva skjer", text: $p.tekst, axis: .vertical)
                            .utenLinjeskift($p.tekst)
                        if p.type == "sak" && !saker.isEmpty {
                            Menu {
                                ForEach(saker) { s in
                                    // Programmet lagrer saksnummeret, og sak-id for saker uten nummer (feiljakt b30-10)
                                    Toggle((s.nr.map { $0 + " " } ?? "") + s.tittel, isOn: Binding(
                                        get: { p.saker.contains { s.erPunktnokkel($0) } },
                                        set: { på in
                                            p.saker.removeAll { s.erPunktnokkel($0) }
                                            if på { p.saker.append(s.punktnokkel) }
                                        }))
                                }
                            } label: {
                                Label(p.saker.isEmpty ? "Velg saker" : "Sak " + p.saker.map { k in saker.first { $0.id == k }.map { $0.nr ?? $0.tittel } ?? k }.joined(separator: ", "),
                                      systemImage: "list.number")
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onDelete { hvor in
                    for id in hvor.map({ punkter[$0].id }) { taBort(id) }
                }
                Button("Legg til punkt", systemImage: "plus.circle") {
                    let siste = punkter.map(\.tid).max() ?? (store.mote(moteId)?.startDato ?? Date())
                    punkter.append(Punkt(tid: siste.addingTimeInterval(30 * 60), tekst: "", type: "sak", saker: []))
                }
            } header: {
                Text("Programmet")
            } footer: {
                Text("Endringene lagres av seg selv. Punktene sorteres etter tid når du lukker.")
            }

            Section("Sakene") {
                ForEach(saker) { s in
                    HStack {
                        Text((s.nr.map { $0 + "  " } ?? "") + s.tittel)
                            .strikethrough(s.status == "trukket")
                            .foregroundStyle(s.status == "trukket" ? .secondary : .primary)
                        Spacer()
                        Button(s.status == "trukket" ? "Ta inn igjen" : "Stryk") {
                            store.oppdaterSak(s, ["status": s.status == "trukket" ? "aktiv" : "trukket"])
                        }
                        .buttonStyle(.borderless)
                        .tint(s.status == "trukket" ? .accentColor : .red)
                    }
                }
            }

            Section("Ny sak") {
                TextField("Nummer (valgfritt)", text: $nyNr)
                TextField("Tittel", text: $nyTittel)
                Picker("Type", selection: $nyType) { ForEach(Self.saksTyper, id: \.0) { Text($0.1).tag($0.0) } }
                Button("Legg til saken", systemImage: "plus") {
                    let nr = nyNr.trimmingCharacters(in: .whitespaces), tittel = nyTittel.trimmingCharacters(in: .whitespaces)
                    leggerTil = true
                    Task {
                        // Feltene tømmes bare når saken er lagret – ellers står teksten igjen (feiljakt b30-08)
                        if await store.nySak(moteId: moteId, nr: nr.isEmpty ? nil : nr, tittel: tittel, type: nyType) {
                            nyNr = ""; nyTittel = ""
                        }   // feilen vises som banner øverst (Store.feil, gk-mote-1-02)
                        leggerTil = false
                    }
                }
                .disabled(nyTittel.trimmingCharacters(in: .whitespaces).isEmpty || leggerTil)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Program og saker")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Ferdig") { lagreNaa(); lukk() }
            }
        }
        .overlay(alignment: .bottom) { AngreBoble() }
        .onAppear {
            guard !hentet else { return }
            punkter = (store.mote(moteId)?.tidsplan ?? []).compactMap { p in
                Dato.les(p.tid).map { Punkt(tid: $0, tekst: p.tekst, type: p.type ?? "sak", saker: p.saker ?? []) }
            }.sorted { $0.tid < $1.tid }
            lagret = punkter
            hentet = true
        }
        .onChange(of: punkter) { _, _ in lagreSnart() }
        .onDisappear {
            lagreNaa()
            if let id = angreId, store.angre?.id == id { store.angre = nil }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 640)
        #endif
    }

    /// Lagrer ett sekund etter siste endring (som notatene), så hvert tastetrykk ikke blir en egen skriving
    private func lagreSnart() {
        lagreOppgave?.cancel()
        lagreOppgave = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            lagreNaa()
        }
    }

    private func lagreNaa() {
        lagreOppgave?.cancel()
        guard hentet, punkter != lagret else { return }
        lagret = punkter
        let plan = punkter.sorted { $0.tid < $1.tid }.map { p in
            Programpunkt(tid: Dato.skriv(p.tid), tekst: p.tekst.isEmpty ? (Self.typer.first { $0.0 == p.type }?.1 ?? "") : p.tekst,
                         type: p.type, saker: p.type == "sak" ? p.saker : nil)
        }
        store.lagreTidsplan(moteId, plan)
    }

    /// Tar bort punktet med en gang og viser Angre i boblen nederst
    private func taBort(_ id: UUID) {
        guard let i = punkter.firstIndex(where: { $0.id == id }) else { return }
        let punkt = punkter[i]
        withAnimation { punkter.removeAll { $0.id == id } }
        let angre = Store.Angre(tekst: "Punktet er tatt bort") {
            withAnimation { punkter.insert(punkt, at: min(i, punkter.count)) }
        }
        angreId = angre.id
        store.angre = angre
    }
}
