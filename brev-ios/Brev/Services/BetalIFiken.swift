import SwiftUI
import WebKit
import SwiftMail

// «Betal i Fiken» (Tor 7.12.2026: «Slike er veldig viktige at jeg får lagt til i Fiken og betalt med en gang, at de ikke
// blir glemt der. Kan vi bygge Regnskap inn i Brev …» – valgte skisse A: ark inne i Brev, med «Fortsett i Regnskap»).
//
// Føringssiden er Regnskaps egen (felles/Regnskap/BokforView.swift), med all læringen derfra: leverandør, konto,
// tittel, beløp, forfall, KID og hva som er ført på leverandøren før. Brev gir den PDF-en fra e-posten.
// Etter «Registrer og legg til utbetaling» åpnes Fikens egen side for kjøpet, der Tor legger det til utbetaling og
// godkjenner med SMS-koden. Kallene Fiken gjør der logges i fiken_kartlegging, så utbetalingen kan gjøres direkte
// fra appen senere. Status (registrert / sendt til banken / betalt) ligger i regnskap_regninger og vises i kortet;
// Gjøreliste får et gjøremål to dager før forfall hvis regningen ikke er sendt til banken (regnskap_regninger_sjekk).

/// En regning registrert fra Brev (RPC regnskap_regning_status)
struct BrevRegningStatus: Decodable, Hashable {
    let id: String
    let kjop_id: Int?
    let status: String
    let belop: Double?
    let forfall: String?
    let leverandor: String?
}

@MainActor
final class Regninger: ObservableObject {
    static let delt = Regninger()
    @Published private(set) var perMelding: [String: BrevRegningStatus] = [:]

    /// Svarer om oppslaget gikk (usant = vet ikke om regningen alt er registrert)
    @discardableResult
    func hent(_ mid: String) async -> Bool {
        guard API.innlogging.les() != nil,
              let d = try? await API.rpc("regnskap_regning_status", ["p_message_ids": [mid]]),
              let rader = try? JSONDecoder().decode([BrevRegningStatus].self, from: d) else { return false }
        if let r = rader.first { perMelding[mid] = r }
        return true
    }

    func sett(_ mid: String, _ r: BrevRegningStatus) { perMelding[mid] = r }
}

enum BetalIFiken {
    /// Vanlige fakturaer (ikke kontingentfordeling, utlegg med kvitteringer eller e-post du selv har sendt)
    static func gjelder(_ item: MailItem) -> Bool {
        item.info.messageId != nil && !Fiken.erKontingentfordeling(item) && !Fiken.erUtgiftsdekning(item)
            && !Fiken.sendtAvMegTilAndre(item)
    }

    static func mid(_ item: MailItem) -> String { item.info.messageId?.description ?? item.id }

    /// Avsender, emne og tekst – det Regnskaps tolker bruker sammen med PDF-en for å kjenne igjen leverandøren
    static func kontekst(_ item: MailItem) -> String {
        ["Fra: \(item.senderName) <\(item.senderAddress)>", "Emne: \(item.subject)", item.preview ?? ""].joined(separator: "\n")
    }

    /// Fakturaen i e-posten: første PDF, ellers første bilde
    static func fil(_ files: [MessagePart]) -> (navn: String, data: Data, type: String)? {
        func type(_ p: MessagePart) -> String { p.contentType.split(separator: ";").first.map { String($0).trimmingCharacters(in: .whitespaces).lowercased() } ?? "" }
        let pdf = files.first { $0.suggestedFilename.lowercased().hasSuffix(".pdf") || type($0).contains("pdf") }
        let bilde = files.first { type($0).hasPrefix("image/") }
        guard let p = pdf ?? bilde, let d = p.decodedData() else { return nil }
        return (p.suggestedFilename, d, type(p).isEmpty ? "application/pdf" : type(p))
    }
}

/// Raden under Fiken-kortet: «Betal i Fiken», og status til regningen er betalt
struct BetalIFikenRad: View {
    let item: MailItem
    let files: [MessagePart]
    @EnvironmentObject var mail: MailStore
    @ObservedObject private var regninger = Regninger.delt
    @State private var ark = false
    @State private var henter = false
    @State private var feil: String?
    @State private var fil: (navn: String, data: Data, type: String)?
    @State private var betalingsside: Int?

    private var status: BrevRegningStatus? { regninger.perMelding[BetalIFiken.mid(item)] }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch status?.status {
            case "betalt":
                Label("Betalt i Fiken" + (status?.belop.map { " · " + kr($0) } ?? ""), systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
            case "til_bank":
                Label("Lagt til utbetaling" + forfallTekst + " – venter på SMS-godkjenning i Fiken", systemImage: "iphone.badge.exclamationmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Åpne i Fiken") { betalingsside = status?.kjop_id ?? 0 }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            case "registrert":
                Label("Registrert i Fiken" + (status?.belop.map { " · " + kr($0) } ?? "") + " – ikke sendt til banken ennå", systemImage: "exclamationmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                betalKnapp(tekst: "Legg til utbetaling") { betalingsside = status?.kjop_id ?? 0 }
            default:
                betalKnapp(tekst: henter ? "Henter fakturaen" : "Betal i Fiken") { Task { await apne() } }
            }
        }
        // Feil vises i feilbanneret øverst (tjeneste, feilkode) og lagres i app_feil – ikke som rød tekst (gk-brev-1-04)
        .onChange(of: feil) { _, f in
            guard let f else { return }
            mail.actionError = "Betal i Fiken: " + f
            feil = nil
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: BetalIFiken.mid(item)) { await regninger.hent(BetalIFiken.mid(item)) }
        // Registrert på en annen enhet, eller før appen ble startet på nytt: samme merking (fl-brev-01)
        .onChange(of: status?.status, initial: true) { _, s in
            if s != nil { mail.merkLagtIFiken(item) }
        }
        .sheet(isPresented: $ark) {
            if let fil {
                BetalIFikenArk(item: item, fil: fil) { kjop, regning in
                    // Regningen ligger nå i Fiken: «Send til Fiken» skal ikke kunne sende den en gang til (fl-brev-01)
                    mail.merkLagtIFiken(item)
                    regninger.sett(BetalIFiken.mid(item), BrevRegningStatus(id: regning ?? UUID().uuidString, kjop_id: kjop, status: "registrert",
                                                                       belop: nil, forfall: nil, leverandor: nil))
                    Task { await regninger.hent(BetalIFiken.mid(item)) }
                }
                .environmentObject(mail)
            }
        }
        .sheet(item: Binding(get: { betalingsside.map { KjopRef(id: $0) } }, set: { betalingsside = $0?.id })) { k in
            NavigationStack {
                FikenBetalingsside(kjopId: k.id == 0 ? nil : k.id, regningId: status?.id) {
                    Task { await regninger.hent(BetalIFiken.mid(item)) }
                }
            }
        }
        .sensoryFeedback(.success, trigger: status?.status)
    }

    private var forfallTekst: String {
        guard let f = status?.forfall, let d = dag(f) else { return "" }
        return " (forfall " + d.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "nb_NO"))) + ")"
    }

    private func betalKnapp(tekst: String, _ handling: @escaping () -> Void) -> some View {
        Button(action: handling) {
            HStack(spacing: 6) {
                if henter { ProgressView().tint(.white) } else { Image(systemName: "creditcard") }
                Text(tekst).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .disabled(henter)
    }

    /// Finner fakturaen (vedlegget, eller PDF-en bak lenka for fakturaer som nettside) og åpner føringssiden
    private func apne() async {
        feil = nil
        henter = true
        defer { henter = false }
        if FikenLenkefaktura.gjelder(item) {
            do {
                let m = try await mail.message(for: item)
                guard let url = FikenLenkefaktura.lenke(i: m) else { feil = FikenLenkefaktura.Feil.ingenLenke.localizedDescription; return }
                fil = (FikenLenkefaktura.filnavn(item), try await FikenLenkefaktura.delt.pdf(url).data, "application/pdf")
            } catch where KalenderFeil.avbrutt(error) {
                return
            } catch {
                feil = "Fikk ikke hentet PDF-en fra fakturalenka: " + MailStore.describe(error)
                return
            }
        } else {
            var deler = files
            if deler.isEmpty, let m = try? await mail.message(for: item) { deler = m.attachments }
            guard let f = BetalIFiken.fil(deler) else { feil = "Fant ingen PDF i e-posten."; return }
            fil = f
        }
        guard API.innlogging.les() != nil else {
            feil = "Ikke logget inn i gjørelista – Brev bruker den innloggingen mot Fiken. Logg inn i Brev og prøv igjen."
            return
        }
        // Feilet oppslaget da kortet ble vist, viste knappen «Betal i Fiken» også for en regning som alt var
        // registrert – sjekk på nytt før føringssiden åpnes, så den ikke føres to ganger
        let mid = BetalIFiken.mid(item)
        guard await regninger.hent(mid) else {
            feil = "Fikk ikke sjekket om regningen alt er registrert. Prøv igjen."
            return
        }
        guard regninger.perMelding[mid] == nil else { return }
        ark = true
    }
}

private struct KjopRef: Identifiable { let id: Int }

/// Arket: Regnskaps føringsside med fakturaen, så Fikens side for å legge den til utbetaling
struct BetalIFikenArk: View {
    let item: MailItem
    let fil: (navn: String, data: Data, type: String)
    var registrert: (_ kjop: Int?, _ regning: String?) -> Void
    @EnvironmentObject var mail: MailStore
    @StateObject private var store = Store()
    @ObservedObject private var web = FikenWeb.delt
    @Environment(\.dismiss) private var lukk
    @State private var lastet = false
    @State private var kjop: (id: Int?, regning: String?)?
    private let lokalId = UUID().uuidString

    var body: some View {
        NavigationStack {
            Group {
                if let kjop {
                    FikenBetalingsside(kjopId: kjop.id, regningId: kjop.regning, registrertNa: true) {}
                } else if store.data.kontoer.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text(lastet ? "Fikk ikke hentet kontoene fra Fiken." : "Henter leverandører og kontoer fra Fiken")
                            .foregroundStyle(.secondary)
                        if lastet { Button("Prøv igjen") { Task { await store.last() } }.buttonStyle(.bordered) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    BokforView(kilde: .fil(id: lokalId, navn: fil.navn, kontekst: BetalIFiken.kontekst(item)),
                               brev: BrevRegning(messageId: BetalIFiken.mid(item), emne: item.subject,
                                                 ferdig: { id, regning in
                                                     withAnimation(.snappy) { kjop = (id, regning) }
                                                     registrert(id, regning)
                                                 },
                                                 fortsett: fortsettHandling))
                        #if os(macOS)
                        .formStyle(.grouped)
                        #endif
                }
            }
            .toolbar {
                if kjop == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                }
            }
        }
        .environmentObject(store)
        .environmentObject(web)
        .onAppear { FilHenter.registrer(id: lokalId, data: fil.data, navn: fil.navn, type: fil.type) }
        .task {
            await web.synkInformasjonskapsler()
            store.innlogget = API.innlogging.les() != nil
            await store.last()
            lastet = true
        }
        .interactiveDismissDisabled(kjop == nil && !store.data.kontoer.isEmpty)
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 620, minHeight: 680, idealHeight: 760)
        #endif
    }

    /// Bare iPhone har Regnskap-appen; på Mac vises ikke knappen
    private var fortsettHandling: ((Forhandsutfylling) async -> String?)? {
        #if os(iOS)
        return { u in await fortsett(u) }
        #else
        return nil
        #endif
    }

    /// «Fortsett i Regnskap»: fakturaen må ligge i Fiken-innboksen, så Regnskap finner den der
    private func fortsett(_ u: Forhandsutfylling) async -> String? {
        if Fiken.sentDate(item) == nil {
            await mail.sendToFiken(item)
            if Fiken.sentDate(item) == nil {
                let f = mail.actionError ?? "Fakturaen ble ikke sendt til Fiken."
                mail.actionError = nil
                return f
            }
        }
        #if os(iOS)
        guard let url = u.url else { return "Kunne ikke lage lenken til Regnskap." }
        let apnet = await UIApplication.shared.open(url)
        guard apnet else { return "Regnskap-appen er ikke installert på denne telefonen." }
        lukk()
        return nil
        #else
        return "Regnskap finnes bare på iPhone."
        #endif
    }
}

// FikenBetalingsside ligger i felles/Regnskap/FikenBetalingsside.swift (brukes også av Regnskap, 7.12.2026)
