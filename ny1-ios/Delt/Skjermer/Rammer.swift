import Felles
import SwiftUI

/// Det skjermene deler: hvor vi er og boblen
@MainActor @Observable
final class Ramme {
    enum Side: Hashable { case samtale, samtaler, modeller, innstillinger, logg, varsler, varslerInk, nettsteder }
    let motor: Motor
    let tale = Taleopptaker()
    let opplesing = Opplesing()
    var sti: [Side] = []
    var boble: Boble?
    var sokStraks = false
    /// «Snakk sammen» er på i samtalen som er framme
    private(set) var snakk: Snakk?
    /// Skrivefeltet skal ha markøren når samtalen går over til skriving
    var skrivStraks = 0
    /// Mac: modellene i feltet til høyre
    var visModeller = false
    /// Mac: sidefeltet med samtalene er skjult til han åpner det (Tor 30.12.2026)
    var visSide = false
    /// Mac: bytte av samtale fra sidefeltet gir en frisk samtaleside
    private(set) var byttet = 0

    init(motor: Motor) {
        self.motor = motor
        if motor.apen != nil { visSamtale() }
    }

    /// Samtalen ligger alltid oppå oversikten, så Tilbake går dit (Tor 27.12.2026)
    func visSamtale() {
        #if os(macOS)
        sti = [.samtale]   // oversikten er sidefeltet
        #else
        sti = [.samtaler, .samtale]
        #endif
    }

    func gaaTil(_ s: Side) {
        #if os(macOS)
        if s == .modeller { visModeller = true; return }
        if s == .samtaler { visSide = true; return }
        #endif
        if sti.last != s { sti.append(s) }
    }
    func aapne(_ id: String) {
        sluttSnakk()
        motor.aapne(id)
        byttet += 1
        visSamtale()
    }
    func snakkSammen() {
        guard snakk == nil, motor.ink == nil else { return }
        if tale.tilstand == .tarOpp { tale.avbryt() }
        opplesing.stopp()
        if sti.last != .samtale { visSamtale() }
        let s = Snakk(motor: motor)
        snakk = s
        motor.velg(tale: true, nySamtale: motor.apen == nil)
        Task { await s.start() }
    }
    /// Samtalen blir stående. Det han har sagt som ikke er sendt, ligger i skrivefeltet.
    func sluttSnakk(skriv: Bool = false) {
        guard let s = snakk else { return }
        snakk = nil
        s.stopp()
        if skriv { skrivStraks += 1 }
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
        case .success(let v):
            motor.utkast.vedlegg.append(v)
            if v.type == .bilde, let m = motor.mottaker, !motor.serBilder(m.id) { boble = Boble(tekst: "\(m.navn) kan ikke se bilder") }
        case .failure(let f): boble = Boble(tekst: (f as? Vedleggsleser.Feil)?.tekst ?? "«\(navn)» lot seg ikke lese.")
        }
    }
    /// Det som ble delt fra en annen app, blir et utkast og sendes med en gang når det har en instruks
    func hentDeling() {
        guard let p = DelPakke.hent() else { return }
        sluttSnakk()
        Task {
            var u = Utkast(tekst: [p.instruks, p.tekst].filter { !$0.isEmpty }.joined(separator: "\n\n"))
            for f in p.filer { if let v = try? Vedleggsleser.les(f.data, navn: f.navn) { u.vedlegg.append(v) } else { boble = Boble(tekst: "«\(f.navn)» lot seg ikke lese.") } }
            motor.nySamtale(p.filer.first?.navn ?? (p.tekst.isEmpty ? "Delt" : p.tekst), u)
            visSamtale()
            if !p.instruks.isEmpty { send(egen: false) }
        }
    }
    /// Gjenoppstiller sist slettet inkognito-samtale og viser den
    /// Inkognito-samtalen som var framme, er borte. Slettet han den selv, kan det angres.
    func inkSlettet() {
        sti.removeAll { $0 == .samtale }
        opplesing.stopp()
        var b = Boble(tekst: "Inkognito-samtalen er slettet")
        if motor.slettetInk != nil { b.angre = { [weak self] in self?.angreSlettInk() } }
        boble = b
    }
    func angreSlettInk() {
        Task { @MainActor in if await motor.angreSlettInk() { visSamtale() } }
    }
    /// `egen`: Tor sendte selv. Det som er delt fra en annen app, går aldri til inkognito av seg selv.
    func send(egen: Bool = true) {
        if egen, let m = motor.tilInkognito, !motor.utkast.tomt {
            Task { if await motor.sendIInkognito(m.id) { boble = nil; visSamtale() } }
            return
        }
        let r = motor.send()
        if r == .sendt || r == .koet { boble = nil; visSamtale() }
    }
    func nyInkognito(fra: String? = nil) { Task { if await motor.nyInk(fra: fra) { visSamtale() } } }
    func aapneInkognito(_ id: String) { Task { if await motor.aapneInk(id) { visSamtale() } } }
    func gaa(_ i: Inngang) {
        if motor.ink != nil { hjem() }   // widget, Siri og Kontrollsenter går aldri inn i inkognito
        switch i {
        case .skriv: hjem()
        case .snakk: snakkSammen()
        case .modeller: gaaTil(.modeller)
        case .del: hentDeling()
        }
    }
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
            .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// Feil og varsler fra PC-en står fast øverst på hver side til han lukker dem, også når han har rullet (Tor 1.1.2027)
private struct FeilOverst: ViewModifier {
    let motor: Motor
    let paa: Bool
    func body(content: Content) -> some View {
        content.safeAreaBar(edge: .top) {
            if paa, motor.feil != nil {
                FeilBanner(motor: motor).padding(.horizontal, 12).padding(.vertical, 6).frame(maxWidth: 760)
            }
        }
        .animation(.snappy, value: motor.feil)
    }
}
extension View { func feilOverst(_ motor: Motor, _ paa: Bool = true) -> some View { modifier(FeilOverst(motor: motor, paa: paa)) } }

/// Linja om kontakten med PC-en, øverst i innholdet
struct Toppmeldinger: View {
    let motor: Motor
    var body: some View {
        KontaktLinje(motor: motor).animation(.snappy, value: motor.kontakt)
    }
}

struct LoggInnArk: View {
    var ferdig: () -> Void = {}
    @Environment(\.dismiss) private var lukk
    @State private var epost = UserDefaults.standard.string(forKey: "epost") ?? ""
    @State private var passord = ""
    @State private var jobber = false
    @State private var feil: String?
    /// Riktig passord, men koden fra Proton mangler – også når kontoen har fått tofaktor siden sist (29.12.2026)
    @State private var halv = Konto.innlogging.ventende
    var body: some View {
        NavigationStack {
            Form {
                if let halv {
                    KodeDel(halv, tilbake: { self.halv = nil }) { inne($0) }
                } else {
                    Section { PasskeyDel { inne($0) }.listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }
                    Section {
                        TextField("E-post", text: $epost).textContentType(.username).epostfelt()
                        SecureField("Passord", text: $passord).textContentType(.password).onSubmit(inn)
                    } footer: { Text("Samme konto som i Gjøreliste. Trengs bare for å vekke PC-en.") }
                    if let feil { Text(feil).foregroundStyle(.orange) }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Logg inn").tittelInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt", systemImage: "xmark") { lukk() } }
                if halv == nil {
                    ToolbarItem(placement: .confirmationAction) { Button("Logg inn", systemImage: "checkmark", action: inn).disabled(jobber || epost.isEmpty || passord.isEmpty) }
                }
            }
        }
        .arkstorrelse(420, 340)
    }
    /// Ferdig innlogget: først nå lagres økta
    private func inne(_ okt: SupabaseOkt) {
        Konto.innlogging.lagre(okt)
        UserDefaults.standard.set(okt.email, forKey: "epost")
        passord = ""; lukk(); ferdig()
    }
    private func inn() {
        guard !jobber, !epost.isEmpty, !passord.isEmpty else { return }
        jobber = true; feil = nil
        UserDefaults.standard.set(epost, forKey: "epost")
        Task {
            do {
                halv = try await Konto.innlogging.loggInn(epost: epost, passord: passord)
                passord = ""
                if halv == nil { lukk(); ferdig() }
            } catch { feil = error.localizedDescription }
            jobber = false
        }
    }
}
