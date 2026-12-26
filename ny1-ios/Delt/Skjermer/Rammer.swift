import Felles
import SwiftUI

/// Det skjermene deler: hvor vi er, boblen og de ferdige jobbene
@MainActor @Observable
final class Ramme {
    enum Side: Hashable { case samtale, samtaler, modeller, snakk, innstillinger, logg }
    let motor: Motor
    let jobber: Jobber
    let tale = Taleopptaker()
    let opplesing = Opplesing()
    var sti: [Side] = []
    var boble: Boble?
    var sokStraks = false
    /// Mac: modellene i feltet til høyre
    var visModeller = true

    init(motor: Motor) {
        self.motor = motor; jobber = Jobber()
        if motor.apen != nil { sti = [.samtale] }
    }

    func gaaTil(_ s: Side) {
        #if os(macOS)
        if s == .modeller { visModeller = true; return }
        #endif
        if sti.last != s { sti.append(s) }
    }
    func aapne(_ id: String) {
        motor.aapne(id)
        sti = [.samtale]
    }
    func hjem() { motor.aapne(nil); sti = [] }
    func slett(_ h: Samtalehode) {
        let s = motor.slett(h.id)
        if motor.apen == nil { sti.removeAll { $0 == .samtale } }
        var b = Boble(tekst: h.tittel.isEmpty ? "Samtalen er slettet" : "«\(h.tittel)» er slettet")
        if let s { b.angre = { [motor] in motor.angreSlett(s) } }
        boble = b
    }
    func leggVed(_ urler: [URL]) {
        Task {
            for u in urler {
                let ok = u.startAccessingSecurityScopedResource()
                defer { if ok { u.stopAccessingSecurityScopedResource() } }
                if Vedleggsleser.erLyd(u.lastPathComponent) {
                    do { try motor.skrivUt(u, navn: u.lastPathComponent, maal: .melding) } catch { boble = Boble(tekst: "«\(u.lastPathComponent)» lot seg ikke lese.") }
                } else if let d = try? Data(contentsOf: u) { await leggVed(d, u.lastPathComponent) }
            }
        }
    }
    func leggVed(_ d: Data, _ navn: String) async {
        let r = await Task.detached { Result { try Vedleggsleser.les(d, navn: navn) } }.value
        switch r {
        case .success(let v): motor.utkast.vedlegg.append(v)
        case .failure(let f): boble = Boble(tekst: (f as? Vedleggsleser.Feil)?.tekst ?? "«\(navn)» lot seg ikke lese.")
        }
    }
    /// Det som ble delt fra en annen app, blir et utkast og sendes med en gang når det har en instruks
    func hentDeling() {
        guard let p = DelPakke.hent() else { return }
        Task {
            var u = Utkast(tekst: [p.instruks, p.tekst].filter { !$0.isEmpty }.joined(separator: "\n\n"))
            for f in p.filer { if let v = try? Vedleggsleser.les(f.data, navn: f.navn) { u.vedlegg.append(v) } else { boble = Boble(tekst: "«\(f.navn)» lot seg ikke lese.") } }
            motor.nySamtale(p.filer.first?.navn ?? (p.tekst.isEmpty ? "Delt" : p.tekst), u)
            sti = [.samtale]
            if !p.instruks.isEmpty { send() }
        }
    }
    func send() {
        let r = motor.send()
        if r == .sendt { sti = [.samtale] }
    }
    func nyInkognito(fra: String? = nil) { Task { if await motor.nyInk(fra: fra) { sti = [.samtale] } } }
    func aapneInkognito(_ id: String) { Task { if await motor.aapneInk(id) { sti = [.samtale] } } }
    func gaa(_ i: Inngang) {
        if motor.ink != nil { hjem() }   // widget, Siri og Kontrollsenter går aldri inn i inkognito
        switch i {
        case .skriv: hjem()
        case .snakk: if sti.last != .snakk { gaaTil(.snakk) }
        case .modeller: gaaTil(.modeller)
        case .del: hentDeling()
        }
    }
}

/// De ferdige jobbene og Tors egne. Egne følger med mellom iPhone og Mac.
@MainActor @Observable
final class Jobber {
    private(set) var egne: [Jobb] = []
    @ObservationIgnored private let ring = SynketNokkelring(tjeneste: "no.sparhell.ny1.jobber")
    init() { les() }
    func les() { egne = ring.les("egne").flatMap { try? JSONDecoder().decode([Jobb].self, from: $0) } ?? egne }
    /// Egne først, så de ferdige
    var alle: [Jobb] { egne + Jobb.ferdige.filter { f in !egne.contains { $0.id == f.id } } }
    func lagre(_ j: Jobb) {
        var j = j
        j.egen = true
        if let i = egne.firstIndex(where: { $0.id == j.id }) { egne[i] = j } else { egne.insert(j, at: 0) }
        skriv()
    }
    /// En endret ferdig jobb går tilbake til slik den var
    func slett(_ id: String) { egne.removeAll { $0.id == id }; skriv() }
    private func skriv() { ring.lagre(try? JSONEncoder().encode(egne), "egne") }
}

/// Linja øverst når PC-en ikke er med. Sier hvorfor, og har én knapp når det finnes noe å gjøre.
struct KontaktLinje: View {
    let motor: Motor
    @Environment(\.openURL) private var aapne
    @State private var loggInn = false
    var body: some View {
        Group {
            switch motor.kontakt {
            case .koblet, .ikkeKoblet: EmptyView()
            case .kobler where !motor.vekker: linje("Kobler til PC-en", ring: true)
            default: borte
            }
        }
        .sheet(isPresented: $loggInn) { LoggInnArk { motor.vekk() } }
    }
    @ViewBuilder private var borte: some View {
        if motor.vekker { linje("Vekker PC-en", "Det kan ta opptil tre minutter.", ring: true) }
        else if case .borte(let b) = motor.kontakt {
            if motor.vekking == .vaaknetIkke, b == .pcSvarerIkke {
                linje("Våknet ikke", "Signalet er sendt hjem, og PC-en er prøvd i tre minutter.") { Liten("Prøv igjen", "power", vekk) }
            } else if b == .pcSvarerIkke {
                linje("PC-en svarer ikke", "Den sover kanskje.") { if motor.vekkekall != nil { Liten("Vekk PC-en", "power", vekk) } }
            } else if b == .tailscaleAv {
                linje("Tailscale er av", "Slå det på, så finner appen PC-en.") {
                    #if os(iOS)
                    Liten("Åpne Tailscale", nil) { aapne(URL(string: "tailscale://")!) }
                    #endif
                }
            } else { linje(b.tekst) { Liten("Prøv igjen", "arrow.clockwise") { motor.nyttForsok() } } }
        }
    }
    private func vekk() { if Konto.innlogging.les() == nil { loggInn = true } else { motor.vekk() } }
    private func linje(_ t: String, _ u: String? = nil, ring: Bool = false) -> some View { linje(t, u, ring: ring) { EmptyView() } }
    private func linje<K: View>(_ t: String, _ u: String? = nil, ring: Bool = false, @ViewBuilder knapp: () -> K) -> some View {
        HStack(spacing: 12) {
            if ring { Ring().frame(width: 22, height: 22) } else { Image(systemName: "desktopcomputer.trianglebadge.exclamationmark").foregroundStyle(.orange) }
            VStack(alignment: .leading, spacing: 1) {
                Text(t).font(.subheadline.weight(.semibold))
                if let u { Text(u).font(.footnote).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            knapp()
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// Feil: hvilken tjeneste, koden og «Prøv igjen». Lagres i feilloggen av motoren.
struct FeilBanner: View {
    let motor: Motor
    var body: some View {
        if let f = motor.feil {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.tjeneste).font(.subheadline.weight(.semibold))
                    Text(f.tekst).font(.footnote)
                    Text("Feilkode \(f.kode)").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if f.kanProves { Liten("Prøv igjen") { motor.provIgjen() } }
                Button { motor.lukkFeil() } label: { Image(systemName: "xmark").frame(width: 30, height: 30).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Lukk feilen")
            }
            .padding(12)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// Begge linjene øverst på en side
struct Toppmeldinger: View {
    let motor: Motor
    var body: some View {
        VStack(spacing: 8) { KontaktLinje(motor: motor); FeilBanner(motor: motor) }
            .animation(.snappy, value: motor.kontakt).animation(.snappy, value: motor.feil)
    }
}

struct LoggInnArk: View {
    var ferdig: () -> Void = {}
    @Environment(\.dismiss) private var lukk
    @State private var epost = UserDefaults.standard.string(forKey: "epost") ?? ""
    @State private var passord = ""
    @State private var jobber = false
    @State private var feil: String?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("E-post", text: $epost).textContentType(.username).epostfelt()
                    SecureField("Passord", text: $passord).textContentType(.password).onSubmit(inn)
                } footer: { Text("Samme konto som i Gjøreliste. Trengs bare for å vekke PC-en.") }
                if let feil { Text(feil).foregroundStyle(.orange) }
            }
            .formStyle(.grouped)
            .navigationTitle("Logg inn").tittelInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt", systemImage: "xmark") { lukk() } }
                ToolbarItem(placement: .confirmationAction) { Button("Logg inn", systemImage: "checkmark", action: inn).disabled(jobber || epost.isEmpty || passord.isEmpty) }
            }
        }
        .arkstorrelse(420, 260)
    }
    private func inn() {
        guard !jobber, !epost.isEmpty, !passord.isEmpty else { return }
        jobber = true; feil = nil
        UserDefaults.standard.set(epost, forKey: "epost")
        Task {
            do { try await Konto.innlogging.loggInn(epost: epost, passord: passord); passord = ""; lukk(); ferdig() } catch { feil = error.localizedDescription }
            jobber = false
        }
    }
}
