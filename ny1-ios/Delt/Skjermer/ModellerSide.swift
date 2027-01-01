import Felles
import SwiftUI

/// Skjermkortet, minnet, modellene og det som skjer på PC-en. Huk av én eller flere, se om de får plass, og last dem inn med én knapp.
struct ModellerSide: View {
    @Bindable var ramme: Ramme
    private var motor: Motor { ramme.motor }
    @State private var apen: String?
    @State private var programmer = false
    @State private var visUsensurerte = false

    var body: some View {
        List {
            if !motor.koblet { Section { Toppmeldinger(motor: motor).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) } }
            if let t = motor.tilstand {
                if t.kanVelge {
                    Section {
                        Picker("Modus", selection: Binding(get: { motor.valg.automatisk }, set: { motor.settAutomatisk($0) })) { Text("Manuell").tag(false); Text("Automatisk").tag(true) }
                            .pickerStyle(.segmented).labelsHidden()
                    } footer: { Text(motor.valg.automatisk ? "PC-en velger den beste modellen og om den kjører på PC-en eller Mac-en." : "Du velger modellene selv.") }
                }
                Section { kort(t) }
                Section {
                    ForEach(rekkefolge(t).filter { !$0.bareInkognito }) { rad($0, t) }
                } header: { Text("Modeller") } footer: { if motor.kanVelgeFlere { Text("Huk av for å se om den får plass. Ta bort haken for å laste ut.") } }
                usensurerte(t)
                if !t.ko.isEmpty { Section("Claude venter på tur") { ForEach(t.ko) { korad($0) } } }
                if let l = t.logg.last {
                    Section("Det som skjer") {
                        Button { ramme.gaaTil(.logg) } label: { HStack { Loggrad(l: l); Spacer(minLength: 4); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary) }.contentShape(Rectangle()) }.buttonStyle(.plain)
                    }
                }
            }
        }
        .listeGruppert()
        .overlay { if motor.tilstand == nil { ContentUnavailableView("Modellene er på PC-en", systemImage: "desktopcomputer", description: Text("De vises her når appen har kontakt.")) } }
        .refreshable { motor.nyttForsok() }
        .safeAreaBar(edge: .bottom) { if motor.kanVelgeFlere { Valglinje(motor: motor) } }
        .scrollEdgeEffectHidden(true, for: .bottom)
        .fastTopp(gruppert: true)
        .feilOverst(motor, Self.egenSide)
        .animation(.snappy, value: motor.huk)
        .sensoryFeedback(.selection, trigger: motor.huk)
        .onAppear { motor.serModeller = true }
        .onDisappear { motor.serModeller = false }
        .navigationTitle("Modeller").tittelInline()
        .toolbar { ToolbarItem(placement: .soyleTopp) { Button("Innstillinger", systemImage: "gearshape") { ramme.gaaTil(.innstillinger) } } }
    }

    /// På Mac er dette feltet til høyre i vinduet, som alt viser den i midten
    private static var egenSide: Bool {
        #if os(macOS)
        false
        #else
        true
        #endif
    }

    private func rad(_ m: Modell, _ t: Tilstand) -> some View {
        Modellrad(ramme: ramme, modell: m, lastet: t.lastet(m.id), apen: apen == m.id) { withAnimation(.snappy) { apen = apen == m.id ? nil : m.id } }
    }
    /// Egen gruppe nederst, lukket til han åpner den. Kan ikke PC-en inkognito, finnes de ikke her.
    @ViewBuilder private func usensurerte(_ t: Tilstand) -> some View {
        let alle = motor.harInkognito ? rekkefolge(t).filter(\.bareInkognito) : []
        if !alle.isEmpty {
            Section {
                Button { withAnimation(.snappy) { visUsensurerte.toggle() } } label: {
                    HStack {
                        Label("Usensurerte", systemImage: "eyeglasses").font(.headline)
                        Spacer()
                        Text("\(alle.count)").foregroundStyle(.secondary)
                        Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary).rotationEffect(.degrees(visUsensurerte ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // En som er i bruk eller huket av, synes alltid
                ForEach(alle.filter { visUsensurerte || t.lastet($0.id) != nil || motor.huket($0.id) || $0.status == .lasterNed }) { rad($0, t) }
            } footer: { Text("Svarer bare i inkognito, uten nett, filer og andre samtaler.") }
        }
    }

    /// De som er på PC-en først. Når man huker av, står radene i ro også når noe er lastet inn.
    private func rekkefolge(_ t: Tilstand) -> [Modell] {
        func vekt(_ m: Modell) -> Int { t.lastet(m.id) != nil ? (motor.kanVelgeFlere ? 1 : 0) : m.status == .nedlastet ? 1 : m.status == .lasterNed ? 2 : 3 }
        return t.modeller.enumerated().sorted { (vekt($0.element), $0.offset) < (vekt($1.element), $1.offset) }.map(\.element)
    }

    @ViewBuilder private func kort(_ t: Tilstand) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Stolpe(motor: motor, navn: "Skjermkort", minne: t.gpu, felt: \.gpu)
            Stolpe(motor: motor, navn: "Minne", minne: t.ram, felt: \.ram)
        }
        .padding(.vertical, 4)
        DisclosureGroup("Programmer som bruker plass", isExpanded: $programmer) {
            ForEach(programliste(t)) { p in Programrad(motor: motor, p: p) { ramme.boble = Boble(tekst: "\(p.navn) lukkes på PC-en", knapp: "Åpne igjen", angre: { [motor] in motor.aapneProgram(p.navn) }) } }
        }
        .font(.subheadline)
    }
    struct Program: Identifiable { var id: String { navn }; var navn: String; var gpu = 0.0; var ram = 0.0; var kanLukkes = false; var lukking: String?; var merknad: String? }
    private func programliste(_ t: Tilstand) -> [Program] {
        var p: [String: Program] = [:]
        for (deler, erGpu) in [(t.gpu.deler, true), (t.ram.deler, false)] {
            for d in deler where d.type != .modell {
                var x = p[d.navn] ?? Program(navn: d.navn)
                if erGpu { x.gpu += d.gb } else { x.ram += d.gb }
                x.kanLukkes = x.kanLukkes || d.kanLukkes; x.lukking = x.lukking ?? d.lukking; x.merknad = x.merknad ?? d.merknad
                p[d.navn] = x
            }
        }
        return p.values.sorted { ($0.gpu, $0.ram, $1.navn) > ($1.gpu, $1.ram, $0.navn) }
    }
    private func korad(_ k: Koelement) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(k.tittel)
            if k.av > 0, k.status == "kjorer" {
                ProgressView(value: Double(k.ferdig) / Double(k.av)).accessibilityLabel("\(k.ferdig) av \(k.av) ferdig")
            }
            Text(k.grunn ?? (k.status == "kjorer" ? "\(k.ferdig) av \(k.av) ferdig" : k.status == "feilet" ? "Gikk ikke" : k.status == "venter" ? "Venter på tur" : "\(k.av) oppgaver")).font(.footnote).foregroundStyle(.secondary)
        }
    }
}

/// Skjermkortet eller minnet som én stolpe. Det som er lastet, er helfarget. Det som er huket av, er stripet, og det som skal ut, er borte.
struct Stolpe: View {
    let motor: Motor
    let navn: String
    let minne: Minne
    let felt: KeyPath<Proev.Plass, Proev.Tall>

    private enum Slag: Equatable { case lastet, plan, annet, ledig, arbeid(Bool) }
    private struct Del: Identifiable { var id: String; var navn: String; var gb: Double; var slag: Slag; var styrke = 1.0 }

    private var plan: Proev? { motor.plassen }
    private var mangler: Bool { (plan?.samlet[keyPath: felt].mangler ?? 0) > 0 && !motor.huk.inn.isEmpty }
    private var deler: [Del] {
        let styrker = [1, 0.75, 0.55]
        var ut = minne.deler.filter { $0.type == .modell && !(plan != nil && motor.huk.ut.contains($0.modell ?? "")) }.enumerated()
            .flatMap { nr, d in delt(Del(id: d.id, navn: d.navn, gb: d.gb, slag: .lastet, styrke: styrker[min(nr, 2)]), d.modell) }
        let andre = minne.deler.filter { $0.type != .modell }.reduce(0) { $0 + $1.gb }
        if andre > 0.04 { ut.append(Del(id: "andre", navn: "Andre", gb: andre, slag: .annet)) }
        let ledig = plan.map { max(0, $0.samlet[keyPath: felt].ledig) } ?? minne.ledig
        let inn = motor.huk.inn.compactMap { id in plan?.plass(id).map { Del(id: "plan" + id, navn: motor.navn([id]), gb: $0[keyPath: felt].bruker, slag: .plan) } }.filter { $0.gb > 0.04 }
        ut += inn.flatMap { delt($0, String($0.id.dropFirst(4))) }
        let rest = ledig - inn.reduce(0) { $0 + $1.gb }
        if rest > 0.04 { ut.append(Del(id: "ledig", navn: "Ledig", gb: rest, slag: .ledig)) }
        return ut
    }

    /// Bare på skjermkortet: det av modellen som er arbeidsområde, får sin egen farge
    private func delt(_ d: Del, _ modell: String?) -> [Del] {
        guard felt == \Proev.Plass.gpu, let modell, let a = motor.arbeidsomraade(modell) else { return [d] }
        let kort = d.slag == .plan && mangler ? (plan?.samlet[keyPath: felt].mangler ?? 0) : 0
        let gb = min(a.gb, d.gb) - kort
        var hel = d
        hel.gb = d.gb - min(a.gb, d.gb)
        if gb <= 0.04 || hel.gb <= 0.04 { return [d] }
        return [hel, Del(id: d.id + "a", navn: "Arbeid", gb: gb, slag: .arbeid(a.godt && kort == 0))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(navn).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                hoyre.font(.footnote)
            }
            GeometryReader { g in
                let d = deler, sum = max(0.1, d.reduce(0) { $0 + $1.gb }), plass = g.size.width - CGFloat(max(0, d.count - 1)) * 2
                HStack(spacing: 2) { ForEach(d) { x in felt(x).frame(width: max(2, plass * x.gb / sum)) } }
            }
            .frame(height: 26)
            if felt == \Proev.Plass.gpu, let id = motor.huk.inn.first ?? motor.mottaker?.id, let a = motor.arbeidsomraade(id) {
                let kort = !motor.huk.inn.isEmpty && mangler
                Label(kort ? "Arbeidsområdet får ikke plass, mangler \(Norsk.tall(plan?.samlet[keyPath: felt].mangler ?? 0)) GB" : a.tekst,
                      systemImage: a.godt && !kort ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(a.godt && !kort ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(navn + ". " + deler.map { "\($0.navn) \(Norsk.tall($0.gb)) GB\($0.slag == .plan ? ", huket av" : "")" }.joined(separator: ". "))
    }
    @ViewBuilder private var hoyre: some View {
        if let p = plan, !motor.huk.inn.isEmpty {
            let x = p.samlet[keyPath: felt]
            HStack(spacing: 5) {
                if mangler { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                Text("krever **\(Norsk.tall(x.krever))**, ledig **\(Norsk.tall(x.ledig))** GB")
            }
        } else {
            Text("\(Norsk.tall(plan.map { $0.samlet[keyPath: felt].ledig } ?? minne.ledig)) av \(Norsk.tall(minne.totalt)) GB ledig").foregroundStyle(.secondary)
        }
    }
    private func felt(_ x: Del) -> some View {
        let form = RoundedRectangle(cornerRadius: 5, style: .continuous)
        return ZStack {
            switch x.slag {
            case .lastet: form.fill(Color.accentColor.opacity(x.styrke))
            case .plan: Striper(farge: mangler ? .orange : .accentColor).clipShape(form); form.strokeBorder(mangler ? Color.orange : Color.accentColor, lineWidth: 1.5)
            case .annet: form.fill(Color.secondary.opacity(0.3))
            case .arbeid(true): form.fill(Color.accentColor.opacity(0.35))
            case .arbeid(false): Striper(farge: .orange).clipShape(form); form.strokeBorder(Color.orange, lineWidth: 1.5)
            case .ledig: form.strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            // Navn og tall når det er plass, ellers bare tallet, ellers ingenting
            ViewThatFits(in: .horizontal) {
                merke("\(x.navn) \(Norsk.tall(x.gb))", x.slag)
                merke(Norsk.tall(x.gb), x.slag)
                Color.clear.frame(width: 0, height: 0)
            }
        }
    }
    private func merke(_ t: String, _ s: Slag) -> some View {
        Text(t).font(.caption.weight(.semibold)).monospacedDigit().fixedSize().padding(.horizontal, 5).padding(.vertical, 1)
            .foregroundStyle(s == .lastet ? AnyShapeStyle(.white) : s == .ledig ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
            .background { if s == .plan { Capsule().fill(.background) } }
            .padding(.horizontal, 2)
    }
}

private struct Striper: View {
    let farge: Color
    var body: some View {
        Canvas { c, s in
            c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(farge.opacity(0.15)))
            var p = Path()
            for x in stride(from: -s.height, to: s.width, by: 9) { p.move(to: CGPoint(x: x, y: s.height)); p.addLine(to: CGPoint(x: x + s.height, y: 0)) }
            c.stroke(p, with: .color(farge.opacity(0.7)), lineWidth: 3.5)
        }
    }
}

/// Nederst når noe er huket av: om det får plass, og én knapp som sier hele handlingen
private struct Valglinje: View {
    let motor: Motor
    var body: some View {
        if let f = motor.lasterFlere {
            ramme {
                HStack(spacing: 12) {
                    Ring(framdrift: f.id.flatMap { id in f.steg == "laster-ned" ? motor.tilstand?.modell(id)?.nedlasting.map { $0.prosent / 100 } : motor.tilstand?.lastet(id)?.framdrift }).frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(f.id == nil && f.steg == "laster-ut" ? "Venter på tur" : (["laster-ned": "Laster ned", "laster-ut": "Laster ut", "laster-inn": "Laster inn"][f.steg] ?? "Gjør klar") + (f.id.map { " " + motor.navn([$0]) } ?? "")).font(.subheadline.weight(.semibold))
                        if f.ferdig.count + f.igjen.count > 1 { Text("\(f.ferdig.count) av \(f.ferdig.count + f.igjen.count) er klare").font(.footnote).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 0)
                    Liten("Stopp", "stop.fill") { motor.avbrytFlere() }
                }
            }
        } else if !motor.huk.tomt {
            let l = motor.plasslinje
            ramme {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if motor.plassen != nil || l.advarsel { Image(systemName: l.advarsel ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").foregroundStyle(l.advarsel ? AnyShapeStyle(.orange) : AnyShapeStyle(.tint)) }
                        Text(l.tekst).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.subheadline)
                    Button { motor.lastValgte() } label: {
                        HStack(spacing: 8) {
                            if motor.senderUtvalg { Ring().frame(width: 18, height: 18) }
                            Text(motor.utvalgsknapp).font(.headline).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .buttonStyle(.borderedProminent).disabled(motor.plassen?.kanLastes != true || motor.senderUtvalg || !motor.koblet)
                }
            }
        }
    }
    private func ramme<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        v().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 10).frame(maxWidth: 720).modifier(FastBunn())
    }
}

private struct Programrad: View {
    let motor: Motor
    let p: ModellerSide.Program
    let lukket: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(p.navn)
                Text("Skjermkort \(Norsk.tall(p.gpu)) GB, minne \(Norsk.tall(p.ram)) GB").font(.footnote).foregroundStyle(.secondary)
                if p.lukking == "lukket-seg-ikke" { Text("Lukket seg ikke. Må lukkes på PC-en.").font(.footnote).foregroundStyle(.orange) }
                else if let m = p.merknad { Text(m).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            if p.lukking == "lukker" { Ring().frame(width: 20, height: 20) }
            else if p.kanLukkes, p.lukking == nil {
                Button { motor.lukkProgram(p.navn); lukket() } label: { Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Lukk \(p.navn)").disabled(!motor.koblet)
            }
        }
    }
}

struct Modellrad: View {
    let ramme: Ramme
    let modell: Modell
    let lastet: LastetModell?
    let apen: Bool
    let trykk: () -> Void
    private var motor: Motor { ramme.motor }

    /// Eldre tjeneste på PC-en: knappene per modell i stedet for avhuking
    private var hukes: Bool { motor.kanVelgeFlere }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                if hukes, modell.type == .bilde, motor.ink == nil || modell.inkognito { bildevalg } else if hukes, modell.type != .bilde { avhuking } else { tegn.frame(width: 18, height: 18).padding(.trailing, 6) }
                Button(action: trykk) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(modell.navn).font(.headline).fixedSize(horizontal: false, vertical: true)
                            if modell.type == .bilde { Label("Bilde", systemImage: "photo").labelStyle(.titleAndIcon).font(.caption.weight(.medium)).foregroundStyle(.tint).fixedSize() }
                            Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary).rotationEffect(.degrees(apen ? 180 : 0))
                        }
                        Text(under).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint("Viser mer om modellen")
                if hukes { plass } else { handling.disabled(!motor.koblet) }
            }
            if let l = lastet, l.kanFaaMer > 0 {
                HStack { Text("\(Norsk.tall(l.kanFaaMer)) GB er blitt ledig").font(.footnote); Spacer(); Liten("Gi mer plass", "arrow.up.left.and.arrow.down.right") { motor.tilpass(l.id) } }
            }
            if modell.bareInkognito, lastet?.erKlar == true { Liten("Ny inkognito", "eyeglasses") { ramme.nyInkognito() }.disabled(!motor.koblet) }
            if apen { detaljer }
        }
        .padding(.vertical, hukes ? 0 : 2)
    }
    private var avhuking: some View {
        let paa = motor.huket(modell.id), jobber = lastet.map { !$0.erKlar } ?? false
        return Button { motor.hukAv(modell.id) } label: {
            Group {
                if jobber || modell.nedlasting != nil { tegn.frame(width: 22, height: 22) }
                else { Image(systemName: paa ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(paa ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)) }
            }
            .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!motor.kanHukes(modell)).padding(.leading, -10)
        .accessibilityLabel(modell.navn).accessibilityValue(paa ? "Huket av" : "Ikke huket av").accessibilityAddTraits(paa ? .isSelected : [])
    }
    /// Bildemodellen lastes ikke inn med huk: den velges, og PC-en laster den når han ber om et bilde
    private var bildevalg: some View {
        let valgt = motor.erValgt(modell.id)
        return Button { motor.velgModell(modell.id, !valgt) } label: {
            Group {
                if lastet.map({ !$0.erKlar }) ?? false || modell.nedlasting != nil { tegn.frame(width: 22, height: 22) }
                else { Image(systemName: valgt ? "checkmark.circle.fill" : "photo").font(.title2).foregroundStyle(valgt ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)) }
            }
            .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(modell.status != .nedlastet).padding(.leading, -10)
        .accessibilityLabel("Lag bilder med \(modell.navn)").accessibilityAddTraits(valgt ? .isSelected : [])
    }
    /// Størrelsen, og ett ord om plassen
    @ViewBuilder private var plass: some View {
        if modell.status == .lasterNed { Liten("Stopp") { motor.avbrytNedlasting(modell.id) } } else {
            VStack(alignment: .trailing, spacing: 1) {
                HStack(spacing: 4) {
                    if modell.status == .ikkeNedlastet { Image(systemName: "arrow.down.circle").accessibilityLabel("Må lastes ned") }
                    // Det den tar på skjermkortet, samme tall som i stolpen. Filstørrelsen står bak trykk på navnet.
                    if let n = lastet?.gpuGb ?? motor.kreverPaaKortet(modell.id) { Text("\(Norsk.tall(n)) GB").monospacedDigit() }
                }
                .font(.subheadline)
                ord.font(.footnote.weight(.medium))
            }
            .fixedSize()
        }
    }
    @ViewBuilder private var ord: some View {
        if let l = lastet {
            if motor.huk.ut.contains(l.id) { Text("Skal ut").foregroundStyle(.secondary) }
            else { Text(["Lastet", "Svarer"][l.status == .svarer ? 1 : 0]).foregroundStyle(.tint).opacity(l.erKlar ? 1 : 0) }
        } else if motor.staarPaaTur(modell.id) { Text("På tur").foregroundStyle(.tint) }
        else {
            switch motor.plassord(modell) {
            case .ja: Text("Får plass").foregroundStyle(.tint)
            case .mangler(let n): Text("Mangler \(Norsk.tall(n))").foregroundStyle(.secondary).accessibilityLabel("Mangler \(Norsk.tall(n)) GB på skjermkortet")
            case .delvis: Text("Delvis").foregroundStyle(.secondary)
            case .lite: Text("Lite minne").foregroundStyle(.secondary)
            case .fullt: Text("Fullt").foregroundStyle(.secondary)
            case .nei: Text("Ikke plass").foregroundStyle(.secondary)
            }
        }
    }
    @ViewBuilder private var tegn: some View {
        if let l = lastet, !l.erKlar { Ring(framdrift: l.framdrift) }
        else if lastet != nil { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
        else if let n = modell.nedlasting { Ring(framdrift: n.prosent / 100) }
        else { Image(systemName: modell.type == .tale ? "waveform" : modell.type == .bilde ? "photo" : "circle").foregroundStyle(.tertiary) }
    }
    /// Én linje: hva den er god til, eller hva som skjer med den akkurat nå
    private var under: String {
        if let l = lastet, !l.erKlar { return Modellstatus.tekst(l).replacingOccurrences(of: l.navn + " ", with: "").sentenceCased }
        if let n = modell.nedlasting { return "Laster ned, \(Int(n.prosent)) % av \(Norsk.tall(modell.gb)) GB" }
        return modell.kort
    }
    @ViewBuilder private var handling: some View {
        if let l = lastet { Liten("Last ut") { motor.lastUt(l.id) }.disabled(!l.erKlar || l.status == .svarer) }
        else if modell.status == .lasterNed { Liten("Stopp") { motor.avbrytNedlasting(modell.id) } }
        else if modell.status == .ikkeNedlastet {
            if modell.iPapirkurv { Liten("Hent tilbake") { motor.angreSlettModell(modell.id) } } else { Liten(modell.delvisNedlastet ? "Last videre" : "Last ned", "arrow.down") { motor.lastNed(modell.id) } }
        } else {
            switch motor.plan(modell) {
            case .inn: Liten("Last inn") { motor.lastInn(modell.id) }
            case .bytt(let b): Liten("Bytt med \(b.count == 1 ? kortnavn(b[0]) : "\(b.count) andre")") { motor.lastInn(modell.id) }
            case .nei(let hvorfor): Text(hvorfor).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.trailing).frame(maxWidth: 130, alignment: .trailing)
            }
        }
    }
    /// «Gemma» av «Gemma 4 12B»
    private func kortnavn(_ id: String) -> String { motor.navn([id]).split(separator: " ").first.map(String.init) ?? id }

    private var fakta: String {
        if let l = lastet, l.erKlar { return "\(Norsk.tall(l.gpuGb)) GB på skjermkortet" + (l.ramGb > 0.05 ? ", \(Norsk.tall(l.ramGb)) GB i minnet" : "") + (l.fart.map { ", \(Norsk.tall($0)) ordbiter/sek" } ?? "") }
        return "Fila er på \(Norsk.tall(modell.gb)) GB" + (modell.nedlasting.flatMap { $0.mbs > 0 ? ", og kommer med \(Norsk.tall($0.mbs)) MB/s" : nil } ?? "")
    }
    @ViewBuilder private var detaljer: some View {
        Text(modell.anbefaling).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        if !modell.plass.isEmpty { Text(modell.plass).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        Text(fakta).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if !modell.kontekstvalg.isEmpty {
            Picker("Hvor lang tekst den husker", selection: Binding(get: { motor.valg.kontekst[modell.id] ?? lastet?.kontekst ?? modell.kontekstvalg.first { $0.id == "vanlig" }?.tokens ?? modell.kontekstvalg[0].tokens }, set: { motor.valg.kontekst[modell.id] = $0; motor.sjekkUtvalg() })) {
                ForEach(modell.kontekstvalg) { k in Text("\(k.id.sentenceCased), \(Norsk.tall(k.gb)) GB").tag(k.tokens) }
            }
            .font(.subheadline)
            if let l = lastet, let v = motor.valg.kontekst[modell.id], v != l.kontekst { Liten("Bruk nå", "arrow.clockwise") { motor.lastInn(modell.id, kontekst: v) } }
        }
        if modell.type == .bilde, modell.status == .nedlastet, motor.ink == nil || modell.inkognito {
            Toggle("Skriv til denne", isOn: Binding(get: { motor.erValgt(modell.id) }, set: { motor.velgModell(modell.id, $0) })).font(.subheadline)
        }
        if let l = lastet {
            Toggle("Hold lastet", isOn: Binding(get: { l.holdLastet }, set: { motor.hold(l.id, $0) })).font(.subheadline)
            if l.type == .tekst, !modell.bareInkognito { Toggle("Skriv til denne", isOn: Binding(get: { motor.mottaker?.id == l.id }, set: { motor.velgModell(l.id, $0) })).font(.subheadline) }
        } else if modell.status == .nedlastet {
            Liten("Slett fra PC-en", "trash") {
                motor.slettModell(modell.id)
                ramme.boble = Boble(tekst: "\(modell.navn) er slettet fra PC-en", angre: { [motor, id = modell.id] in motor.angreSlettModell(id) })
            }
        } else if hukes, modell.status == .ikkeNedlastet {
            if modell.iPapirkurv { Liten("Hent tilbake", "arrow.uturn.backward") { motor.angreSlettModell(modell.id) } }
            else { Liten(modell.delvisNedlastet ? "Last ned resten" : "Bare last ned", "arrow.down") { motor.lastNed(modell.id) } }
        }
    }
}

extension String {
    var sentenceCased: String { String(prefix(1)).uppercased() + String(dropFirst()) }
}

struct Loggrad: View {
    let l: Logglinje
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(l.tekst).font(.subheadline)
            HStack(spacing: 6) {
                if let d = l.dato { Text(Klokke.ukedagTid(d)) }
                Text(["du": "Du", "claude": "Claude"][l.hvem] ?? "Av seg selv")
            }
            .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct LoggSide: View {
    let motor: Motor
    var body: some View {
        List(Array((motor.tilstand?.logg ?? []).reversed().enumerated()), id: \.offset) { _, l in Loggrad(l: l) }
            .listeGruppert().refreshable { motor.nyttForsok() }.fastTopp(gruppert: true).feilOverst(motor)
            .navigationTitle("Det som skjer").tittelInline()
    }
}

struct InnstillingerSide: View {
    @Bindable var ramme: Ramme
    private var motor: Motor { ramme.motor }
    @State private var loggInn = false
    @State private var konto = Konto.innlogging.innloggetSom
    var body: some View {
        Form {
            if let i = motor.tilstand?.innstillinger {
                Section("På PC-en") {
                    Picker("Last ut uten bruk", selection: Binding(get: { i.utlastMin }, set: { motor.sett(utlastMin: $0) })) {
                        Text("Etter 5 minutter").tag(5); Text("Etter 15 minutter").tag(15); Text("Etter 1 time").tag(60); Text("Aldri").tag(0)
                    }
                    if let timer = i.inkognitoTimer {
                        Picker("Slett inkognito", selection: Binding(get: { timer }, set: { motor.sett(inkognitoTimer: $0) })) {
                            Text("Etter 1 time").tag(1); Text("Etter 4 timer").tag(4); Text("Etter 12 timer").tag(12); Text("Etter 24 timer").tag(24)
                        }
                    }
                    Toggle("Tilpass modellene av seg selv", isOn: Binding(get: { i.tilpass }, set: { motor.sett(tilpass: $0) }))
                }
                Section {
                    Button(motor.omstart == nil ? "Start på nytt" : "Starter på nytt", systemImage: "arrow.clockwise") { motor.startPaaNytt() }
                        .disabled(!motor.koblet || motor.omstart != nil || motor.svarerNoen)
                } header: { Text("Lokal KI på PC-en") } footer: {
                    Text(motor.tilstand?.nyUtgave == true ? "En ny utgave ligger klar. Omstarten tar noen sekunder, og modellene lastes ut." : "Tar noen sekunder. Modellene lastes ut, og samtalene blir liggende.")
                }
            }
            Section("Utseende") {
                Picker("Lys og mørk", selection: Binding(get: { motor.valg.modus }, set: { motor.valg.modus = $0 })) {
                    #if os(macOS)
                    Text("Følg Mac-en").tag(Skjermvalg.Modus.automatisk)
                    #else
                    Text("Følg telefonen").tag(Skjermvalg.Modus.automatisk)
                    #endif
                    Text("Lys").tag(Skjermvalg.Modus.lys)
                    Text("Mørk").tag(Skjermvalg.Modus.mork)
                }
            }
            Section {
                NavigationLink(value: Ramme.Side.varsler) { LabeledContent("Varsler", value: motor.valg.varsler ? "På" : "Av") }
                if let n = motor.tilstand?.nettsteder {
                    NavigationLink(value: Ramme.Side.nettsteder) { LabeledContent("Nettsteder", value: "\(n.count)") }
                }
            }
            Section("Tilkobling") {
                if let a = motor.adresse {
                    LabeledContent("PC-en", value: a.host() ?? "")
                    Button("Koble fra", systemImage: "minus.circle") {
                        Tilkobling.lagre(nil); motor.kobleTil(nil)
                        ramme.boble = Boble(tekst: "PC-en er koblet fra", angre: { [motor] in Tilkobling.lagre(a); motor.kobleTil(a) })
                    }
                } else { KobleTil(motor: motor) }
            }
            Section {
                if let konto {
                    LabeledContent("Innlogget", value: konto)
                    Button("Logg ut", systemImage: "rectangle.portrait.and.arrow.right") { Konto.innlogging.loggUt(); self.konto = nil }
                } else { Button("Logg inn", systemImage: "person.crop.circle") { loggInn = true } }
            } header: { Text("Vekking") } footer: { Text("Innloggingen brukes til å vekke PC-en når den sover.") }
        }
        .formStyle(.grouped)
        .fastTopp(gruppert: true)
        .feilOverst(motor)
        .navigationTitle("Innstillinger").tittelInline()
        .sheet(isPresented: $loggInn) { LoggInnArk { konto = Konto.innlogging.innloggetSom } }
    }
}

/// Innstillinger › Nettsteder (Tor 1.1.2027, skisse): domener en usensurert modell leser uten å spørre
struct NettstederSide: View {
    let ramme: Ramme
    private var motor: Motor { ramme.motor }

    var body: some View {
        Form {
            Section {
                let liste = motor.tilstand?.nettsteder ?? []
                if liste.isEmpty {
                    Text("Ingen ennå. Velg «Alltid» når en modell vil lese en side.").foregroundStyle(.secondary)
                }
                ForEach(liste, id: \.self) { d in
                    HStack {
                        Text(d)
                        Spacer()
                        Symbolknapp("Fjern \(d)", "minus.circle") { fjern(d) }
                    }
                }
            } header: { Text("Leses uten å spørre") } footer: { Text("Lange adresser spør likevel.") }
        }
        .formStyle(.grouped)
        .fastTopp(gruppert: true)
        .feilOverst(motor)
        .navigationTitle("Nettsteder").tittelInline()
    }
    private func fjern(_ d: String) {
        motor.endreNettsted(d, fjern: true)
        ramme.boble = Boble(tekst: "\(d) er fjernet", angre: { [motor] in motor.endreNettsted(d, fjern: false) })
    }
}
