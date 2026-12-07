import SwiftUI

/// Søknad om utgiftsdekning → ETT kjøp i Fiken (Tor 7.12.2026).
///
/// Tor: «Dette er å regne som en søknad om utgiftsdekning med alle disse linjene og hvert sitt vedlegg og alt henger
/// sammen som en søknad, ett Kjøp, 1 sak til jernbanekonferanse-gruppa, 1 utbetaling.»
///
/// E-post med reiseregning/utleggsskjema + kvitteringer får dette kortet i stedet for «Send til Fiken» (som ville lagt
/// hvert vedlegg løst i Fiken-innboksen). Edge-funksjonen `regnskap-soknad` leser skjemaet og kvitteringene fra
/// innsamlingen og foreslår én linje per utgift med kvitteringen som hører til, kontoen (6863 Jernbanekonferansen osv.)
/// og mottakeren med kontonummer. Ingenting skjer i Fiken før Tor trykker «Registrer i Fiken» og bekrefter.
/// Da blir det: leverandør (med kontonummer) → ett kjøp med alle linjene og alle vedleggene → ubetalt, så det betales
/// som én utbetaling fra Fiken. Felles for iPhone og Mac. Ingen KI-kreditter brukes.
enum Utgiftsdekning {
    /// Reiseregning/utlegg med flere vedlegg (skjema + kvitteringer)
    static func gjelder(_ item: MailItem) -> Bool {
        guard !Fiken.sendtAvMegTilAndre(item), item.info.messageId != nil else { return false }
        let filer = item.info.parts.compactMap(\.filename).filter { navn in
            let n = navn.lowercased()
            return n.hasSuffix(".pdf") || n.hasSuffix(".jpg") || n.hasSuffix(".jpeg") || n.hasSuffix(".png") || n.hasSuffix(".heic")
        }
        guard filer.count >= 2 else { return false }
        let tekst = (item.subject + " " + (item.preview ?? "") + " " + filer.joined(separator: " ")).lowercased()
        return ["reiseregning", "utlegg", "kvittering", "refusjon", "utgiftsdekning", "mine utgifter", "reiseutgift"]
            .contains { tekst.contains($0) }
    }

    struct Konto: Decodable, Hashable { let kode: String; let navn: String }
    struct Kontakt: Decodable { let id: Int; let navn: String; let kontonr: String? }
    struct Registrert: Decodable { let kjop_id: Int?; let utkast_id: Int?; let belop: Double }
    struct Linje: Decodable {
        var tekst: String
        let dato: String?
        var belop: Int          // øre
        let vedlegg_id: Int?
        let vedlegg_navn: String?
    }
    struct Forslag: Decodable {
        let navn: String
        let kontonr: String?
        let kontakt: Kontakt?
        let konto: String
        let kontoer: [Konto]
        let dato: String
        var linjer: [Linje]
        let sum: Int
        let total: Int?
        let advarsler: [String]
        let vedlegg: [Vedlegg]
        let registrert: Registrert?
        struct Vedlegg: Decodable { let id: Int; let navn: String }
    }
    struct Svar: Decodable { let ok: Bool?; let kjop_id: Int?; let utkast_id: Int?; let antall_vedlegg: Int?; let feil: String? }

    enum Feil: LocalizedError {
        case ikkeInnlogget, server(String)
        var errorDescription: String? {
            switch self {
            case .ikkeInnlogget: return "Logg inn i gjørelista først (Innstillinger → Gjøremål → Gjøreliste-konto)."
            case .server(let t): return t
            }
        }
    }

    static func kall<T: Decodable>(_ handling: String, _ body: [String: Any]) async throws -> T {
        guard let tilgang = await GjorelisteInnlogging.tilgang() else { throw Feil.ikkeInnlogget }
        guard let url = URL(string: Secrets.supabaseURL + "/functions/v1/regnskap-soknad/" + handling) else {
            throw Feil.server("ugyldig adresse")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = handling == "registrer" ? 120 : 30
        request.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let melding = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["feil"] as? String
            throw Feil.server(melding ?? "Serveren svarte \(status)")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func kroner(_ ore: Int) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return (f.string(from: NSNumber(value: Double(ore) / 100)) ?? "\(ore / 100)") + " kr"
    }

    static func kontonummer(_ s: String) -> String {
        let d = s.filter(\.isNumber)
        guard d.count == 11 else { return s }
        let a = d.prefix(4), b = d.dropFirst(4).prefix(2), c = d.suffix(5)
        return "\(a) \(b) \(c)"
    }
}

/// Kortet i leseren (iPhone og Mac)
struct UtgiftsdekningKort: View {
    let item: MailItem

    enum Tilstand {
        case laster
        case klar(Utgiftsdekning.Forslag)
        case registrerer(Utgiftsdekning.Forslag)
        case ferdig(belop: Int, vedlegg: Int?)
        case feil(String)
    }

    @State private var tilstand: Tilstand = .laster
    @State private var konto = ""
    @State private var linjer: [Utgiftsdekning.Linje] = []
    @State private var bekreft = false
    @State private var feilEtterTrykk: String?

    private var messageId: String { item.info.messageId?.description ?? "" }
    private var sum: Int { linjer.reduce(0) { $0 + $1.belop } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Søknad om utgiftsdekning", systemImage: "doc.on.doc")
                .font(.subheadline.weight(.semibold))
            innhold
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.green.opacity(0.4), lineWidth: 0.5)
        }
        .task(id: item.id) { await hent() }
        .sensoryFeedback(.success, trigger: erFerdig)
        .sensoryFeedback(.error, trigger: feilEtterTrykk)
    }

    private var erFerdig: Bool { if case .ferdig = tilstand { return true } else { return false } }

    @ViewBuilder
    private var innhold: some View {
        switch tilstand {
        case .laster:
            HStack(spacing: 8) {
                ProgressView()
                Text("Leser skjemaet og kvitteringene …").font(.footnote).foregroundStyle(.secondary)
            }
        case .feil(let t):
            VStack(alignment: .leading, spacing: 6) {
                Label(t, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Prøv igjen") { Task { await hent() } }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
            }
        case .ferdig(let belop, let vedlegg):
            Label("Registrert i Fiken som ett kjøp på \(Utgiftsdekning.kroner(belop))"
                  + (vedlegg.map { " med \($0) vedlegg" } ?? "") + " – ubetalt, klar til én utbetaling",
                  systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.green)
                .fixedSize(horizontal: false, vertical: true)
        case .klar(let f), .registrerer(let f):
            skjema(f)
        }
    }

    @ViewBuilder
    private func skjema(_ f: Utgiftsdekning.Forslag) -> some View {
        let registrerer: Bool = { if case .registrerer = tilstand { return true } else { return false } }()
        // Hvem som får pengene
        VStack(alignment: .leading, spacing: 2) {
            Text(f.kontakt?.navn ?? f.navn).font(.subheadline)
            Group {
                if let nr = f.kontakt?.kontonr ?? f.kontonr {
                    Text("Konto \(Utgiftsdekning.kontonummer(nr))")
                } else {
                    Text("Kontonummer mangler").foregroundStyle(.orange)
                }
                Text(f.kontakt == nil ? "Blir ny leverandør i Fiken" : "Finnes i Fiken")
            }
            .font(.footnote).foregroundStyle(.secondary)
        }
        // Kontoen alle linjene føres på
        Picker("Konto", selection: $konto) {
            ForEach(f.kontoer, id: \.kode) { k in Text("\(k.kode) \(k.navn)").tag(k.kode) }
        }
        .pickerStyle(.menu)
        .disabled(registrerer)
        // Én linje per utgift, med kvitteringen som hører til
        VStack(spacing: 0) {
            ForEach(linjer.indices, id: \.self) { i in
                linjeRad($linjer[i], registrerer: registrerer)
                Divider()
            }
            HStack {
                Text("Sum").font(.subheadline.weight(.semibold))
                Spacer()
                Text(Utgiftsdekning.kroner(sum)).font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            .padding(.vertical, 8)
            if let total = f.total, total != sum {
                Text("Skjemaet sier \(Utgiftsdekning.kroner(total))")
                    .font(.footnote).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        ForEach(f.advarsler, id: \.self) { a in
            Label(a, systemImage: "exclamationmark.triangle")
                .font(.footnote).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
        Text("Ett kjøp med \(linjer.count) linjer og alle \(f.vedlegg.count) vedleggene (skjemaet + kvitteringene), ubetalt – så betaler du det som én utbetaling i Fiken.")
            .font(.footnote).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        Button {
            bekreft = true
        } label: {
            Label(registrerer ? "Registrerer …" : "Registrer i Fiken", systemImage: "arrow.right")
                .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(.green)
        .disabled(registrerer || sum <= 0 || konto.isEmpty)
        .confirmationDialog("Registrere \(Utgiftsdekning.kroner(sum)) til \(f.kontakt?.navn ?? f.navn)?",
                            isPresented: $bekreft, titleVisibility: .visible) {
            Button("Registrer ett kjøp i Fiken") { Task { await registrer(f) } }
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text("Konto \(konto). Kjøpet blir liggende ubetalt til du betaler det i Fiken.")
        }
        if registrerer {
            HStack(spacing: 8) {
                ProgressView()
                Text("Lager kjøpet og laster opp vedleggene …").font(.footnote).foregroundStyle(.secondary)
            }
        }
        if let feilEtterTrykk {
            Label(feilEtterTrykk, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote).foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func linjeRad(_ l: Binding<Utgiftsdekning.Linje>, registrerer: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                TextField("Beskrivelse", text: l.tekst)
                    .font(.subheadline)
                    .disabled(registrerer)
                HStack(spacing: 4) {
                    if let d = l.wrappedValue.dato { Text(d) }
                    if let v = l.wrappedValue.vedlegg_navn {
                        Label(v, systemImage: "paperclip").lineLimit(1)
                    } else {
                        Label("Ingen kvittering", systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            TextField("0,00", text: Binding(
                get: { Utgiftsdekning.kroner(l.wrappedValue.belop).replacingOccurrences(of: " kr", with: "") },
                set: { ny in
                    let tall = ny.replacingOccurrences(of: "[^0-9,.]", with: "", options: .regularExpression)
                        .replacingOccurrences(of: ",", with: ".")
                    if let v = Double(tall) { l.wrappedValue.belop = Int((v * 100).rounded()) }
                }))
                .font(.subheadline).monospacedDigit()
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .disabled(registrerer)
        }
        .padding(.vertical, 6)
    }

    private func hent() async {
        tilstand = .laster
        do {
            let f: Utgiftsdekning.Forslag = try await Utgiftsdekning.kall("forslag", ["message_id": messageId])
            if let r = f.registrert, r.kjop_id != nil {
                tilstand = .ferdig(belop: Int((r.belop * 100).rounded()), vedlegg: nil)
                return
            }
            konto = f.konto
            linjer = f.linjer
            tilstand = .klar(f)
        } catch {
            tilstand = .feil(error.localizedDescription)
        }
    }

    private func registrer(_ f: Utgiftsdekning.Forslag) async {
        feilEtterTrykk = nil
        tilstand = .registrerer(f)
        var body: [String: Any] = [
            "message_id": messageId,
            "konto": konto,
            "dato": f.dato,
            "navn": f.kontakt?.navn ?? f.navn,
            "kontonr": f.kontakt?.kontonr ?? f.kontonr ?? "",
            "linjer": linjer.map { l -> [String: Any] in
                ["tekst": l.tekst, "belop": l.belop, "vedlegg_id": l.vedlegg_id.map { $0 as Any } ?? NSNull()]
            },
        ]
        if let k = f.kontakt { body["kontakt_id"] = k.id }
        do {
            let s: Utgiftsdekning.Svar = try await Utgiftsdekning.kall("registrer", body)
            if s.ok == true {
                tilstand = .ferdig(belop: sum, vedlegg: s.antall_vedlegg)
            } else {
                tilstand = .klar(f)
                feilEtterTrykk = s.feil ?? "Fiken tok ikke imot søknaden."
            }
        } catch {
            tilstand = .klar(f)
            feilEtterTrykk = error.localizedDescription
        }
    }
}
