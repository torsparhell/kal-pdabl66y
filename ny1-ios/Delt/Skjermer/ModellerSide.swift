import Felles
import SwiftUI

/// Skjermkortet, modellene og det som skjer på PC-en
struct ModellerSide: View {
    @Bindable var ramme: Ramme
    private var motor: Motor { ramme.motor }
    @State private var apen: String?
    @State private var programmer = false

    var body: some View {
        List {
            if let t = motor.tilstand {
                Section { kort(t) }
                Section("Modeller") { ForEach(rekkefolge(t)) { m in Modellrad(ramme: ramme, modell: m, lastet: t.lastet(m.id), apen: apen == m.id) { withAnimation(.snappy) { apen = apen == m.id ? nil : m.id } } } }
                if !t.ko.isEmpty { Section("Claude venter på tur") { ForEach(t.ko) { korad($0) } } }
                if let l = t.logg.last {
                    Section("Det som skjer") {
                        Button { ramme.gaaTil(.logg) } label: { HStack { Loggrad(l: l); Spacer(minLength: 4); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary) }.contentShape(Rectangle()) }.buttonStyle(.plain)
                    }
                }
            }
        }
        .listeGruppert()
        .safeAreaBar(edge: .top) { if !motor.koblet || motor.feil != nil { Toppmeldinger(motor: motor).padding(.horizontal, 16) } }
        .overlay { if motor.tilstand == nil { ContentUnavailableView("Modellene er på PC-en", systemImage: "desktopcomputer", description: Text("De vises her når appen har kontakt.")) } }
        .refreshable { motor.nyttForsok() }
        .navigationTitle("Modeller").tittelInline()
        .toolbar { ToolbarItem(placement: .soyleTopp) { Button("Innstillinger", systemImage: "gearshape") { ramme.gaaTil(.innstillinger) } } }
    }

    /// Lastet først, så de som er her, så de som kan hentes
    private func rekkefolge(_ t: Tilstand) -> [Modell] {
        func vekt(_ m: Modell) -> Int { t.lastet(m.id) != nil ? 0 : m.status == .nedlastet ? 1 : m.status == .lasterNed ? 2 : 3 }
        return t.modeller.enumerated().sorted { (vekt($0.element), $0.offset) < (vekt($1.element), $1.offset) }.map(\.element)
    }

    @ViewBuilder private func kort(_ t: Tilstand) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text("Skjermkortet").font(.headline); Spacer(); Text("\(Norsk.tall(t.gpu.ledig)) av \(Norsk.tall(t.gpu.totalt)) GB ledig").font(.subheadline).foregroundStyle(.secondary) }
            Kortlinje(minne: t.gpu)
            Text("RAM: \(Norsk.tall(t.ram.ledig)) av \(Norsk.tall(t.ram.totalt)) GB ledig").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        DisclosureGroup("Hva som bruker plass", isExpanded: $programmer) {
            ForEach(programliste(t)) { p in Programrad(motor: motor, p: p) { ramme.boble = Boble(tekst: "\(p.navn) lukkes på PC-en", knapp: "Åpne igjen", angre: { [motor] in motor.aapneProgram(p.navn) }) } }
        }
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
        VStack(alignment: .leading, spacing: 2) {
            Text(k.tittel)
            Text(k.grunn ?? (k.status == "kjorer" ? "\(k.ferdig) av \(k.av) ferdig" : k.status == "feilet" ? "Gikk ikke" : "\(k.av) oppgaver")).font(.footnote).foregroundStyle(.secondary)
        }
    }
}

/// Skjermkortet som én linje med navngitte deler. Det ledige er en stiplet ramme.
struct Kortlinje: View {
    let minne: Minne
    private var deler: [(navn: String, gb: Double, farge: Color)] {
        let gronne: [Double] = [1, 0.7, 0.45]
        let m = minne.deler.filter { $0.type == .modell }.enumerated().map { (navn: $0.element.navn, gb: $0.element.gb, farge: Color.accentColor.opacity(gronne[min($0.offset, 2)])) }
        let andre = minne.deler.filter { $0.type != .modell }.reduce(0) { $0 + $1.gb }
        return m + [(navn: "Andre programmer", gb: andre, farge: Color.secondary.opacity(0.5))]
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(deler.indices, id: \.self) { i in RoundedRectangle(cornerRadius: 4).fill(deler[i].farge).frame(width: max(3, (g.size.width - 8) * deler[i].gb / max(1, minne.totalt))) }
                    RoundedRectangle(cornerRadius: 4).strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .frame(height: 18)
            Flyt(mellom: 10) {
                ForEach(deler.indices, id: \.self) { i in
                    HStack(spacing: 5) { Circle().fill(deler[i].farge).frame(width: 8, height: 8); Text("\(deler[i].navn) \(Norsk.tall(deler[i].gb)) GB") }.font(.caption)
                }
                HStack(spacing: 5) { Circle().strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [2, 2])).frame(width: 8, height: 8); Text("Ledig \(Norsk.tall(minne.ledig)) GB") }.font(.caption)
            }
        }
        .accessibilityElement(children: .combine)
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
                Text("Skjermkort \(Norsk.tall(p.gpu)) GB, RAM \(Norsk.tall(p.ram)) GB").font(.footnote).foregroundStyle(.secondary)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button(action: trykk) {
                    HStack(spacing: 10) {
                        tegn.frame(width: 18, height: 18)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(modell.navn).font(.headline)
                            Text(under).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                handling.disabled(!motor.koblet)
            }
            if let l = lastet, l.kanFaaMer > 0 {
                HStack { Text("\(Norsk.tall(l.kanFaaMer)) GB er blitt ledig").font(.footnote); Spacer(); Liten("Gi mer plass", "arrow.up.left.and.arrow.down.right") { motor.tilpass(l.id) } }
            }
            if !modell.plass.isEmpty { Text(modell.plass).font(.footnote).foregroundStyle(.secondary) }
            if apen { detaljer }
        }
        .padding(.vertical, 2)
    }
    @ViewBuilder private var tegn: some View {
        if let l = lastet, !l.erKlar { Ring(framdrift: l.framdrift) }
        else if lastet != nil { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
        else if let n = modell.nedlasting { Ring(framdrift: n.prosent / 100) }
        else { Image(systemName: modell.type == .tale ? "waveform" : "circle").foregroundStyle(.tertiary) }
    }
    private var under: String {
        if let l = lastet {
            if !l.erKlar { return Modellstatus.tekst(l).replacingOccurrences(of: l.navn + " ", with: "").sentenceCased }
            return [modell.kort, l.ramGb > 0.1 ? "\(Int(l.prosentPaaKort)) % på kortet" : nil, l.holdLastet ? "holdes lastet" : nil].compactMap { $0 }.joined(separator: ", ")
        }
        if let n = modell.nedlasting { return "Laster ned, \(Int(n.prosent)) %" + (n.mbs > 0 ? ", \(Norsk.tall(n.mbs)) MB/s" : "") }
        return "\(modell.kort), \(Norsk.tall(modell.gb)) GB"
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

    @ViewBuilder private var detaljer: some View {
        Text(modell.anbefaling).font(.subheadline)
        if !modell.kontekstvalg.isEmpty {
            Picker("Hvor lang tekst den husker", selection: Binding(get: { motor.valg.kontekst[modell.id] ?? lastet?.kontekst ?? modell.kontekstvalg.first { $0.id == "vanlig" }?.tokens ?? modell.kontekstvalg[0].tokens }, set: { motor.valg.kontekst[modell.id] = $0 })) {
                ForEach(modell.kontekstvalg) { k in Text("\(k.id.sentenceCased), \(Norsk.tall(k.gb)) GB").tag(k.tokens) }
            }
            .font(.subheadline)
            if let l = lastet, let v = motor.valg.kontekst[modell.id], v != l.kontekst { Liten("Bruk nå", "arrow.clockwise") { motor.lastInn(modell.id, kontekst: v) } }
        }
        if let l = lastet {
            Toggle("Hold lastet", isOn: Binding(get: { l.holdLastet }, set: { motor.hold(l.id, $0) })).font(.subheadline)
            if l.type == .tekst { Toggle("Skriv til denne", isOn: Binding(get: { motor.mottaker?.id == l.id }, set: { motor.valg.skrivTil = $0 ? l.id : nil })).font(.subheadline) }
        } else if modell.status == .nedlastet {
            Liten("Slett fra PC-en", "trash") {
                motor.slettModell(modell.id)
                ramme.boble = Boble(tekst: "\(modell.navn) er slettet fra PC-en", angre: { [motor, id = modell.id] in motor.angreSlettModell(id) })
            }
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
                if let d = l.dato { Text(d, format: .dateTime.weekday().hour().minute().locale(Locale(identifier: "nb_NO"))) }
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
            .listeGruppert().refreshable { motor.nyttForsok() }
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
                    Toggle("Tilpass modellene av seg selv", isOn: Binding(get: { i.tilpass }, set: { motor.sett(tilpass: $0) }))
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
        .navigationTitle("Innstillinger").tittelInline()
        .sheet(isPresented: $loggInn) { LoggInnArk { konto = Konto.innlogging.innloggetSom } }
    }
}
