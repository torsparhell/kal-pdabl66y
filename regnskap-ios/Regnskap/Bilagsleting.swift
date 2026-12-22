import PDFKit
import PhotosUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// Bilagsleting (0.9, Tor 5.12.2026: «Når det mangler bilag så søk på kasserereposten … Og sjekk meldingsappene»).
// Under en banklinje uten bilag viser appen det som er funnet med samme beløp (eller fra samme person):
//  • kasserer-e-posten (RPC regnskap_bilagsok, med tekst fra PDF-vedlegg), også kvitteringer som står i selve e-posten
//  • kvitteringer den daglige gjennomgangen har funnet i meldinger (Beeper: foreningschatter og samtaler med den det gjelder)
// «Hent» legger bilaget i Fiken-innboksen. Ingenting føres uten at Tor registrerer linja selv.

struct FunnetBilag: Decodable {
    var epost: [FunnetEpost]
    var meldinger: [FunnetMelding]
}

struct FunnetEpost: Decodable, Identifiable, Hashable {
    var id: String
    var dato: String?
    var fra_navn: String?
    var fra: String?
    var emne: String?
    var tekst: String?
    var belop_treff: Bool?
    var i_teksten: Bool?
    var vedlegg: [FunnetVedlegg]?
    var avsender: String { fra_navn?.isEmpty == false ? fra_navn! : (fra ?? "Ukjent") }
}

struct FunnetVedlegg: Decodable, Identifiable, Hashable {
    var id: Int
    var filnavn: String?
    var mime: String?
    var treff: Bool?
    var sendt: String?
    var erBilag: Bool {
        let n = (filnavn ?? "").lowercased(), m = (mime ?? "").lowercased()
        return m.hasPrefix("application/pdf") || m.hasPrefix("image/") || n.hasSuffix(".pdf") || n.hasSuffix(".jpg")
            || n.hasSuffix(".jpeg") || n.hasSuffix(".png") || n.hasSuffix(".xml")
    }
}

struct FunnetMelding: Decodable, Identifiable, Hashable {
    var id: Int
    var kilde: String?
    var chat: String?
    var avsender: String?
    var dato: String?
    var tekst: String?
    var belop: Double?
    var beskrivelse: String?
    var filnavn: String?
    var mime: String?
    var sendt_fiken: String?
    /// false: den daglige gjennomgangen fant kvitteringen, men kunne ikke ta med fila – Tor velger bildet fra Bilder
    var har_fil: Bool?
}

/// Treff i HELE kasserer-postkassen (Gmail-søk via Edge-funksjonen regnskap-mottak, også innholdet i PDF-er)
struct FunnetPost: Decodable, Identifiable, Hashable {
    var uid: Int
    var dato: String?
    var fra_navn: String?
    var fra: String?
    var emne: String?
    var tekst: String?
    var belop_treff: Bool?
    /// 0.11: beløpet er sjekket av oss (hovedbeløpet i e-posten/PDF-en), ikke bare av Gmail-søket
    var sjekket: Bool?
    /// Dokumentets hovedbeløp når det IKKE er likt banklinja (f.eks. strømregningen på 1 234,56 mot en linje på 500)
    var annet_belop: Double?
    /// Én linje om hva dette er: «Strømregning fra Strømleverandør AS for feriehjemmet … · videresendt av deg til …»
    var kontekst: String?
    /// 0.19: antall vedlegg som TIL SAMMEN er banklinja (f.eks. fem Brevo-fakturaer i euro), og hvordan det er regnet
    var samlet: Int?
    var forklaring: String?
    /// 0.21: personen e-posten ble funnet på (navnet i banken), og om DU sendte den til Fikens bilagsadresse
    /// (da ligger vedleggene alt i Fiken-innboksen). Opprinnelig avsender/dato = e-posten du mottok.
    var person: String?
    var til_fiken: Bool?
    var opprinnelig_fra: String?
    var opprinnelig_dato: String?
    var mottatt_uid: Int?
    /// 0.21: summen er regnet på telefonen (bildene lest med Vision)
    var lestPaaTelefonen: Bool?
    var vedlegg: [PostVedlegg]
    var id: Int { uid }
    var avsender: String { fra_navn?.isEmpty == false ? fra_navn! : (fra ?? "Ukjent") }
    struct PostVedlegg: Decodable, Hashable {
        var indeks: Int; var filnavn: String; var mime: String
        /// 0.21: lest av Edge-funksjonen (PDF/XML) og beløpene i vedlegget, totalen først
        var lest: Bool?
        var belop: [Double]?
    }
    struct Svar: Decodable { var epost: [FunnetPost] }
    /// Som FunnetEpost, så PDF-en av teksten kan lages likt
    var somEpost: FunnetEpost { FunnetEpost(id: "\(uid)", dato: dato, fra_navn: fra_navn, fra: fra, emne: emne, tekst: tekst,
                                            belop_treff: belop_treff, i_teksten: belop_treff, vedlegg: []) }
}

/// Svarene fra søket i e-post og meldinger (regnskap_bilagsok) per banklinje. Søket går i bakgrunnen for linjene som mangler
/// bilag, så svaret er klart når Tor åpner linja (Tor 22.12.2026). Søket eies av lageret, ikke av skjermen: lukkes siden,
/// blir det ikke avbrutt, og to som spør samtidig deler det samme. Ligger bare i minnet (tekst fra e-poster).
@MainActor
final class BilagsokLager {
    static let delt = BilagsokLager()
    private let levetid: TimeInterval = 2 * 3600
    private var ferdig: [Int: (svar: FunnetBilag, hentet: Date)] = [:]
    private var pagar: [Int: Task<FunnetBilag, Error>] = [:]
    private var ko: [(Banklinje, String?)] = []
    private var bakgrunn: Task<Void, Never>?

    /// Svaret hvis det er klart, uten å vente
    func klart(_ id: Int) -> FunnetBilag? {
        guard let f = ferdig[id], Date().timeIntervalSince(f.hentet) < levetid else { return nil }
        return f.svar
    }

    func hent(_ l: Banklinje, mottaker: String?) async throws -> FunnetBilag {
        if let f = klart(l.id) { return f }
        if let t = pagar[l.id] { return try await t.value }
        let t = Task { () async throws -> FunnetBilag in
            let d = try await API.rpc("regnskap_bilagsok", ["p_belop": abs(l.belop), "p_dato": String(l.dato.prefix(10)), "p_navn": mottaker ?? l.tittel])
            return try JSONDecoder().decode(FunnetBilag.self, from: d)
        }
        pagar[l.id] = t
        defer { pagar[l.id] = nil }
        let svar = try await t.value
        ferdig[l.id] = (svar, Date())
        return svar
    }

    /// Ett søk om gangen, skånsomt mot databasen. Feiler det (uten nett), stopper runden stille – siden søker selv når den åpnes.
    func forbered(_ linjer: [(Banklinje, String?)]) {
        ko = linjer.filter { klart($0.0.id) == nil && pagar[$0.0.id] == nil }
        guard bakgrunn == nil, !ko.isEmpty else { return }
        bakgrunn = Task {
            while !ko.isEmpty {
                let (l, mottaker) = ko.removeFirst()
                do { _ = try await hent(l, mottaker: mottaker) } catch { ko = []; break }
                try? await Task.sleep(for: .milliseconds(200))
            }
            bakgrunn = nil
        }
    }

    /// Et funn er lagt i Fiken-innboksen: neste gang vises det som sendt
    func glem(_ id: Int) { ferdig[id] = nil }
    /// Nye bilag, eller Tor dro ned: søk på nytt
    func tom() { ferdig = [:] }
}

/// Seksjonen «Funnet i e-post og meldinger» på banklinja
struct FunnetSeksjon: View {
    let linje: Banklinje
    let mottaker: String?
    /// Kalles med filnavnet når et bilag er lagt i Fiken-innboksen, så banklinja kan velge det
    let hentet: (String) async -> Void
    /// 0.21: flere filer som alt ligger i Fiken-innboksen (vedleggene i e-post du sendte dit) – det første blir bilaget, resten legges ved
    var hentetFlere: ([String]) async -> Void = { _ in }
    /// Feil vises som banner øverst på banklinjesiden og lagres i app_feil (gjennomgang 21.12.2026).
    /// Den andre verdien er «Prøv igjen» der det er trygt (nytt søk), ellers nil.
    var meldFeil: (String, (() -> Void)?) -> Void = { t, _ in API.loggFeil(t, sted: "regnskap-bilagsleting") }

    @State private var hentetNaa: FunnetBilag?
    /// Svaret fra bakgrunnssøket vises fra første bilde
    private var funnet: FunnetBilag? { hentetNaa ?? BilagsokLager.delt.klart(linje.id) }
    @State private var post: [FunnetPost]?
    @State private var bildeFor: FunnetMelding?
    @State private var bildeValg: PhotosPickerItem?
    @State private var jobber: Set<String> = []
    @State private var ferdig: Set<String> = []
    /// Funn som kanskje kom fram til Fiken (tidsavbrudd): sendes ikke på nytt uten at Tor ber om det (feiljakt 2-04)
    @State private var uvisse: Set<String> = []
    /// E-poster der telefonen leser bildevedleggene for å legge dem sammen
    @State private var leserBilder: Set<Int> = []

    private var belop: Double { abs(linje.belop) }

    var body: some View {
        Section {
            if funnet == nil {
                HStack { ProgressView(); Text("Leter i e-post og meldinger").foregroundStyle(.secondary) }
            } else if rader.isEmpty {
                Text("Ingen vedlegg i e-posten eller meldingene har \(kr(belop))")
                    .foregroundStyle(.secondary)
            }
            ForEach(rader) { r in rad(r) }
        } header: {
            Text("Funnet i e-post og meldinger")
        } footer: {
            Text("Bare treff med **samme beløp**. «Hent» legger bilaget i Fiken-innboksen.")
        }
        .task {
            uvisse = Set(UserDefaults.standard.stringArray(forKey: uvissNokkel) ?? [])
            await last()
        }
        .photosPicker(isPresented: Binding(get: { bildeFor != nil }, set: { if !$0 && bildeValg == nil { bildeFor = nil } }),
                      selection: $bildeValg, matching: .images)
        .onChange(of: bildeValg) { _, valg in
            guard let valg, let m = bildeFor else { return }
            bildeValg = nil
            bildeFor = nil
            Task { await kjor("m\(m.id)") { try await lastOppBilde(valg, for: m) } }
        }
    }

    // MARK: Rader

    private enum Rad: Identifiable {
        case vedlegg(FunnetEpost, FunnetVedlegg)
        case epost(FunnetEpost)
        case melding(FunnetMelding)
        case post(FunnetPost, FunnetPost.PostVedlegg)
        case postTekst(FunnetPost)
        case postSamlet(FunnetPost)
        var id: String {
            switch self {
            case .vedlegg(_, let v): "v\(v.id)"
            case .epost(let e): "e\(e.id)"
            case .melding(let m): "m\(m.id)"
            case .post(let p, let v): "p\(p.uid)-\(v.indeks)"
            case .postTekst(let p): "t\(p.uid)"
            case .postSamlet(let p): "s\(p.uid)"
            }
        }
    }

    private var rader: [Rad] {
        guard let f = funnet else { return [] }
        var ut: [Rad] = f.meldinger.map { .melding($0) }
        // Hele postkassen (Gmail-søk) når den svarer; ellers kopien i Supabase (fra november)
        if let post {
            for p in post {
                if (p.samlet ?? 0) > 1 && p.vedlegg.count > 1 { ut.append(.postSamlet(p)) }
                else if p.til_fiken == true && p.vedlegg.count > 1 { ut.append(.postSamlet(p)) }
                else if !p.vedlegg.isEmpty { ut += p.vedlegg.map { .post(p, $0) } }
                else if p.belop_treff == true { ut.append(.postTekst(p)) }
            }
            return ut
        }
        for e in f.epost {
            let bilag = (e.vedlegg ?? []).filter(\.erBilag)
            let medTreff = bilag.filter { $0.treff == true }
            if !medTreff.isEmpty { ut += medTreff.map { .vedlegg(e, $0) } }
            else if e.i_teksten == true { ut.append(.epost(e)) }
            // «Fra samme person – annet beløp» vises ikke lenger (Tor 10.12.2026)
        }
        return ut
    }

    @ViewBuilder private func rad(_ r: Rad) -> some View {
        switch r {
        case .melding(let m):
            let samme = m.belop.map { abs($0 - belop) < 0.005 } ?? false
            let visning = Linje(ikon: "message", tittel: m.avsender ?? "Melding",
                              under: [m.chat, kortDato(m.dato), m.beskrivelse].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                              merke: samme ? "Samme beløp" : nil)
            if m.har_fil == false {
                visning
                if jobber.contains(r.id) {
                    HStack { ProgressView(); Text("Legger i Fiken-innboksen").foregroundStyle(.secondary) }
                } else if ferdig.contains(r.id) {
                    Label("Lagt i Fiken-innboksen", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    Button("Velg bildet fra Bilder", systemImage: "photo.on.rectangle") { bildeFor = m }
                }
            } else {
                NavigationLink { MeldingsbilagVisning(m: m) } label: { visning }
                knappRad(r.id, sendt: m.sendt_fiken != nil) { try await hentMelding(m) }
            }
        case .post(let p, let v):
            NavigationLink {
                PostVedleggVisning(uid: p.uid, indeks: v.indeks, navn: v.filnavn)
            } label: {
                Linje(ikon: "paperclip", tittel: v.filnavn, under: postUnder(p), kontekst: p.kontekst,
                      merke: postMerke(p), merkeFarge: p.belop_treff == true ? .green : .orange)
            }
            knappRad(r.id, sendt: false) {
                try await API.mottak("epost-til-fiken", ["uid": p.uid, "indeks": v.indeks])
                await hentet(v.filnavn)
            }
        case .postSamlet(let p):
            NavigationLink {
                SamletVedleggVisning(p: p)
            } label: {
                Linje(ikon: "doc.on.doc", tittel: p.emne ?? "E-post med \(p.vedlegg.count) vedlegg", under: postUnder(p),
                      kontekst: p.forklaring ?? p.kontekst, merke: samletMerke(p),
                      merkeFarge: (p.samlet ?? 0) > 1 ? .green : .orange)
            }
            if p.til_fiken == true {
                // Vedleggene ligger alt i Fiken-innboksen: velg dem der i stedet for å legge dem inn en gang til
                knappRad("f\(p.uid)", sendt: false, tekst: "Velg de \(p.vedlegg.count) vedleggene i Fiken-innboksen",
                         ikon: "checkmark.circle", underveis: "Finner dem i Fiken-innboksen", ferdigTekst: "Valgt fra Fiken-innboksen") {
                    await hentetFlere(p.vedlegg.map(\.filnavn))
                }
            }
            knappRad(r.id, sendt: false, tekst: p.til_fiken == true ? "Eller hent som ett bilag med utregningen" : "Hent som ett bilag (\(p.vedlegg.count) vedlegg)") { try await hentSamlet(p) }
        case .postTekst(let p):
            NavigationLink {
                EpostVisning(e: p.somEpost)
            } label: {
                Linje(ikon: "envelope", tittel: p.emne ?? "E-post",
                      under: "\(p.avsender) · \(kortDato(p.dato)) · kvitteringen står i e-posten", kontekst: p.kontekst, merke: "Samme beløp")
            }
            knappRad(r.id, sendt: false, tekst: "Lagre e-posten som bilag") { try await hentEpostSomPDF(p.somEpost) }
        case .vedlegg(let e, let v):
            NavigationLink {
                FilVisning(vedlegg: v.id, navn: v.filnavn ?? "Vedlegg")
            } label: {
                Linje(ikon: "paperclip", tittel: v.filnavn ?? "Vedlegg",
                      under: "E-post fra \(e.avsender) · \(kortDato(e.dato))", merke: v.treff == true ? "Samme beløp" : nil)
            }
            knappRad(r.id, sendt: v.sendt != nil) { try await hentVedlegg(v) }
        case .epost(let e):
            NavigationLink {
                EpostVisning(e: e)
            } label: {
                Linje(ikon: "envelope", tittel: e.emne ?? "E-post",
                      under: "\(e.avsender) · \(kortDato(e.dato)) · kvitteringen står i e-posten", merke: "Samme beløp")
            }
            knappRad(r.id, sendt: false, tekst: "Lagre e-posten som bilag") { try await hentEpostSomPDF(e) }
        }
    }

    /// Egen rad med «Hent» under hvert funn (tydeligere enn en liten knapp inni raden)
    @ViewBuilder private func knappRad(_ id: String, sendt: Bool, tekst: String = "Hent til Fiken-innboksen",
                                       ikon: String = "tray.and.arrow.down", underveis: String = "Legger i Fiken-innboksen",
                                       ferdigTekst: String = "Lagt i Fiken-innboksen",
                                       _ handling: @escaping () async throws -> Void) -> some View {
        if jobber.contains(id) {
            HStack { ProgressView(); Text(underveis).foregroundStyle(.secondary) }
        } else if ferdig.contains(id) {
            Label(ferdigTekst, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        } else if uvisse.contains(id) {
            // Forrige forsøk fikk tidsavbrudd: bilaget kan alt ligge i Fiken. Ikke samme knapp igjen (dobbelt bilag),
            // men en tydelig «Send likevel» etter at Tor har sett etter under «Andre bilag» (feiljakt 2-04)
            VStack(alignment: .leading, spacing: 6) {
                Label("Kan alt ligge i Fiken-innboksen – se under «Andre bilag»", systemImage: "questionmark.circle")
                    .foregroundStyle(.orange)
                Button("Send likevel", systemImage: ikon) { Task { await kjor(id, handling, likevel: true) } }
                    .font(.subheadline)
            }
        } else {
            Button(sendt ? "\(tekst) (igjen)" : tekst, systemImage: ikon) { Task { await kjor(id, handling) } }
        }
    }

    /// 0.21: hva vi vet om summen av vedleggene
    private func samletMerke(_ p: FunnetPost) -> String {
        if (p.samlet ?? 0) > 1 { return "Samme beløp – \(p.samlet ?? p.vedlegg.count) vedlegg til sammen" + (p.lestPaaTelefonen == true ? " (lest på telefonen)" : "") }
        if leserBilder.contains(p.uid) { return "Leser vedleggene på telefonen" }
        return "Sendt til Fiken av deg – summen av vedleggene er ikke \(kr(belop))"
    }

    /// Avsender og dato (konteksten står på egen linje)
    private func postUnder(_ p: FunnetPost) -> String {
        if p.til_fiken == true {
            let mottatt = p.opprinnelig_fra.map { "Fra \($0)" + (p.opprinnelig_dato.map { " \(kortDato($0))" } ?? "") }
            return [mottatt, "sendt til Fiken-innboksen av deg \(kortDato(p.dato))"].compactMap { $0 }.joined(separator: " · ")
        }
        return postUnderVanlig(p)
    }

    private func postUnderVanlig(_ p: FunnetPost) -> String {
        p.kontekst == nil ? "E-post fra \(p.avsender) · \(kortDato(p.dato)) · \(p.emne ?? "")" : "E-post fra \(p.avsender) · \(kortDato(p.dato))"
    }

    /// 0.11: «Samme beløp» bare når vi selv har sjekket hovedbeløpet. Ellers sier vi hva dokumentet faktisk gjelder.
    private func postMerke(_ p: FunnetPost) -> String? {
        if p.belop_treff == true { return "Samme beløp" }
        if let a = p.annet_belop { return "Annet beløp: \(kr(a)) – ikke \(kr(belop))" }
        return p.sjekket == false ? "Fra samme person – beløpet står ikke i e-posten" : "Fra samme person – annet beløp"
    }

    private struct Linje: View {
        let ikon: String
        let tittel: String
        let under: String
        var kontekst: String? = nil
        let merke: String?
        var merkeFarge: Color = .green
        var body: some View {
            HStack(spacing: 12) {
                Image(systemName: ikon).foregroundStyle(.tint).frame(width: 24).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tittel)
                    if let kontekst { Text(kontekst).font(.subheadline).lineLimit(3) }
                    Text(under).font(.footnote).foregroundStyle(.secondary)
                    if let merke { Text(merke).font(.caption.weight(.semibold)).foregroundStyle(merkeFarge) }
                }
            }
        }
    }

    // MARK: Handlinger

    private func last() async {
        // Tor 10.12.2026: det trege søket i hele postkassen per linje er tatt bort. E-postbilagene finnes nå for alle
        // linjene på én gang (EpostForslag) og velges av seg selv. Her vises bare meldingene og e-post med samme beløp.
        do {
            hentetNaa = try await BilagsokLager.delt.hent(linje, mottaker: mottaker)
        } catch {
            // Avbrudd er ingen feil: bilaget ble funnet på en annen måte, eller Tor gikk videre (Tor 22.12.2026: «Avbrutt.» i banner)
            if erAvbrutt(error) || Task.isCancelled { return }
            hentetNaa = FunnetBilag(epost: [], meldinger: [])
            meldFeil("Fikk ikke søkt i e-post og meldinger: \(norskFeil(error))", { Task { await last() } })
        }
    }

    /// Tor har lagret bildet fra chatten i Bilder og valgt det her: lastes opp til Fiken-innboksen som JPEG
    private func lastOppBilde(_ valg: PhotosPickerItem, for m: FunnetMelding) async throws {
        guard let data = try await valg.loadTransferable(type: Data.self) else { throw API.Feil(errorDescription: "Fikk ikke tak i bildet") }
        // Bildet kodes til JPEG og base64 utenfor hovedtråden (ytelse 2026-12-22-yt-regnskap-24)
        let base64 = await Task.detached(priority: .userInitiated) {
            (PlattformBilde(data: data)?.jpegData(compressionQuality: 0.85) ?? data).base64EncodedString()
        }.value
        let navn = "Kvittering \(m.avsender ?? "") \(kortDato(m.dato)).jpg".replacingOccurrences(of: "/", with: "-").fikenTrygg
        try await API.funksjon("last_opp", ["navn": navn, "base64": base64, "type": "image/jpeg",
                                            "beskrivelse": ([m.avsender, m.chat, m.beskrivelse].compactMap { $0 }.joined(separator: " – ")).fikenTrygg])
        _ = try? await API.rpc("regnskap_meldingsbilag_sendt", ["p_id": m.id])
        await hentet(navn)
    }

    private var uvissNokkel: String { "funnet-uvisst-v1:\(linje.id)" }

    private func settUvisst(_ id: String, _ ja: Bool) {
        if ja { uvisse.insert(id) } else { uvisse.remove(id) }
        UserDefaults.standard.set(Array(uvisse), forKey: uvissNokkel)
    }

    private func kjor(_ id: String, _ handling: @escaping () async throws -> Void, likevel: Bool = false) async {
        // Sperre (feiljakt 2-04): et funn som kanskje alt er sendt, sendes bare når Tor trykker «Send likevel»
        guard likevel || !uvisse.contains(id) else { return }
        jobber.insert(id)
        defer { jobber.remove(id) }
        do {
            try await handling()
            ferdig.insert(id)
            settUvisst(id, false)
            BilagsokLager.delt.glem(linje.id)
        } catch {
            if FikenWeb.uklart(error) {
                // Tidsavbrudd: kan ha kommet fram. Ingen automatisk «Prøv igjen» – det kunne gitt dobbelt bilag.
                settUvisst(id, true)
                meldFeil("Uvisst om bilaget kom fram til Fiken-innboksen: \(norskFeil(error))", nil)
            } else {
                meldFeil("Fikk ikke lagt bilaget i Fiken-innboksen: \(norskFeil(error))", nil)
            }
        }
    }

    private func hentMelding(_ m: FunnetMelding) async throws {
        // igjen: bare når Tor trykker «Hent … (igjen)» på et bilag som alt er sendt – ellers avviser serveren et nytt forsøk
        try await API.mottak("til-fiken", ["id": m.id, "igjen": m.sendt_fiken != nil])
        if let n = m.filnavn, !n.isEmpty { await hentet(n) }   // uten filnavn ventet appen 12 s på et treff som aldri kunne komme
    }

    private func hentVedlegg(_ v: FunnetVedlegg) async throws {
        _ = try await API.handling("send_til_innboks", ["vedlegg_id": v.id, "igjen": v.sendt != nil])
        await hentet(v.filnavn ?? "")
    }

    /// 0.19: én PDF med e-posten (og utregningen) først, så alle vedleggene – lages på telefonen, så Fiken får ett bilag
    private func hentSamlet(_ p: FunnetPost) async throws {
        var filer: [(Data, String)] = []
        for v in p.vedlegg {
            let (data, _) = try await API.mottak("epost-fil", ["uid": p.uid, "indeks": v.indeks])
            filer.append((data, v.filnavn))
        }
        var e = p.somEpost
        if let f = p.forklaring { e.tekst = "Utregning: \(f)\n\nVedlegg: \(p.vedlegg.map(\.filnavn).joined(separator: ", "))\n\n" + (e.tekst ?? "") }
        // PDF-en settes sammen utenfor hovedtråden (yt-regnskap-24)
        let epost = e, vedlegg = filer
        let pdf = await Task.detached(priority: .userInitiated) {
            SamletPDF.lag(forside: EpostPDF.lag(epost), filer: vedlegg).base64EncodedString()
        }.value
        let navn = "Utlegg \(p.avsender) \(kortDato(p.dato)) – \(p.vedlegg.count) vedlegg.pdf".replacingOccurrences(of: "/", with: "-").fikenTrygg
        try await API.funksjon("last_opp", ["navn": navn, "base64": pdf, "type": "application/pdf",
                                            "beskrivelse": ([p.avsender, p.emne, p.forklaring].compactMap { $0 }.joined(separator: " – ")).fikenTrygg])
        await hentet(navn)
    }

    private func hentEpostSomPDF(_ e: FunnetEpost) async throws {
        let navn = "E-post \(kortDato(e.dato)) – \((e.emne ?? "kvittering").prefix(60)).pdf".replacingOccurrences(of: "/", with: "-").fikenTrygg
        let pdf = await Task.detached(priority: .userInitiated) { EpostPDF.lag(e).base64EncodedString() }.value
        try await API.funksjon("last_opp", ["navn": navn, "base64": pdf, "type": "application/pdf",
                                            "beskrivelse": ("E-post fra \(e.avsender)").fikenTrygg])
        await hentet(navn)
    }
}

// MARK: - Visninger

/// Kvittering fra en melding (bilde eller PDF), vist med Hurtigvisning
struct MeldingsbilagVisning: View {
    let m: FunnetMelding
    @State private var url: URL?
    @State private var feil: String?

    var body: some View {
        Group {
            if let url { BilagFilVisning(url: url) }
            else if let feil { ContentUnavailableView("Kunne ikke åpne bilaget", systemImage: "doc.questionmark", description: Text(feil)) }
            else { Venter("Henter kvitteringen fra meldingen") }
        }
        .navigationTitle(m.avsender ?? "Melding")
        .navigationSubtitle([m.chat, kortDato(m.dato)].compactMap { $0 }.joined(separator: " · "))
        .tittelInline()
        .task {
            do {
                let (data, _) = try await API.mottak("fil", ["id": m.id])
                let mappe = VisningsMappe.ny()
                try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
                let fil = mappe.appendingPathComponent(await hurtignavn(m.filnavn ?? "bilag", data: data, type: m.mime ?? ""))
                try data.write(to: fil)
                url = fil
            } catch where erAvbrutt(error) {   // siden ble lukket: hentes neste gang
            } catch { feil = norskFeil(error) }
        }
    }
}

/// Vedlegg fra kasserer-postkassen (hentes direkte fra Gmail når det åpnes)
struct PostVedleggVisning: View {
    let uid: Int
    let indeks: Int
    let navn: String
    @State private var url: URL?
    @State private var feil: String?
    var body: some View {
        Group {
            if let url { BilagFilVisning(url: url) }
            else if let feil { ContentUnavailableView("Kunne ikke åpne vedlegget", systemImage: "doc.questionmark", description: Text(feil)) }
            else { Venter("Henter vedlegget fra kasserer-e-posten") }
        }
        .navigationTitle(navn)
        .tittelInline()
        .task {
            do {
                let (data, _) = try await API.mottak("epost-fil", ["uid": uid, "indeks": indeks])
                let mappe = VisningsMappe.ny()
                try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
                let fil = mappe.appendingPathComponent(await hurtignavn(navn, data: data))
                try data.write(to: fil)
                url = fil
            } catch where erAvbrutt(error) {   // siden ble lukket: hentes neste gang
            } catch { feil = norskFeil(error) }
        }
    }
}

/// 0.19: e-post der vedleggene til sammen er banklinja – utregningen øverst, så hvert vedlegg kan åpnes
struct SamletVedleggVisning: View {
    let p: FunnetPost
    var body: some View {
        List {
            if let f = p.forklaring {
                Section("Slik stemmer det") { Text(f) }
            }
            Section("\(p.vedlegg.count) vedlegg") {
                ForEach(p.vedlegg, id: \.indeks) { v in
                    NavigationLink { PostVedleggVisning(uid: p.uid, indeks: v.indeks, navn: v.filnavn) } label: {
                        Label(v.filnavn, systemImage: "paperclip")
                    }
                }
            }
            Section("E-posten") {
                LabeledContent("Fra", value: p.avsender)
                LabeledContent("Dato", value: kortDato(p.dato))
                if let t = p.tekst, !t.isEmpty { Text(t).textSelection(.enabled) }
            }
        }
        .navigationTitle(p.emne ?? "E-post")
        .tittelInline()
    }
}

/// Setter sammen forsiden (e-posten) og vedleggene (PDF eller bilde) til én PDF med PDFKit
enum SamletPDF {
    static func lag(forside: Data, filer: [(Data, String)]) -> Data {
        let ut = PDFDocument(data: forside) ?? PDFDocument()
        for (data, _) in filer {
            if let dok = PDFDocument(data: data) {
                for i in 0..<dok.pageCount { if let side = dok.page(at: i) { ut.insert(side, at: ut.pageCount) } }
            } else if let bilde = PlattformBilde(data: data), let side = PDFPage(image: bilde) {
                ut.insert(side, at: ut.pageCount)
            }
        }
        return ut.dataRepresentation() ?? forside
    }
}

/// E-post der kvitteringen står i selve teksten
struct EpostVisning: View {
    let e: FunnetEpost
    var body: some View {
        List {
            Section {
                LabeledContent("Fra", value: e.avsender)
                LabeledContent("Dato", value: kortDato(e.dato))
                if let emne = e.emne { LabeledContent("Emne", value: emne) }
            }
            Section { Text(e.tekst ?? "").textSelection(.enabled) }
        }
        .navigationTitle(e.emne ?? "E-post")
        .tittelInline()
    }
}

/// Lager en enkel PDF av en e-post (A4, systemskrift), laget på telefonen – ingen KI-kreditter
enum EpostPDF {
    static func lag(_ e: FunnetEpost) -> Data {
        let side = CGRect(x: 0, y: 0, width: 595, height: 842)
        let marg: CGFloat = 50
        let tekst = NSMutableAttributedString()
        let hode: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.darkGray]
        tekst.append(NSAttributedString(string: "Fra: \(e.avsender)\(e.fra.map { " <\($0)>" } ?? "")\nDato: \(datoTekst(e.dato))\nEmne: \(e.emne ?? "")\n\n", attributes: hode))
        tekst.append(NSAttributedString(string: e.tekst ?? "", attributes: [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.black]))
        let ramme = side.insetBy(dx: marg, dy: marg)
        return UIGraphicsPDFRenderer(bounds: side).pdfData { ctx in
            let lager = NSTextStorage(attributedString: tekst)
            let layout = NSLayoutManager()
            lager.addLayoutManager(layout)
            var ferdig = false
            while !ferdig {
                let boks = NSTextContainer(size: ramme.size)
                layout.addTextContainer(boks)
                let omrade = layout.glyphRange(for: boks)
                ctx.beginPage()
                layout.drawBackground(forGlyphRange: omrade, at: ramme.origin)
                layout.drawGlyphs(forGlyphRange: omrade, at: ramme.origin)
                ferdig = NSMaxRange(omrade) >= layout.numberOfGlyphs || omrade.length == 0
            }
        }
    }
}

/// Midlertidige mapper for bilag som åpnes til visning (ytelse 2026-12-22-yt-regnskap-24). Før fikk hvert åpnet bilag en ny
/// mappe med tilfeldig navn rett i det midlertidige lageret, og ingen ryddet dem. Nå ligger de samlet under «visning»,
/// og det som ble liggende fra forrige gang appen kjørte, fjernes første gang et bilag åpnes.
enum VisningsMappe {
    private static let rot = FileManager.default.temporaryDirectory.appendingPathComponent("visning", isDirectory: true)
    /// Kjøres én gang per oppstart (static let er trådsikker)
    private static let ryddet: Bool = {
        try? FileManager.default.removeItem(at: rot)
        return true
    }()

    static func ny() -> URL {
        _ = ryddet
        return rot.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }
}
