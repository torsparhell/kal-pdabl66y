import Felles
import SwiftUI

/// Det som vises i smartflisene akkurat nå, og hvilke fliser som ellers er på veggen
@MainActor
final class SmartNå: ObservableObject {
    static let shared = SmartNå()
    /// Flisa (id) → det den viser
    @Published var viser: [String: FlisType] = [:]
    /// Flisa (id) → hvorfor, med ord
    @Published var grunn: [String: String] = [:]
}

/// Neste vakter, fra Jobb hvis de er delt, ellers fra Tors egen jobbkalender. Virker uten nett.
@MainActor
enum VeggVakter {
    static func neste(_ nå: Date = .now) -> [(start: Date, slutt: Date)] {
        if let v = JobbFraTelefon.shared.deling?.vakter.filter({ $0.slutt > nå }), !v.isEmpty { return v.map { ($0.start, $0.slutt) }.sorted { $0.0 < $1.0 } }
        return kalender(nå).map { ($0.start, $0.end) }
    }

    static func kalender(_ nå: Date) -> [CalEvent] {
        let lager = VeggKalender.shared.lager
        var sett: Set<String> = [], ut: [CalEvent] = []
        for i in 0..<14 {
            guard let dag = Calendar.current.date(byAdding: .day, value: i, to: nå) else { continue }
            for e in lager.events(on: dag) where !e.allDay && e.end > nå && !sett.contains(e.id) {
                guard let k = lager.calendar(e.calendarKey), k.eier == true, JobbNotat.erJobb(k.name) else { continue }
                sett.insert(e.id); ut.append(e)
            }
        }
        return ut.sorted { $0.start < $1.start }
    }
}

extension EnvironmentValues {
    /// Id-en til flisa på veggen (to av samme slag har hver sin)
    @Entry var flisId = ""
    /// Flisa er maksimert
    @Entry var flisStor = false
    /// Tegnet i React Native-veggen, som har sitt eget oppsett
    @Entry var iReactNative = false
}

/// Smartflisa (Tor 28.12.2026): viser den øverste flisa som passer etter reglene. Den viser den ekte flisa, med de samme
/// låsene. Den bytter ikke mens den er maksimert, mens noen rører skjermen, eller mens et ark er oppe.
struct SmartFlis: View {
    let flis: VeggFlis
    @ObservedObject private var nærhet = Naerhet.shared
    @ObservedObject private var vegg = Vegg.shared
    @ObservedObject private var spotify = SpotifyStyrer.shared
    @ObservedObject private var handle = HandleLager.felles
    @ObservedObject private var jobb = JobbFraTelefon.shared
    @EnvironmentObject private var store: Store
    @Environment(\.flisId) private var id
    @Environment(\.flisStor) private var stor
    @Environment(\.iReactNative) private var iRN
    @Environment(\.accessibilityReduceMotion) private var roligere
    @State private var viser: FlisType?
    /// Musikken regnes som i gang til den har vært stille et minutt, så en pause eller et appbytte ikke flytter flisa
    @State private var spilteSist = Date.distantPast

    private var oppsett: SmartOppsett { flis.smart ?? .standard }

    var body: some View {
        ZStack {
            if let viser {
                VeggInnholdAlene(flis: inne(viser)).id(viser).transition(.opacity)
            } else {
                Color(.secondarySystemGroupedBackground).clipShape(.rect(cornerRadius: 28))
            }
        }
        .animation(roligere ? nil : .easeInOut(duration: HjemValg.tall(.smartToning)), value: viser)
        .task {
            while !Task.isCancelled {
                vurder()
                try? await Task.sleep(for: .seconds(HjemValg.tall(.smartSjekk)))
            }
        }
        .task(id: bruker("spotify")) { if bruker("spotify") { await spotify.hold() } }
        .task(id: bruker("jobb")) { if bruker("jobb") { await jobb.hold() } }
        .onChange(of: nærhet.nær) { vurder() }
        .onChange(of: vegg.profil) { vurder(straks: true) }
        .onChange(of: vegg.oppsett) { vurder() }
        .onChange(of: flis.smart) { vurder(straks: true) }
        .onChange(of: spotify.spiller) { if !spotify.spiller { spilteSist = .now }; vurder() }
        .onChange(of: handle.varer.isEmpty) { vurder() }
        .onChange(of: stor) { vurder() }
        .onDisappear { SmartNå.shared.viser[id] = nil; SmartNå.shared.grunn[id] = nil }
    }

    private func bruker(_ f: String) -> Bool { oppsett.regler.contains { $0.flis == f } }

    private func lov(_ navn: String) -> Bool {
        guard let t = FlisType(rawValue: navn), t != .smart, t != .profil else { return false }
        return inne(t).kanVises
    }

    private func vurder(straks: Bool = false) {
        let nå = Date()
        let t = SmartTilstand(nå: nå, vakter: bruker("jobb") ? VeggVakter.neste(nå) : [], spiller: spotify.spiller || nå.timeIntervalSince(spilteSist) < HjemValg.tall(.musikkStille),
                              antall: ["handle": handle.varer.count, "huske": store.liste.filter { $0.liste == "huske" && !$0.done }.count,
                                       "beskjed": store.beskjeder.filter { $0.sett_at == nil }.count])
        let ny = oppsett.velg(t, lov: lov).flatMap(FlisType.init(rawValue:))
        if ny != viser, let viser, lov(viser.rawValue), !straks, stor || flis.full || Berøring.shared.nylig || arkOppe { return }
        if ny != viser { viser = ny }
        if SmartNå.shared.viser[id] != ny { SmartNå.shared.viser[id] = ny }
        // Han skal kunne se hvorfor den viser det den viser
        let grunn = oppsett.regel(t, lov: lov)?.tekst ?? "Ingen av reglene passer nå"
        if SmartNå.shared.grunn[id] != grunn {
            SmartNå.shared.grunn[id] = grunn
            if iRN { RNBro.shared.si(["type": "smart", "id": id, "viser": ny?.rawValue ?? "", "navn": ny?.navn ?? "", "grunn": grunn]) }
        }
    }

    private var arkOppe: Bool {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController?.presentedViewController != nil
    }

    /// Flisa inni, med valgene fra Smartflisa, ellers de samme som flisa har andre steder på veggen
    private func inne(_ t: FlisType) -> VeggFlis {
        var f = flis.inne?.first { $0.type == t } ?? (iRN ? RNBro.shared.flis(t) : Vegg.shared.flis(t)) ?? VeggFlis(type: t, x: 0, y: 0, b: 1, h: 1)
        (f.x, f.y, f.b, f.h) = (flis.x, flis.y, flis.b, flis.h)
        if let v = flis.visTittel { f.visTittel = v }
        return f
    }
}

/// Reglene bak blyanten. Den øverste som passer, vises. Dra i en rad for å flytte den.
struct SmartValg: View {
    @Binding var oppsett: SmartOppsett
    @Binding var inne: [VeggFlis]
    @State private var flisvalg: FlisType?

    /// Flisene som kan stå i en regel
    private static let typer: [FlisType] = FlisType.allCases.filter { $0 != .smart && $0 != .profil }

    var body: some View {
        Section {
            ForEach($oppsett.regler) { $r in rad($r) }
                .onMove { oppsett.regler.move(fromOffsets: $0, toOffset: $1) }
            Menu {
                ForEach(Self.typer) { t in Button(t.navn) { oppsett.regler.append(.ny(t.rawValue)) } }
            } label: { Label("Legg til flis", systemImage: "plus") }
        } header: {
            Text("Den øverste som passer, vises")
        }
        Section {
            HStack {
                Picker("Ellers", selection: $oppsett.ellers) { ForEach(Self.typer) { Text($0.navn).tag($0.rawValue) } }
                if let t = FlisType(rawValue: oppsett.ellers), t.harInnstillinger { valgknapp(t) }
            }
        }
        .sheet(item: $flisvalg) { t in
            FlisInnstillinger(type: t, flis: Binding(get: { inne.first { $0.type == t } ?? Vegg.shared.flis(t) ?? VeggFlis(type: t, x: 0, y: 0, b: 1, h: 1) },
                                                     set: { ny in inne = inne.filter { $0.type != t } + (ny.map { [$0] } ?? []) }), taBort: nil)
        }
    }

    private func valgknapp(_ t: FlisType) -> some View {
        Button { flisvalg = t } label: { Image(systemName: "pencil").frame(width: 44, height: 44).contentShape(.rect) }
            .buttonStyle(.borderless)
            .accessibilityLabel("Rediger \(t.navn)")
    }

    private func rad(_ r: Binding<SmartRegel>) -> some View {
        let t = FlisType(rawValue: r.wrappedValue.flis)
        return HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(t?.navn ?? r.wrappedValue.flis).font(.headline)
                Menu {
                    ForEach(SmartRegel.valg(r.wrappedValue.flis), id: \.self) { n in
                        if n == .vakt {
                            ForEach(SmartRegel.timevalg, id: \.self) { timer in valg(r, .vakt, timer: timer) }
                        } else {
                            valg(r, n)
                        }
                    }
                } label: {
                    Text(r.wrappedValue.tekst).font(.subheadline).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.borderless)
                if r.wrappedValue.naar == .tid {
                    HStack {
                        DatePicker("Fra", selection: klokke(r.fra, "06:00"), displayedComponents: .hourAndMinute)
                        DatePicker("Til", selection: klokke(r.til, "09:00"), displayedComponents: .hourAndMinute)
                    }
                    .font(.subheadline)
                    .environment(\.locale, Dato.norsk)
                }
            }
            Spacer(minLength: 0)
            if let t, t.harInnstillinger { valgknapp(t) }
            Button { oppsett.regler.removeAll { $0.id == r.wrappedValue.id } } label: {
                Image(systemName: "minus.circle").frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Fjern \(t?.navn ?? "")")
        }
    }

    private func valg(_ r: Binding<SmartRegel>, _ n: SmartRegel.Naar, timer: Int? = nil) -> some View {
        var ny = r.wrappedValue
        ny.naar = n
        if let timer { ny.timer = timer }
        ny = ny.medStandard()
        return Button { r.wrappedValue = ny } label: {
            if ny == r.wrappedValue { Label(ny.tekst, systemImage: "checkmark") } else { Text(ny.tekst) }
        }
    }

    private func klokke(_ t: Binding<String?>, _ standard: String) -> Binding<Date> {
        Binding(get: {
            let m = SmartTilstand.minutter(t.wrappedValue) ?? SmartTilstand.minutter(standard) ?? 0
            return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: .now) ?? .now
        }, set: {
            let k = Calendar.current.dateComponents([.hour, .minute], from: $0)
            t.wrappedValue = String(format: "%02d:%02d", k.hour ?? 0, k.minute ?? 0)
        })
    }
}

/// Gjøreliste-flisa: husarbeidet vises bare ett sted. Er Husarbeid på den samme veggen (også i en Smartflis), står det bare der.
struct GjøremålFlis: View {
    let flis: VeggFlis
    @ObservedObject private var vegg = Vegg.shared
    @ObservedObject private var bro = RNBro.shared
    @ObservedObject private var smart = SmartNå.shared
    @Environment(\.iReactNative) private var iRN

    var body: some View {
        let andre = (iRN ? bro.typer : Set(vegg.fliser.map(\.type))).union(smart.viser.values)
        GjørelisteInnhold(flis: flis, utenHusarbeid: flis.type == .gjoremal && andre.contains(.husarbeid))
    }
}
