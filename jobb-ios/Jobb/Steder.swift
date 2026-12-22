import SwiftUI
import Security

/// Koder og telefonnumre per sted (dørkoder, toalettkoder, nøkkelskap, skifter, porter …).
/// Lagres bare i nøkkelringen på telefonen – aldri i koden (repoet er offentlig).
/// Dagsverk viser dem ved oppgavene som går til eller fra stedet.
struct StedFelt: Codable, Identifiable, Hashable {
    var id = UUID()
    var navn: String
    var type: String      // "kode" eller "tlf"
    var verdi: String = ""
}

struct Sted: Codable, Identifiable, Hashable {
    var id = UUID()
    var navn: String
    var felt: [StedFelt]
}

enum StedLager {
    private static let service = "no.sparhell.jobb.steder"

    /// Stedene Tor nevnte 30.11.2026, med tomme felt han fyller ut selv.
    static let mal: [Sted] = [
        Sted(navn: "Ål", felt: [StedFelt(navn: "Dørkode", type: "kode")]),
        Sted(navn: "Kongsvinger", felt: [StedFelt(navn: "Toalettkode", type: "kode")]),
        Sted(navn: "Sørli", felt: [StedFelt(navn: "Toalettkode", type: "kode")]),
        Sted(navn: "Hove", felt: [StedFelt(navn: "Toalettkode", type: "kode")]),
        Sted(navn: "Kristiansand", felt: [
            StedFelt(navn: "Ekspedisjonsbygget", type: "kode"),
            StedFelt(navn: "Nøkkelskap", type: "kode"),
            StedFelt(navn: "Skifteren", type: "tlf"),
            StedFelt(navn: "Ekspedisjonsbygget", type: "tlf"),
            StedFelt(navn: "Indre port", type: "tlf"),
            StedFelt(navn: "Ytre port", type: "tlf"),
            StedFelt(navn: "TXP Kristiansand", type: "tlf"),
        ]),
    ]

    /// «Slett alt på denne telefonen»: dørkoder og telefonnumre skal også bort
    static func slett() {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
    }

    static func load() -> [Sted] {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        // Kan ikke nøkkelringen leses akkurat nå (f.eks. før første opplåsing), skal ingenting lagres –
        // ellers ville malen med tomme felt skrevet over kodene du har lagt inn (feiljakt 9.12.2026)
        guard status == errSecSuccess || status == errSecItemNotFound else { return mal }
        guard status == errSecSuccess, let d = out as? Data else { return medNye(mal) }
        // Lest, men ikke forstått: vis malen uten å lagre den over kodene som ligger der (gjennomgang 12.12.2026)
        guard let list = try? JSONDecoder().decode([Sted].self, from: d) else { return mal }
        return medNye(list)
    }

    /// Felt som er kommet til etter at lista ble fylt ut. Legges til én gang, tomme – selve koden
    /// skriver du inn selv (repoet er offentlig). Sletter du feltet, kommer det ikke tilbake.
    private static let nye: [(id: String, sted: String, felt: String, type: String)] = [
        ("alnabru-utstyrscontainer", "Alnabru", "Utstyrscontainer gruppe 5", "kode"),
    ]

    private static func medNye(_ list: [Sted]) -> [Sted] {
        let key = "steder.lagtTil"
        var gjort = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        var out = list
        var endret = false
        for n in nye where !gjort.contains(n.id) {
            gjort.insert(n.id)
            let felt = StedFelt(navn: n.felt, type: n.type)
            if let i = out.firstIndex(where: { $0.navn.caseInsensitiveCompare(n.sted) == .orderedSame }) {
                if !out[i].felt.contains(where: { $0.navn.caseInsensitiveCompare(n.felt) == .orderedSame }) { out[i].felt.append(felt); endret = true }
            } else { out.append(Sted(navn: n.sted, felt: [felt])); endret = true }
        }
        if endret { save(out) }
        UserDefaults.standard.set(Array(gjort), forKey: key)
        return out
    }

    static func save(_ list: [Sted]) {
        guard let d = try? JSONEncoder().encode(list) else { return }
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        let attrs: [String: Any] = [kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]  // bare denne telefonen, som alt annet (21.12.2026)
        if SecItemUpdate(base as CFDictionary, attrs as CFDictionary) == errSecItemNotFound {
            SecItemAdd(base.merging(attrs) { $1 } as CFDictionary, nil)
        }
    }
}

/// Ark for å legge inn og endre koder og telefonnumre. `fokus`: stedet som skal vises først.
struct StederSheet: View {
    @ObservedObject var store: WebStore
    var fokus: String?
    @Environment(\.dismiss) private var dismiss
    @State private var nyttSted = false
    @State private var nyttStedNavn = ""
    @State private var nyttFelt: (sted: UUID, type: String)?
    @State private var nyttFeltNavn = ""
    /// Sletting kan angres i boblen nederst i 6 sekunder (som i Mail). Kodene finnes bare i nøkkelringen.
    @State private var angre: (id: UUID, tekst: String, foer: [Sted])?
    @State private var angreVent: Task<Void, Never>?

    private func slett(_ tekst: String, _ endring: () -> Void) {
        let foer = store.steder
        endring()
        let id = UUID()
        angre = (id, tekst, foer)
        angreVent?.cancel()
        angreVent = Task { @MainActor in
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled, angre?.id == id { angre = nil }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach($store.steder) { $sted in
                        Section {
                            ForEach($sted.felt) { $f in
                                HStack {
                                    Label(f.navn, systemImage: f.type == "tlf" ? "phone" : "key")
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    TextField(f.type == "tlf" ? "Nummer" : "Kode", text: $f.verdi)
                                        .multilineTextAlignment(.trailing)
                                        .keyboardType(f.type == "tlf" ? .phonePad : .numbersAndPunctuation)
                                        .font(.body.monospacedDigit())
                                        .frame(maxWidth: 160)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        let fid = f.id, sid = sted.id
                                        slett("\(f.navn) slettet") {
                                            if let i = store.steder.firstIndex(where: { $0.id == sid }) { store.steder[i].felt.removeAll { $0.id == fid } }
                                        }
                                    } label: { Label("Slett", systemImage: "trash") }
                                }
                            }
                            Menu {
                                Button { nyttFelt = (sted.id, "kode") } label: { Label("Kode", systemImage: "key") }
                                Button { nyttFelt = (sted.id, "tlf") } label: { Label("Telefonnummer", systemImage: "phone") }
                            } label: { Label("Legg til", systemImage: "plus.circle") }
                        } header: {
                            // Synlig slett-knapp i overskriften – sveip og langt trykk kommer i tillegg (kodegjennomgang 21.12.2026)
                            HStack {
                                Text(sted.navn)
                                Spacer()
                                Menu {
                                    ForEach(sted.felt) { f in
                                        Button(role: .destructive) {
                                            let fid = f.id, sid = sted.id
                                            slett("\(f.navn) slettet") {
                                                if let i = store.steder.firstIndex(where: { $0.id == sid }) { store.steder[i].felt.removeAll { $0.id == fid } }
                                            }
                                        } label: { Label("Slett \(f.navn)", systemImage: f.type == "tlf" ? "phone" : "key") }
                                    }
                                    if !sted.felt.isEmpty { Divider() }
                                    Button(role: .destructive) {
                                        let sid = sted.id
                                        slett("\(sted.navn) slettet") { store.steder.removeAll { $0.id == sid } }
                                    } label: { Label("Slett hele \(sted.navn)", systemImage: "trash") }
                                } label: {
                                    Image(systemName: "trash").font(.footnote)
                                }
                                .accessibilityLabel("Slett i \(sted.navn)")
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    let sid = sted.id
                                    slett("\(sted.navn) slettet") { store.steder.removeAll { $0.id == sid } }
                                } label: { Label("Slett \(sted.navn)", systemImage: "trash") }
                            }
                        }
                        .id(sted.navn)
                    }
                }
                .listStyle(.insetGrouped)
                .onAppear { if let fokus { proxy.scrollTo(fokus, anchor: .top) } }
            }
            .overlay(alignment: .bottom) {
                if let a = angre {
                    AngreBoble(angre: {
                        angreVent?.cancel()
                        store.steder = a.foer
                        angre = nil
                    }) { Text(a.tekst) }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: angre?.id)
            .navigationTitle("Koder og telefonnumre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { nyttSted = true } label: { Label("Nytt sted", systemImage: "plus") } }
                ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } }
            }
            .alert("Nytt sted", isPresented: $nyttSted) {
                TextField("Stasjon, f.eks. Hamar", text: $nyttStedNavn)
                Button("Legg til stedet") {
                    let n = nyttStedNavn.trimmingCharacters(in: .whitespaces)
                    if !n.isEmpty { store.steder.append(Sted(navn: n, felt: [])) }
                    nyttStedNavn = ""
                }
                Button("Avbryt", role: .cancel) { nyttStedNavn = "" }
            }
            .alert(nyttFelt?.type == "tlf" ? "Nytt telefonnummer" : "Ny kode",
                   isPresented: Binding(get: { nyttFelt != nil }, set: { if !$0 { nyttFelt = nil } })) {
                TextField("Hva gjelder det, f.eks. Toalett", text: $nyttFeltNavn)
                Button(nyttFelt?.type == "tlf" ? "Legg til nummeret" : "Legg til koden") {
                    if let nf = nyttFelt, let i = store.steder.firstIndex(where: { $0.id == nf.sted }) {
                        let n = nyttFeltNavn.trimmingCharacters(in: .whitespaces)
                        store.steder[i].felt.append(StedFelt(navn: n.isEmpty ? (nf.type == "tlf" ? "Telefon" : "Kode") : n, type: nf.type))
                    }
                    nyttFeltNavn = ""; nyttFelt = nil
                }
                Button("Avbryt", role: .cancel) { nyttFeltNavn = ""; nyttFelt = nil }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onDisappear { store.saveSteder() }
        // Lagre underveis, så koder ikke går tapt om appen stenges mens arket er åpent (gjennomgang 12.12.2026).
        // Et halvt sekund etter siste tastetrykk, ikke per tegn: hver lagring koder hele lista og skriver til
        // nøkkelringen på hovedtråden (feiljakt 22.12.2026). Legges appen bort eller låses telefonen, lagres det straks.
        .task(id: store.steder) {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { StedLager.save(store.steder) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            StedLager.save(store.steder)
        }
    }
}
