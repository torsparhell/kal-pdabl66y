import SwiftUI

// MARK: Felles bilagsvisning (Tor 13.12.2026, skissen «Bilagsraden – lik på alle stedene» godkjent med «bygg»)
//
// Tor: «det er jo sikkert fem-seks forskjellige steder i appen at jeg trenger å se disse bilagene … gjør det om til en
// felles kode som henter utseende og funksjon fra et felles sted så jeg slipper at denne visningen varierer fra side til side».
//
// - `BilagRad`: kalenderbrikk med datoen som brukes mot banken (kjøpt / faktura) · logisk navn · type og hvem det kom fra ·
//   status-merke · beløpet stort til høyre (brytes aldri). Brukes overalt der et bilag står i en liste.
// - `BilagHode`: øverst på siden som åpnes ved trykk: navnet (trykk = endre), datoene som brikker (trykk = rett datoen),
//   «Hva Claude fant» og «Kom inn». Det Tor retter, lagres på serveren og vinner over appen og KI-sjekken.
// - `BilagInfoLager`: henter regnskap_bilag_info() (server, se regnskap-ios/supabase/sql/bilag_info.sql) én gang per
//   oppdatering. Samme svar på alle stedene – ingenting regnes ut per skjerm.
//
// Lag aldri en ny bilagsrad. Mangler en skjerm noe, utvid disse.

/// Det serveren vet om et åpent bilag (regnskap_bilag_info)
struct BilagInfo: Codable, Hashable {
    var nokkel: String
    var dato: String?
    var type: String?
    var dato_rettet: Bool?
    var forfall: String?
    var kom_inn: String?
    var belop: Double?
    var belop_sjekket: Bool?
    var betalt: String?
    var status: String?
    var status_art: String?
}

@MainActor
final class BilagInfoLager: ObservableObject {
    static let delt = BilagInfoLager()
    @Published private(set) var info: [String: BilagInfo] = [:]
    /// Navnene Tor selv har gitt (regnskap_vedlegg_navn kilde 'tor' + KI-navnene), nøkkel som info
    @Published private(set) var navn: [String: String] = [:]
    private var henter = false

    func hent() async {
        guard !henter else { return }
        henter = true
        defer { henter = false }
        if let d = try? await API.rpc("regnskap_bilag_info"),
           let liste = try? JSONDecoder().decode([BilagInfo].self, from: d) {
            info = Dictionary(liste.map { ($0.nokkel, $0) }, uniquingKeysWith: { a, _ in a })
        }
        if let d = try? await API.rpc("regnskap_bilag_navn_alle"),
           let n = try? JSONDecoder().decode([String: String].self, from: d) {
            navn = n
        }
        await flyttLokaleNavn()
    }

    /// Navn Tor ga før 13.12.2026 lå bare på telefonen (bilagsnavn-v1). Flyttes til serveren én gang.
    private func flyttLokaleNavn() async {
        let flagg = "bilagsnavn-flyttet-v1"
        guard !UserDefaults.standard.bool(forKey: flagg) else { return }
        for (id, n) in Bilag.lokaleNavn {
            _ = try? await API.rpc("regnskap_bilag_navn_sett", ["p_nokkel": "innboks:\(id)", "p_navn": n])
        }
        UserDefaults.standard.set(true, forKey: flagg)
    }

    /// Bilagets dato slik serveren sier (og som Tor kan rette) – én dato for hele appen (13.12.2026: datoen ble lest
    /// ut av bilagsteksten seks steder på telefonen, med ulikt svar). nil = serveren kjenner ikke bilaget.
    func dato(_ nokkel: String) -> Date? { dag(info[nokkel]?.dato) }
    /// Alle datoene som tekst, for bakgrunnsjobber som ikke kan lese lageret selv
    var datoTabell: [String: String] { info.compactMapValues(\.dato) }

    func settNavn(_ nokkel: String, _ nytt: String) async throws {
        let t = nytt.trimmingCharacters(in: .whitespacesAndNewlines)
        navn[nokkel] = t.isEmpty ? nil : t
        _ = try await API.rpc("regnskap_bilag_navn_sett", ["p_nokkel": nokkel, "p_navn": t])
        if nokkel.hasPrefix("innboks:"), let id = Int(nokkel.dropFirst(8)) {
            // Det gamle lokale navnet skal ikke skygge for det nye
            var alle = Bilag.lokaleNavn
            alle[String(id)] = nil
            UserDefaults.standard.set(alle, forKey: Bilag.lokaleNavnNokkel)
        }
    }

    /// nil dato = tilbake til datoen appen fant i bilaget
    func settDato(_ nokkel: String, _ dato: Date?, type: String?) async throws {
        var body: [String: Any] = ["p_nokkel": nokkel]
        body["p_dato"] = dato.map { isoTekst($0) } ?? NSNull()
        body["p_type"] = type ?? NSNull()
        _ = try await API.rpc("regnskap_bilag_dato_sett", body)
        await hent()
    }
}

/// Alt en bilagsrad og et bilagshode viser – laget likt fra Fiken-innboksen, e-postvedlegg og Fikens bilagssøk
struct BilagVis: Identifiable, Hashable {
    let nokkel: String
    let tittel: String
    /// «Kvittering · Odin på e-post»
    let fra: String
    let info: BilagInfo?
    /// Beløpet når serveren ikke har det (f.eks. fra Fikens søk eller Tors grønne ramme)
    var reserveBelop: Double? = nil
    /// Dato når serveren ikke har bilaget (Fikens søk)
    var reserveDato: String? = nil
    /// Claudes korte forklaring og linjene om hvor og når det kom inn (bare i hodet)
    var forklaring: String? = nil
    var komInn: [String] = []
    var id: String { nokkel }

    var belop: Double? { info?.belop ?? reserveBelop }
    var dato: Date? { dag(info?.dato ?? reserveDato) }
    /// Hva datoen på raden er: «kjøpt», «faktura» – eller «forfall» for en ubetalt regning
    var datoType: String {
        if info?.status == "Ikke betalt ennå", info?.forfall != nil { return "forfall" }
        return info?.type ?? "kjøpt"
    }
    var radDato: Date? { datoType == "forfall" ? dag(info?.forfall) : dato }
    var erFaktura: Bool { info?.type == "faktura" }

    @MainActor
    static func fra(_ b: Bilag, lager: BilagInfoLager = .delt) -> BilagVis {
        let n = "innboks:\(b.document_id)"
        let info = lager.info[n]
        let tittel = lager.navn[n] ?? Bilagsnavn.tittel(b)
        return BilagVis(nokkel: n, tittel: tittel, fra: fraTekst(info, b.kilde_info), info: info,
                        reserveBelop: b.belop, reserveDato: b.opprettet,
                        forklaring: b.forklaring, komInn: b.kilde_info?.linjer ?? [])
    }

    @MainActor
    static func fra(epost e: Epost, vedlegg v: EpostVedlegg, lager: BilagInfoLager = .delt) -> BilagVis {
        let n = "epost:\(v.id)"
        let info = lager.info[n]
        let tittel = lager.navn[n] ?? VedleggNavn.lesbart(v.filnavn ?? "Vedlegg", pent: nil, leverandor: nil, dato: nil)
        let type = (info?.type == "faktura") ? "Faktura" : "Vedlegg"
        return BilagVis(nokkel: n, tittel: tittel, fra: "\(type) · \(fornavn(e.avsender)) på e-post", info: info,
                        reserveDato: e.dato, forklaring: nil,
                        komInn: ["E-post fra \(e.avsender) \(datoTekst(e.dato))" + (e.emne.map { " – «\($0)»" } ?? "")])
    }

    /// Fikens bilagssøk (banklinja: valgt bilag og «Andre bilag»)
    @MainActor
    static func fra(_ d: J, lager: BilagInfoLager = .delt) -> BilagVis {
        let id = d["id"].i ?? 0
        let n = "innboks:\(id)"
        let info = lager.info[n]
        let g = d["gjettetInfo"]
        let type = d["faktura"].b || info?.type == "faktura" ? "Faktura" : "Kvittering"
        return BilagVis(nokkel: n, tittel: lager.navn[n] ?? Bilagsnavn.tittel(d), fra: type, info: info,
                        reserveBelop: g["belop"].d, reserveDato: g["dato"].s ?? d["opprettet"].s)
    }

    private static func fornavn(_ s: String) -> String {
        s.split(separator: " ").first.map(String.init) ?? s
    }

    private static func fraTekst(_ info: BilagInfo?, _ k: InnboksKilde?) -> String {
        let type = info?.type == "faktura" ? "Faktura" : "Kvittering"
        guard let k else { return type }
        // Den som opprinnelig sendte, ikke den som videresendte til Fiken
        if let e = k.epost, let fra = e.fra_navn ?? e.fra { return "\(type) · \(fornavn(fra)) på e-post" }
        switch k.hvordan {
        case "EPOST": return "\(type) · \(fornavn(k.fra_navn ?? k.fra_epost ?? "ukjent")) på e-post"
        case "APP": return "\(type) · Fiken-appen"
        case "WEB": return "\(type) · lastet opp i Fiken"
        case "API": return "\(type) · lagt inn av Claude"
        default: return type
        }
    }
}

// MARK: Raden

/// Ett bilag i en liste – lik på alle stedene. `tillegg` er stedets egne knapper (···, «Til Fiken», bevis o.l.).
struct BilagRad<Tillegg: View>: View {
    let b: BilagVis
    var valgt = false
    @ViewBuilder var tillegg: () -> Tillegg

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let d = b.radDato {
                KalenderBrikk(dato: d, type: b.datoType, farge: brikkFarge)
            } else {
                IngenDatoBrikk()
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(b.tittel).font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(b.fra).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let s = b.info?.status, !s.isEmpty {
                    BilagMerke(tekst: s, art: b.info?.status_art)
                }
                tillegg()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 4) {
                Text(b.belop.map { kr($0) } ?? "Beløp?")
                    .font(.headline).monospacedDigit().fixedSize()
                    .foregroundStyle(b.belop == nil ? .secondary : .primary)
                if valgt {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint).accessibilityLabel("Valgt")
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var brikkFarge: Color {
        switch b.datoType {
        case "forfall": .blue
        case "faktura": .indigo
        default: .orange
        }
    }
}

extension BilagRad where Tillegg == EmptyView {
    init(b: BilagVis, valgt: Bool = false) {
        self.b = b
        self.valgt = valgt
        self.tillegg = { EmptyView() }
    }
}

/// Brikke når appen ikke finner noen dato – samme størrelse, så radene står likt
struct IngenDatoBrikk: View {
    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "calendar.badge.exclamationmark").font(.title3).foregroundStyle(.secondary)
            Text("dato?").font(.caption2).foregroundStyle(.secondary)
        }
        .frame(width: 50, height: 52)
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.secondary.opacity(0.35), lineWidth: 0.5))
        .accessibilityLabel("Ingen dato funnet")
    }
}

/// Status på raden: grønt = ferdig, grått = venter, oransje = Tor bør se på det. Aldri rødt (Tor 12.12.2026).
struct BilagMerke: View {
    let tekst: String
    let art: String?
    var body: some View {
        Text(tekst)
            .font(.caption.weight(.medium))
            .foregroundStyle(farge)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(farge.opacity(0.14), in: Capsule())
            .fixedSize(horizontal: false, vertical: true)
    }
    private var farge: Color {
        switch art {
        case "ok": .green
        case "sjekk": .orange
        default: .secondary
        }
    }
}

// MARK: Hodet

/// Øverst på siden et bilag åpnes på (kjøpssiden, banklinja): navnet, datoene, hva Claude fant og hvor det kom fra.
/// Navn og dato rettes med et trykk og lagres på serveren (gjelder alle enheter og KI-sjekken).
struct BilagHode: View {
    let b: BilagVis
    /// Kjøpssiden vil ha den nye datoen i sitt eget Dato-felt også
    var datoEndret: ((Date) -> Void)? = nil
    @ObservedObject private var lager = BilagInfoLager.delt
    @EnvironmentObject private var store: Store
    @State private var nyttNavn = ""
    @State private var endrerNavn = false
    @State private var endrerDato = false

    var body: some View {
        Section {
            Button {
                nyttNavn = tittel
                endrerNavn = true
            } label: {
                HStack(alignment: .firstTextBaseline) {
                    Text(tittel).font(.title3.weight(.semibold)).foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Image(systemName: "pencil").font(.footnote).foregroundStyle(.tint)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Endre navnet")

            VStack(alignment: .leading, spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button { endrerDato = true } label: {
                            Group {
                                if let d = b.dato {
                                    KalenderBrikk(dato: d, type: b.info?.type ?? "kjøpt", farge: .orange)
                                } else {
                                    IngenDatoBrikk()
                                }
                            }
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.orange, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Rett datoen")
                        if let f = dag(b.info?.forfall) { KalenderBrikk(dato: f, type: "forfall", farge: .blue) }
                        if let k = dag(b.info?.kom_inn) { KalenderBrikk(dato: k, type: "kom inn", farge: .gray) }
                        if let p = dag(b.info?.betalt) { KalenderBrikk(dato: p, type: "betalt", farge: .green) }
                    }
                    .padding(.vertical, 1)
                }
                Text(b.info?.dato_rettet == true
                     ? "Du har rettet datoen. Den i oransje ramme brukes mot banken."
                     : "Datoen i oransje ramme brukes mot banken – trykk for å rette den.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let f = b.forklaring, !f.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hva Claude fant").font(.caption).foregroundStyle(.secondary)
                    Text(f.hasPrefix("Fra Claude: ") ? String(f.dropFirst(12)) : f)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !b.komInn.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Kom inn").font(.caption).foregroundStyle(.secondary)
                    ForEach(b.komInn, id: \.self) { l in
                        Text(l).font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .alert("Endre navn", isPresented: $endrerNavn) {
            TextField("Navn", text: $nyttNavn)
            Button("Lagre navnet") { lagreNavn(nyttNavn) }
            if lager.navn[b.nokkel] != nil {
                Button("Bruk navnet appen fant") { lagreNavn("") }
            }
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text("Navnet gjelder i Regnskap på alle enhetene dine.")
        }
        .sheet(isPresented: $endrerDato) {
            BilagDatoArk(b: b) { d in datoEndret?(d) }
        }
    }

    private var tittel: String { lager.navn[b.nokkel] ?? b.tittel }

    private func lagreNavn(_ n: String) {
        let nokkel = b.nokkel
        Task {
            do { try await lager.settNavn(nokkel, n) }
            catch { store.feil = "Fikk ikke lagret navnet: \(norskFeil(error))" }
        }
    }
}

/// Rett datoen på et bilag: dato og om det er kjøpsdato eller fakturadato. Lagres med en gang det lukkes med «Lagre datoen».
struct BilagDatoArk: View {
    let b: BilagVis
    var lagret: (Date) -> Void
    @Environment(\.dismiss) private var lukk
    @EnvironmentObject private var store: Store
    @State private var dato = Date()
    @State private var type = "kjøpt"
    @State private var lagrer = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Dato", selection: $dato, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    Picker("Hva datoen er", selection: $type) {
                        Text("Kjøpt").tag("kjøpt")
                        Text("Fakturadato").tag("faktura")
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("Datoen brukes til å finne banklinja. Den du setter, vinner over det appen og KI-sjekken fant.")
                }
                if b.info?.dato_rettet == true {
                    Section {
                        Button("Bruk datoen appen fant i bilaget") { lagre(nil) }
                    }
                }
            }
            .navigationTitle(b.tittel)
            .tittelInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                ToolbarItem(placement: .confirmationAction) {
                    if lagrer { ProgressView() } else { Button("Lagre datoen") { lagre(dato) } }
                }
            }
        }
        .onAppear {
            dato = b.dato ?? Date()
            type = b.info?.type ?? "kjøpt"
        }
    }

    private func lagre(_ d: Date?) {
        lagrer = true
        let nokkel = b.nokkel, t = type
        Task {
            do {
                try await BilagInfoLager.delt.settDato(nokkel, d, type: d == nil ? nil : t)
                if let d { lagret(d) }
                lukk()
            } catch {
                store.feil = "Fikk ikke lagret datoen: \(norskFeil(error))"
                lagrer = false
            }
        }
    }
}
