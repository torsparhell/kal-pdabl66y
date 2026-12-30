import Felles
import SwiftUI

enum Seksjon: String, CaseIterable, Identifiable, Hashable {
    case oversikt, handle, huske, beskjeder, kalender, gjoremal, sparing, julegaver, huset
    var id: String { rawValue }
    var navn: String {
        switch self {
        case .oversikt: "Oversikt"
        case .handle: "Handleliste"
        case .huske: "Huskeliste"
        case .beskjeder: "Beskjeder"
        case .kalender: "Kalender"
        case .gjoremal: "Gjøremål"
        case .sparing: "Sparing"
        case .julegaver: "Julegaver"
        case .huset: "Huset"
        }
    }
    var ikon: String {
        switch self {
        case .oversikt: "square.grid.2x2"
        case .handle: "cart"
        case .huske: "checklist"
        case .beskjeder: "heart"
        case .kalender: "calendar"
        case .gjoremal: "checkmark.circle"
        case .sparing: "chart.line.uptrend.xyaxis"
        case .julegaver: "gift"
        case .huset: "house"
        }
    }
}

struct HovedVindu: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var data: MacData
    @EnvironmentObject var synk: Synk
    @State private var visLogin = false

    var body: some View {
        NavigationSplitView {
            Sidepanel(visLogin: $visLogin)
                .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 280)
        } detail: {
            Group {
                switch synk.valgt ?? .oversikt {
                case .oversikt: OversiktView()
                case .handle: HandleListeView()   // den felles handlelista (felles/Handle), samme side som i Handle og Gjøreliste
                case .huske: ListeView(type: "huske")
                case .beskjeder: BeskjederView()
                case .kalender: KalenderView()
                case .gjoremal: GjoremalView()
                case .sparing: SparingView()
                case .julegaver: JulegaverView()
                case .huset: HusetView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { synk.visNyBeskjed = true } label: { Label("Ny beskjed", systemImage: "square.and.pencil") }
                    .help("Ny beskjed (⇧⌘N)")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { Task { await synk.oppdater(vis: true) } } label: {
                    Label("Oppdater", systemImage: "arrow.clockwise")
                }
                .help("Oppdater (⌘R)")
                .disabled(synk.henter)
            }
        }
        .sheet(isPresented: $synk.visNyBeskjed) { NyBeskjedArk() }
        .sheet(isPresented: $visLogin) { LoginArk() }
        .overlay(alignment: .bottom) { AngreBoble() }
        // Feil vises som banner øverst med tjeneste, feilkode og «Prøv igjen» – ingen popup (designreglene 7b)
        .overlay(alignment: .top) { Feilbanner().frame(maxWidth: 560) }
        .onAppear { if !store.innlogget { visLogin = true } }
        .onChange(of: store.innlogget) { _, inne in
            if inne { Task { await synk.oppdater() } } else { visLogin = true; data.tom(beholdKo: true) }   // «Logg ut» tømmer køen selv (Store.loggUt)
        }
        .task(id: data.melding) {
            guard data.melding != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            data.melding = nil
        }
    }
}

struct Sidepanel: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var data: MacData
    @EnvironmentObject var synk: Synk
    @Binding var visLogin: Bool

    var body: some View {
        List(selection: $synk.valgt) {
            Label(Seksjon.oversikt.navn, systemImage: Seksjon.oversikt.ikon).tag(Seksjon.oversikt)
            Section("Lister") {
                rad(.handle, antall: store.liste.filter { $0.liste == "handle" && !$0.done }.count)
                rad(.huske, antall: store.liste.filter { $0.liste == "huske" && !$0.done && ($0.frist ?? "9") <= Dato.idag }.count)
                rad(.beskjeder, antall: store.beskjeder.filter { $0.sett_at == nil && store.erTilMeg($0) }.count)
                rad(.gjoremal, antall: data.oppgaver.count)
            }
            Section("Hjemme") {
                rad(.kalender, antall: 0)
                rad(.sparing, antall: 0)
                rad(.julegaver, antall: 0)
                rad(.huset, antall: data.lys.filter { $0.state == "on" }.count)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) { bunnlinje }
    }

    private func rad(_ s: Seksjon, antall: Int) -> some View {
        Label(s.navn, systemImage: s.ikon)
            .badge(antall)
            .tag(s)
    }

    @ViewBuilder private var bunnlinje: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !store.innlogget {
                Button { visLogin = true } label: {
                    Label("Logg inn", systemImage: "person.crop.circle.badge.exclamationmark")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.orange)
            } else if let f = store.frakoblet {
                Label("\(f)" + (store.oppdatert.map { " · \($0.formatted(.relative(presentation: .named).locale(Dato.norsk)))" } ?? ""), systemImage: "wifi.slash")
                    .foregroundStyle(.orange)
            } else if let m = data.melding {
                Text(m).foregroundStyle(.secondary)
            } else if synk.henter {
                HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Oppdaterer") }.foregroundStyle(.secondary)
            } else if let o = store.oppdatert {
                Text("Oppdatert " + o.formatted(date: .omitted, time: .shortened)).foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// Liten boble nederst etter sletting, med «Angre» (Tor 1.12.2026)
struct AngreBoble: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var data: MacData
    var body: some View {
        if let o = data.angreOppgave {
            boble("«\(o.t)» er krysset av") { data.angreFullfor() }
        } else if let b = store.angreBeskjed {
            boble("Beskjeden \(b.fra.map { "fra \($0) " } ?? "")er fjernet") { store.angreFjern() }
        } else if let r = store.angreRad {
            boble(Angrebunke.tekst(antall: store.angreBunke.count, siste: r.tekst)) { store.angreSletting() }
        } else if let a = data.angreSparemal {
            boble("Sparemålet «\(a.mal.navn.isEmpty ? "Mål" : a.mal.navn)» er slettet") { Task { await data.angreSlettSparemal() } }
        }
    }

    private func boble(_ tekst: String, angre: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            // Lange navn bryter over flere linjer i stedet for å kuttes (designgjennomgangen 20.12.2026)
            Text(tekst).fixedSize(horizontal: false, vertical: true)
            Button("Angre", action: angre)
                .buttonStyle(.borderless)
                .fontWeight(.semibold)
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.bottom, 18)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

struct LoginArk: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var email = UserDefaults.standard.string(forKey: "email") ?? ""
    @State private var passord = ""
    @State private var busy = false
    @State private var feil: String?
    /// Riktig passord, men koden fra Proton mangler (29.12.2026)
    @State private var halv: HalvInnlogging?

    var body: some View {
        Group {
            if let halv {
                VStack(spacing: 0) {
                    Form { KodeDel(halv, tilbake: { self.halv = nil }) { inne($0) } }
                        .formStyle(.grouped)
                        .frame(height: 280)
                    Button("Senere") { dismiss() }.keyboardShortcut(.cancelAction)
                }
            } else {
                felter
            }
        }
        .padding(24)
        .frame(width: 420)
        // Kontoen er kjent, men økta mangler koden: spør om den med en gang
        .onAppear { if halv == nil { halv = API.shared.venterPaKode } }
    }

    private var felter: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Logg inn på Hjem", systemImage: "house.fill").font(.title2.bold())
            Text("Bruk samme innlogging som i Gjøreliste. Uten innlogging vises ingen lister, beskjeder, sparing eller Home Assistant.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            PasskeyDel { inne($0) }
            Form {
                TextField("E-post", text: $email).textContentType(.username)
                SecureField("Passord", text: $passord).textContentType(.password)
                    .onSubmit { Task { await login() } }
            }
            .formStyle(.columns)
            if let feil { Text(feil).foregroundStyle(.orange) }
            HStack {
                Button("Senere") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("Logg inn") { Task { await login() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(email.isEmpty || passord.isEmpty || busy)
            }
        }
    }

    /// Ferdig innlogget: først nå lagres økta, og køene sendes
    private func inne(_ okt: SupabaseOkt) {
        API.shared.taInn(okt)
        UserDefaults.standard.set(okt.email, forKey: "email")
        passord = ""
        store.innlogget = true
        dismiss()
    }

    private func login() async {
        busy = true
        defer { busy = false }
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        do {
            if let h = try await API.shared.signIn(email: mail, password: passord) { passord = ""; halv = h; return }
            UserDefaults.standard.set(mail, forKey: "email")
            store.innlogget = true
            dismiss()
        } catch {
            feil = hjemFeiltekst(error, innlogging: true)
        }
    }
}

// MARK: - Oversikt

struct OversiktView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var data: MacData
    @EnvironmentObject var synk: Synk

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TimelineView(.everyMinute) { ctx in
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Text(ctx.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Dato.norsk))
                            .font(.system(size: 54, weight: .bold)).monospacedDigit()
                        Text(Dato.overskrift(ctx.date)).font(.title2).foregroundStyle(.secondary)
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
                    VaerBoks()
                    HuskBoks()
                    BeskjedBoks()
                    KalenderBoks()
                    HandleBoks()
                    if !data.oppgaver.isEmpty { GjoremalBoks() }
                    SparingBoks()
                    HusetBoks()
                }
            }
            .padding(20)
        }
        .navigationTitle("Oversikt")
    }
}

/// Felles boks på oversikten: systemets GroupBox med tittel, trykk åpner seksjonen
struct Boks<Innhold: View>: View {
    var tittel: String
    var ikon: String
    var farge: Color = .accentColor
    var seksjon: Seksjon?
    @ViewBuilder var innhold: Innhold
    @EnvironmentObject var synk: Synk

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) { innhold }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
        } label: {
            HStack {
                Label(tittel, systemImage: ikon).font(.headline).foregroundStyle(farge)
                Spacer()
                if let seksjon {
                    Button { synk.valgt = seksjon } label: { Image(systemName: "chevron.right") }
                        .buttonStyle(.borderless)
                        .help("Åpne \(seksjon.navn)")
                        .accessibilityLabel("Åpne \(seksjon.navn)")
                }
            }
        }
    }
}

struct VaerBoks: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Boks(tittel: "Været" + (store.sted?.navn.map { " · \($0)" } ?? ""), ikon: "cloud.sun", farge: .blue) {
            if store.sted == nil {
                Text("Velg posisjon i Innstillinger (⌘,).").foregroundStyle(.secondary)
            } else if let v = store.vaer, let n = VaerHjelp.naa(v) {
                HStack(spacing: 14) {
                    VaerSymbol(kode: n.symbol).font(.system(size: 44))
                    VStack(alignment: .leading) {
                        Text("\(Int(n.temp.rounded()))°").font(.system(size: 40, weight: .light)).monospacedDigit()
                        Text(VaerTjeneste.navn(n.symbol) + VaerHjelp.spenn(v)).foregroundStyle(.secondary)
                    }
                }
                if let varsel = VaerHjelp.varsel(v) {
                    Label(varsel, systemImage: "umbrella.fill").font(.headline).foregroundStyle(.blue)
                }
                HStack(spacing: 0) {
                    ForEach(Array(VaerHjelp.hvert3(v).enumerated()), id: \.element.id) { i, t in
                        VStack(spacing: 4) {
                            Text(i == 0 ? "Nå" : t.tid.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).locale(Dato.norsk)))
                                .font(.caption).foregroundStyle(.secondary)
                            VaerSymbol(kode: t.symbol)
                            Text("\(Int(t.temp.rounded()))°").monospacedDigit()
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            } else if let kode = store.vaerFeil {
                Text("Fikk ikke hentet været (\(kode))").foregroundStyle(.secondary)
                Button("Prøv igjen") { Task { await store.hentVaer(tving: true) } }
            } else {
                HStack { ProgressView().controlSize(.small); Text("Henter været") }
            }
        }
    }
}

struct HuskBoks: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var data: MacData
    var body: some View {
        let huske = store.liste.filter { $0.liste == "huske" && !$0.done && ($0.frist ?? "9") <= Dato.idag }
        let opp = data.oppgaver.filter { ($0.d ?? "9") <= Dato.idag }
        Boks(tittel: "Husk i dag", ikon: "checklist", farge: .orange, seksjon: .huske) {
            if huske.isEmpty && opp.isEmpty { Text("Ingenting å huske i dag.").foregroundStyle(.secondary) }
            ForEach(huske) { r in ListeRadMac(rad: r, visFrist: false) }
            ForEach(opp) { o in
                Toggle(isOn: Binding(get: { false }, set: { if $0 { Task { await data.fullfor(o) } } })) { Text(o.t) }
                    .toggleStyle(.checkbox)
            }
        }
    }
}

struct BeskjedBoks: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Boks(tittel: "Beskjeder", ikon: "heart.fill", farge: .pink, seksjon: .beskjeder) {
            if let b = store.beskjeder.first {
                Text("Fra \(b.fra ?? "?") · \(Dato.naar(b.created_at))").font(.caption).foregroundStyle(.secondary)
                    .onAppear { store.beskjedSynes(b.id, true) }
                    .onDisappear { store.beskjedSynes(b.id, false) }
                    // Ny beskjed øverst mens siden står åpen: uten egen identitet ble onAppear aldri kalt for den nye,
                    // så den ble ikke merket «Sett» før Tor byttet side (kontroll 26.12.2026)
                    .id(b.id)
                if let t = b.tekst, !t.isEmpty { Text(t).font(.title2.weight(.semibold)) }
                if let t = b.tegning, !t.strokes.isEmpty { TegningVisning(tegning: t).equatable().frame(maxHeight: 220) }
            } else {
                Text("Ingen beskjeder.").foregroundStyle(.secondary)
            }
        }
    }
}

struct KalenderBoks: View {
    @EnvironmentObject var data: MacData
    var body: some View {
        let morgen = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        let idag = data.hendelser.filter { $0.gjelder(Date()) }
        let imorgen = data.hendelser.filter { $0.gjelder(morgen) && !$0.nattRest(morgen) }
        Boks(tittel: "Kalender", ikon: "calendar", farge: .red, seksjon: .kalender) {
            if data.kalenderTilgang == false {
                Text("Hjem har ikke tilgang til kalenderen.").foregroundStyle(.secondary)
            } else {
                Text("I dag").font(.subheadline.bold())
                if idag.isEmpty { Text("Ingenting mer i dag.").foregroundStyle(.secondary) }
                ForEach(idag.prefix(5)) { HendelseRad(h: $0) }
                if idag.count > 5 { Text("og \(idag.count - 5) til").foregroundStyle(.secondary) }
                Text("I morgen").font(.subheadline.bold()).padding(.top, 4)
                if imorgen.isEmpty { Text("Ingenting i morgen.").foregroundStyle(.secondary) }
                ForEach(imorgen.prefix(5)) { HendelseRad(h: $0, dag: morgen) }
                if imorgen.count > 5 { Text("og \(imorgen.count - 5) til").foregroundStyle(.secondary) }
            }
        }
    }
}

struct HendelseRad: View {
    var h: Hendelse
    var dag = Date()
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(h.heleDagen(dag) ? "Hele dagen" : (h.starterFor(dag) ? "til " : "") + (h.starterFor(dag) ? h.slutt : h.start).formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Dato.norsk)))
                .monospacedDigit().foregroundStyle(.secondary).frame(width: 78, alignment: .trailing)
            RoundedRectangle(cornerRadius: 2).fill(h.farge).frame(width: 4)
            Text(h.tittel)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct HandleBoks: View {
    @EnvironmentObject var store: Store
    @State private var ny = ""
    var body: some View {
        let h = store.liste.filter { $0.liste == "handle" && !$0.done }.sorted { $0.created_at < $1.created_at }
        Boks(tittel: "Handleliste · \(h.count)", ikon: "cart.fill", farge: .green, seksjon: .handle) {
            if h.isEmpty { Text("Ingenting å handle.").foregroundStyle(.secondary) }
            ForEach(h.prefix(8)) { r in ListeRadMac(rad: r, visFrist: false) }
            if h.count > 8 { Text("og \(h.count - 8) til").foregroundStyle(.secondary) }
            TextField("Legg til vare", text: $ny)
                .textFieldStyle(.roundedBorder)
                .onSubmit { let t = ny; ny = ""; Task { await store.leggTil(t, liste: "handle", frist: nil) } }
        }
    }
}

struct GjoremalBoks: View {
    @EnvironmentObject var data: MacData
    var body: some View {
        Boks(tittel: "Gjøremål", ikon: "checkmark.circle", farge: .indigo, seksjon: .gjoremal) {
            ForEach(data.oppgaver.prefix(6)) { o in OppgaveRad(o: o) }
            if data.oppgaver.count > 6 { Text("og \(data.oppgaver.count - 6) til").foregroundStyle(.secondary) }
        }
    }
}

struct SparingBoks: View {
    @EnvironmentObject var data: MacData
    var body: some View {
        Boks(tittel: "Sparing", ikon: "chart.line.uptrend.xyaxis", farge: .green, seksjon: .sparing) {
            switch data.sparing {
            case .klar(let s):
                Text(Penger.kr(s.total)).font(.system(size: 30, weight: .bold)).monospacedDigit()
                SparingGraf(historikk: s.historikk).frame(height: 70)
                ForEach(data.sparemal.filter { $0.belop > 0 }.prefix(2)) { MalRad(mal: $0) }
            case .feil(let f):
                Text(f).foregroundStyle(.secondary)
                Button("Prøv igjen") { Task { data.sparing = .henter; await data.lastSparing() } }
            default: ProgressView().controlSize(.small)
            }
        }
    }
}

struct HusetBoks: View {
    @EnvironmentObject var data: MacData
    var body: some View {
        Boks(tittel: "Huset", ikon: "house.fill", farge: .yellow, seksjon: .huset) {
            switch data.ha {
            case .klar:
                let pa = data.lys.filter { $0.state == "on" }
                Text(pa.isEmpty ? "Alle lys er av" : "\(pa.count) lys på: " + pa.map(\.navn).joined(separator: ", "))
                HStack {
                    Button("Alle lys av") { Task { await data.alleLysAv() } }.disabled(pa.isEmpty)
                    if let v = data.stovsuger {
                        Button(["cleaning", "returning"].contains(v.state) ? "Send støvsugeren hjem" : "Start støvsugeren") {
                            Task { await data.haKall("vacuum", ["cleaning", "returning"].contains(v.state) ? "return_to_base" : "start", ["entity_id": v.id]) }
                        }
                    }
                }
                if let t = data.tesla, !t.utilgjengelig {
                    Button(t.state == "off" ? "Forvarm bilen" : "Stopp forvarming") {
                        Task { await data.varmBilen(t.state == "off") }
                    }
                }
            case .ikkeOppsatt: Text("Home Assistant er ikke koblet til.").foregroundStyle(.secondary)
            case .feil(let f):
                Text(f).foregroundStyle(.secondary)
                Button("Prøv igjen") { Task { data.ha = .henter; await data.lastHA() } }
            case .henter: ProgressView().controlSize(.small)
            }
        }
    }
}

