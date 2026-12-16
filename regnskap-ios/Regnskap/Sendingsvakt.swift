import Felles
import SwiftUI

// Tor 15.12.2026: «vær sikker da på at hvis det er noe buggy med de linjene om det ikke blir sendt at jeg får ordentlig
// feilmelding på det og mulighet til å sende på nytt, også hvis appen da skulle lukkes eller krasje».
// Serveren (edge regnskap-faktura, «send») skriver hver sending i regnskap_fakturasending: sender → sendt/feil.
// Vakten leser det som er åpent og viser ett banner øverst med Prøv igjen:
// - feil: sendingen feilet (kort norsk tekst i melding, fra serveren eller appen) → Prøv igjen åpner Send faktura for fakturaen
// - opprettet/sender i over 3 min: appen ble lukket midt i → Prøv igjen åpner Send (serveren sender aldri to ganger)
// - sendt, men linjene står fortsatt som ikke fakturert på kurset etter 10 min → Prøv igjen henter kursene på nytt
// Når linjene er borte fra kurset, er sendingen kontrollert og banneret kommer ikke igjen.

@MainActor
final class Sendingsvakt: ObservableObject {
    static let delt = Sendingsvakt()

    struct Rad: Decodable, Identifiable {
        let faktura_id: Int
        let fakturanr: String?
        let kunde: String?
        let status: String
        let melding: String?
        let vf_ider: [Int]
        let alder_sek: Int
        var id: Int { faktura_id }
        var navn: String {
            let nr = (fakturanr?.isEmpty == false) ? "Faktura \(fakturanr!)" : "Fakturaen"
            return (kunde?.isEmpty == false) ? "\(nr) til \(kunde!)" : nr
        }
    }

    enum Handling { case sendIgjen(Int), hentKurs }

    @Published private(set) var tekst: String?
    @Published private(set) var handling: Handling?
    /// Banneret Tor har lukket – kommer igjen neste gang appen åpnes, så lenge saken ikke er løst
    private var lukket: Set<String> = []
    private var gjeldende: String?

    func lukk() {
        if let g = gjeldende { lukket.insert(g) }
        tekst = nil; handling = nil
    }

    func sjekk() async {
        guard let d = try? await API.rpc("regnskap_fakturasending_apne"),
              let rader = try? JSONDecoder().decode([Rad].self, from: d) else { return }
        let kurs = KursModell.delt
        let lastet = kurs.sistHentet != nil
        let ventende = Set(kurs.ventende.map(\.id))
        var funnet: (nokkel: String, tekst: String, handling: Handling)?
        for r in rader {
            switch r.status {
            case "sendt":
                guard lastet else { continue }
                let igjen = r.vf_ider.filter { ventende.contains($0) }.count
                if igjen == 0 {
                    _ = try? await API.rpc("regnskap_fakturasending_kontrollert", ["p_faktura_id": r.faktura_id])
                } else if r.alder_sek > 600, funnet == nil {
                    funnet = ("\(r.id)-sendt",
                              "\(r.navn) er sendt, men \(igjen == 1 ? "1 linje" : "\(igjen) linjer") på kurset står fortsatt som ikke fakturert i Fiken. Prøv igjen henter kursene på nytt.",
                              .hentKurs)
                }
            case "feil":
                if funnet == nil {
                    funnet = ("\(r.id)-feil",
                              "\(r.navn) ble ikke sendt: \(r.melding ?? "ukjent feil"). Prøv igjen åpner Send faktura.",
                              .sendIgjen(r.faktura_id))
                }
            default: // opprettet / sender som har hengt – appen ble lukket eller krasjet midt i
                if funnet == nil {
                    funnet = ("\(r.id)-uvisst",
                              "\(r.navn): uvisst om den ble sendt – appen ble lukket under sendingen. Prøv igjen åpner Send faktura (den sendes ikke to ganger).",
                              .sendIgjen(r.faktura_id))
                }
            }
        }
        guard let f = funnet, !lukket.contains(f.nokkel) else {
            if funnet == nil { tekst = nil; handling = nil; gjeldende = nil }
            return
        }
        if gjeldende != f.nokkel { API.loggFeil(f.tekst, sted: "fakturasending") }
        gjeldende = f.nokkel
        tekst = f.tekst
        handling = f.handling
    }
}

/// Banneret og Send-arket for Prøv igjen – legges øverst i appen (samme plass som de andre feilbannerne)
struct SendingsvaktBanner: ViewModifier {
    @ObservedObject var vakt = Sendingsvakt.delt
    @EnvironmentObject var store: Store
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var disk: GoogleDisk
    @State private var sendKilde: SendFakturaKilde?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if store.feil == nil, let t = vakt.tekst {
                    FeilBanner(tekst: t) {
                        switch vakt.handling {
                        case .sendIgjen(let id): sendKilde = SendFakturaKilde(hva: .faktura(id: id))
                        case .hentKurs:
                            Task {
                                await KursModell.delt.last(web: web, disk: disk, data: store.data)
                                await vakt.sjekk()
                            }
                        case nil: break
                        }
                    } lukk: { vakt.lukk() }
                    .padding(.horizontal, 12).padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: vakt.tekst)
            .sheet(item: $sendKilde, onDismiss: { Task { await vakt.sjekk() } }) { k in
                SendFakturaView(kilde: k, ferdig: {
                    Task { await KursModell.delt.last(web: web, disk: disk, data: store.data) }
                })
                .environmentObject(store).environmentObject(web).arkStorrelse()
            }
            .task { await vakt.sjekk() }
    }
}
