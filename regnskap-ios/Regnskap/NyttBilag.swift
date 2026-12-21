import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// Skisse 6 (Tor 12.12.2026): «Nytt bilag» nederst i søylen i Innboks. Ta bilde, velg fra Bilder eller velg en fil.
// Fila lastes opp til Fiken-innboksen med den samme edge-handlingen som resten av appen bruker (`last_opp`),
// og så åpnes den vanlige kjøpssiden (BokforView) for bilaget. Ingenting føres her.
// Flere filer om gangen, valg B (Tor 21.12.2026): velg flere filer eller bilder (Mac: slipp flere). Etter opplastingen
// kjører maskinsjekken (regnskap_koble) med en gang og henter Fiken-innboksen (regnskap_nye_bilag_sjekk); Haiku leser filene og live foreslår kobling. Én fil åpner
// kjøpssiden som før; flere gir en boble med hva sjekken fant, og bilagene står i Innboks med merkene sine.

/// Lag-ny-knappen i Innboks, med alt den trenger (kamera, bildevelger, filvelger og opplastingen)
@MainActor
struct NyttBilagKnapp: ViewModifier {
    @EnvironmentObject var store: Store
    @State private var visKamera = false
    @State private var visBilder = false
    @State private var visFiler = false
    @State private var bildeValg: [PhotosPickerItem] = []
    @State private var lasterOpp = false
    /// Bilaget som nettopp ble lastet opp – åpner kjøpssiden
    @State private var nytt: Bilag?
    /// Tidsavbrudd under opplasting: det er uvisst om fila kom fram. Banner øverst – aldri «er lastet opp» (feiljakt 2026-12-22-fe-regnskap-02)
    @State private var uvisst: String?
    /// Det «Prøv igjen» i banneret ser etter i Fiken-innboksen (ser bare etter – laster aldri opp på nytt)
    @State private var uvisstSok: UvisstSok?

    private struct UvisstSok {
        let stamme: String
        let fra: Set<Int>
        let ventet: Int
    }

    private static let dato: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "d.M.yyyy"
        return f
    }()

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .soyleBunn) {
                    Menu {
                        #if os(iOS)
                        Button { taBilde() } label: { Label("Ta bilde", systemImage: "camera") }
                        #endif
                        Button { visBilder = true } label: { Label("Velg fra Bilder", systemImage: "photo.on.rectangle") }
                        Button { visFiler = true } label: { Label("Velg filer", systemImage: "folder") }
                    } label: {
                        if lasterOpp { ProgressView() } else { Label("Nytt bilag", systemImage: "camera") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(lasterOpp)
                    .accessibilityLabel(lasterOpp ? "Laster opp bilaget" : "Nytt bilag")
                }
            }
            .photosPicker(isPresented: $visBilder, selection: $bildeValg, maxSelectionCount: 20, matching: .images)
            .onChange(of: bildeValg) { _, valg in
                guard !valg.isEmpty else { return }
                bildeValg = []
                Task { await lastOpp(valg.map { v -> () async throws -> KvitteringFil in { try await KvitteringFil.bilde(v) } }) }
            }
            .fileImporter(isPresented: $visFiler, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { resultat in
                switch resultat {
                case .success(let urler): Task { await lastOpp(urler.map { u -> () async throws -> KvitteringFil in { try KvitteringFil.fil(u) } }) }
                case .failure(let error): store.feil = norskFeil(error)
                }
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $visKamera) {
                KameraVelger { bilde in
                    visKamera = false
                    if let bilde { Task { await lastOpp([{ () async throws -> KvitteringFil in try KvitteringFil.jpeg(bilde) }]) } }
                }
                .ignoresSafeArea()
            }
            #else
            // Mac: slipp PDF-er og bilder hvor som helst i Innboks (flere om gangen)
            .dropDestination(for: URL.self) { filer, _ in
                guard !filer.isEmpty else { return false }
                Task { await lastOpp(filer.map { u -> () async throws -> KvitteringFil in { try KvitteringFil.fil(u) } }) }
                return true
            }
            #endif
            // Samme kjøpsside som når Tor trykker på et bilag i lista
            .navigationDestination(item: $nytt) { b in BokforView(kilde: Kilde.fiken(b)) }
            .feilBanner($uvisst, sted: "nytt-bilag", provIgjen: { Task { await seIgjen() } })
    }

    #if os(iOS)
    private func taBilde() {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            visKamera = true
        } else {
            store.feil = "Kameraet er ikke tilgjengelig på denne enheten."
        }
    }

    #endif

    // MARK: Fila
    // Bilde → JPEG og filvalg står ett sted: KvitteringFil i KvitteringEttersendes.swift (gjennomgang 21.12.2026,
    // gk-regnskap-1-18 – før fantes samme kode i begge filene)

    // MARK: Opplasting

    /// Laster opp til Fiken-innboksen, kjører maskinsjekken og henter Fiken-innboksen, så Haiku leser filene. Én fil: kjøpssiden åpnes som før.
    /// Flere: boblen sier hva sjekken fant.
    private func lastOpp(_ hentere: [() async throws -> KvitteringFil]) async {
        guard !lasterOpp, !hentere.isEmpty else { return }
        lasterOpp = true
        defer { lasterOpp = false }
        // Logisk navn (Tor 11.12.2026). Flere samme dag får et nummer; Haiku-lesingen (innboks-skann) gir dem navn etter innholdet etterpå.
        let stamme = "Kvittering \(Self.dato.string(from: Date()))"
        let fra = Set(store.data.innboks.map(\.document_id))
        var lastet = 0
        var uvisse: [Int] = []
        var feil: [String] = []
        for (n, hent) in hentere.enumerated() {
            let navnStamme = hentere.count == 1 ? stamme : "\(stamme) \(n + 1)"
            do {
                let f = try await hent()
                guard f.data.count <= 15_000_000 else { throw API.Feil(errorDescription: "Fila er for stor (over 15 MB).") }
                _ = try await API.funksjon("last_opp", ["navn": "\(navnStamme).\(f.endelse)", "base64": f.data.base64EncodedString(), "type": f.type])
                lastet += 1
            } catch {
                // Tidsavbrudd: Fiken kan ha tatt imot fila likevel – ikke last opp på nytt (feiljakt 13.12.2026)
                if FikenWeb.uklart(error) || (error as? URLError)?.code == .timedOut { uvisse.append(n + 1) }
                else { feil.append("fil \(n + 1): \(norskFeil(error))") }
            }
        }
        guard lastet > 0 || !uvisse.isEmpty else {
            store.feil = "Fikk ikke lastet opp \(hentere.count == 1 ? "bilaget" : "bilagene"): \(feil.joined(separator: "; "))"
            return
        }
        if lastet == 0 { store.melding = hentere.count == 1 ? "Ser etter bilaget i Fiken-innboksen." : "Ser etter bilagene i Fiken-innboksen." }
        else { store.melding = hentere.count == 1 ? "Lastet opp til Fiken-innboksen. Henter bilaget." : "Laster opp \(hentere.count) bilag. Henter dem." }
        let ventet = lastet + uvisse.count
        await store.oppdaterFraFiken()
        var nye = finnAlle(stamme, ikke: fra)
        if nye.count < ventet {
            // Fiken kan bruke noen sekunder på å vise et nytt bilag: ett forsøk til
            await store.oppdaterFraFiken()
            nye = finnAlle(stamme, ikke: fra)
        }
        // Maskinsjekken med en gang, så leser Haiku og live foreslår (alternativ e, 21.12.2026). Feiler den, går sjekkene som vanlig hver time.
        var kiStartet = false
        do {
            let d = try await API.rpc("regnskap_nye_bilag_sjekk")
            kiStartet = ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["ki"] as? String == "startet"
            await store.last()
            nye = finnAlle(stamme, ikke: fra)
        } catch {
            API.loggFeil("Sjekken etter opplasting feilet: \(norskFeil(error))", sted: "nytt-bilag")
        }
        if !feil.isEmpty { store.feil = "Ikke lastet opp: \(feil.joined(separator: "; "))" }
        // Uvisst etter tidsavbrudd: si det som er sant, og la «Prøv igjen» se etter i Fiken-innboksen en gang til
        let manglerUvisse = !uvisse.isEmpty && nye.count < ventet
        if manglerUvisse {
            uvisstSok = UvisstSok(stamme: stamme, fra: fra, ventet: ventet)
            let hva = hentere.count == 1 ? "bilaget" : "fil " + uvisse.map(String.init).joined(separator: ", ")
            uvisst = "Usikkert om \(hva) kom fram til Fiken (tidsavbrudd). Sjekk Fiken-innboksen før du laster opp på nytt."
        }
        if hentere.count == 1 {
            if let ny = nye.first { nytt = ny }
            else if lastet > 0 { store.melding = "Bilaget er lastet opp til Fiken-innboksen. Dra ned i Innboks for å hente det." }
            else { store.melding = nil }
            return
        }
        guard lastet > 0 else { store.melding = nil; return }
        // Flere: kort boble med hva sjekken fant (skissen 21.12.2026)
        let koblet = nye.filter { $0.bank_linje != nil }.count
        let utlegg = nye.filter { $0.bank_linje == nil && $0.uten_betaling != nil }.count
        let resten = nye.count - koblet - utlegg
        var deler: [String] = []
        if koblet > 0 { deler.append("\(koblet) koblet til banklinjer") }
        if utlegg > 0 { deler.append("\(utlegg) utlegg") }
        if resten > 0 { deler.append("\(resten) trenger deg") }
        let ki = kiStartet ? "Leser dem nå." : ""
        store.melding = "\(lastet) bilag lastet opp\n" + (deler.isEmpty ? ki : deler.joined(separator: " · ") + (ki.isEmpty ? "" : "\n" + ki))
    }

    /// «Prøv igjen» i banneret om uvisst opplasting: henter Fiken-innboksen og ser om bilaget kom fram. Laster ikke opp noe.
    private func seIgjen() async {
        guard let s = uvisstSok, !lasterOpp else { return }
        lasterOpp = true
        defer { lasterOpp = false }
        await store.oppdaterFraFiken()
        let nye = finnAlle(s.stamme, ikke: s.fra)
        if nye.count >= s.ventet {
            uvisstSok = nil
            store.melding = s.ventet == 1 ? "Bilaget kom fram til Fiken-innboksen." : "Alle bilagene kom fram til Fiken-innboksen."
            if s.ventet == 1, let ny = nye.first { nytt = ny }
        } else {
            uvisst = "Fant ikke \(s.ventet == 1 ? "bilaget" : "alle bilagene") i Fiken-innboksen (tidsavbrudd under opplasting). Sjekk i Fiken før du laster opp på nytt."
        }
    }

    /// De nye bilagene i innboksen: de som ikke var der før opplastingen, med navnet vi ga dem (nyeste først)
    private func finnAlle(_ stamme: String, ikke fra: Set<Int>) -> [Bilag] {
        store.data.innboks
            .filter { b in
                !fra.contains(b.document_id) && ((b.navn ?? "").hasPrefix(stamme) || (b.filnavn ?? "").hasPrefix(stamme))
            }
            .sorted { $0.document_id > $1.document_id }
    }
}

#if os(iOS)
/// Systemets kamera (SwiftUI har ikke noe eget). Gir bildet, eller nil når Tor avbryter.
struct KameraVelger: UIViewControllerRepresentable {
    let ferdig: (UIImage?) -> Void

    func makeCoordinator() -> Mottaker { Mottaker(ferdig: ferdig) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let k = UIImagePickerController()
        k.sourceType = .camera
        k.delegate = context.coordinator
        return k
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Mottaker: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let ferdig: (UIImage?) -> Void
        init(ferdig: @escaping (UIImage?) -> Void) { self.ferdig = ferdig }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            ferdig(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            ferdig(nil)
        }
    }
}
#endif
