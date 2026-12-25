import Felles
import SwiftUI

/// Hva som er åpent over I dag. Ett ark om gangen.
enum Ark: Identifiable {
    case skriv(Date?), skann(Date?), somFor(Date?), maltid(UUID), innstillinger
    var id: String {
        switch self {
        case .skriv: "skriv"
        case .skann: "skann"
        case .somFor: "somfor"
        case .maltid(let i): i.uuidString
        case .innstillinger: "innstillinger"
        }
    }
}

/// Forsiden (skissen 22.12.2026, skjerm 1): kalorier stort, næringen under, fire like valg, det han pleier å spise, dagens måltider.
struct IDag: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.horizontalSizeClass) private var bredde
    @State private var naa = Date()
    @State private var ark: Ark? = Skjermbilde.er("uka-dag") ? nil : Skjermbilde.ark
    @State private var kamera = false

    var body: some View {
        NavigationStack {
            ScrollView {
                FeilBanner().padding(.horizontal, bredde == .regular ? 20 : 16).padding(.bottom, lager.feil == nil ? 0 : 14)
                if bredde == .regular {
                    HStack(alignment: .top, spacing: 24) {
                        VStack(alignment: .leading, spacing: 14) { Dagstall(dag: naa); LoggValg(ark: $ark, kamera: $kamera); forslag }.frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 14) { Maltidsliste(dag: naa, ark: $ark) }.frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 20).padding(.bottom, 24)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        Dagstall(dag: naa)
                        LoggValg(ark: $ark, kamera: $kamera)
                        forslag
                        Maltidsliste(dag: naa, ark: $ark)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 24)
                }
            }
            .testbunn()
            .background(Farge.bakgrunn)
            .refreshable { await lager.hent() }
            .navigationTitle("I dag")
            .toolbar {
                ToolbarItem(placement: .primaryAction) { Button { ark = .innstillinger } label: { Label("Innstillinger", systemImage: "gearshape") } }
                ToolbarItem(placement: .bottomBar) {
                    Button { ark = .skriv(nil) } label: { Label("Nytt måltid", systemImage: "plus") }   // sjekk-ok: verktøylinja – systemet viser symbolet
                        .buttonStyle(.borderedProminent)
                }
            }
            .loggArk($ark, kamera: $kamera, dag: nil)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in naa = Date() }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in naa = Date() }
        }
    }

    @ViewBuilder private var forslag: some View {
        let p = Regler.pleier(lager.maltider, naa: Date())
        if !p.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Pleier du å spise").font(.subheadline).foregroundStyle(Farge.dempet)
                Flyt { ForEach(p) { m in Brikke(tekst: m.visTittel, symbol: "plus") { lager.loggIgjen(m) } } }
            }
            .sensoryFeedback(.success, trigger: lager.maltider.count)
        }
    }
}

/// Kalorier og næring for en dag. Viser det som er spist, aldri det som gjenstår.
struct Dagstall: View {
    @EnvironmentObject var lager: Lager
    var dag: Date
    @Environment(\.dynamicTypeSize) private var skrift
    private static let faste: [Naering] = [.protein, .fiber, .karbo, .fett, .sukker]

    var body: some View {
        let m = Regler.paaDag(lager.maltider, dag)
        let maal = Dictionary(lager.profil.maal.map { ($0.naering, $0) }, uniquingKeysWith: { a, _ in a })
        let vis = Self.faste + lager.profil.maal.map(\.naering).filter { $0 != .kcal && !Self.faste.contains($0) }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Regler.tall(Regler.sum(m, .kcal), .kcal))
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy)).contentTransition(.numericText())
                Text("kcal spist").foregroundStyle(Farge.dempet)
                Spacer()
                if let k = maal[.kcal] { Text("Mål \(Regler.tall(k.verdi, .kcal))").font(.subheadline).foregroundStyle(Farge.dempet) }
            }
            .accessibilityElement(children: .combine)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: skrift.isAccessibilitySize ? 3 : 5), alignment: .leading, spacing: 10) {
                ForEach(vis) { n in Naeringsfelt(naering: n, verdi: Regler.sum(m, n), maal: maal[n]) }
            }
        }
        .animation(.spring, value: m)
    }
}

struct Naeringsfelt: View {
    var naering: Naering
    var verdi: Double
    var maal: Maal?
    var body: some View {
        VStack(spacing: 3) {
            GeometryReader { g in
                Capsule().fill(Farge.spor)
                    .overlay(alignment: .leading) { if let maal { Capsule().fill(Farge.gul).frame(width: g.size.width * Regler.andel(verdi, maal)) } }
            }
            .frame(height: 6)
            Text("\(Regler.tall(verdi, naering)) \(naering.enhet)").font(.subheadline.weight(.semibold)).monospacedDigit().fixedSize()
            Text(naering.navn).font(.caption2).foregroundStyle(Farge.dempet).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(naering.navn) \(Regler.tall(verdi, naering)) \(naering.enhet)" + (maal.map { ", mål \($0.retning == .minst ? "minst" : "helst under") \(Regler.tall($0.verdi, naering))" } ?? ""))
    }
}

/// Fire likestilte måter å logge på.
struct LoggValg: View {
    @Binding var ark: Ark?
    @Binding var kamera: Bool
    var dag: Date?
    var body: some View {
        HStack(spacing: 8) {
            valg("Bilde", "camera") { kamera = true }
            valg("Skriv", "pencil") { ark = .skriv(dag) }
            valg("Skann", "barcode.viewfinder") { ark = .skann(dag) }
            valg("Som før", "clock.arrow.circlepath") { ark = .somFor(dag) }
        }
        .fixedSize(horizontal: false, vertical: true)   // alle fire like høye, også når en tekst går over to linjer
    }
    private func valg(_ t: String, _ s: String, _ h: @escaping () -> Void) -> some View {
        Button(action: h) {
            VStack(spacing: 5) {
                Image(systemName: s).font(.title3).foregroundStyle(Farge.gul).frame(height: 24)
                Text(t).font(.caption).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.vertical, 11)
            .background(Farge.kort2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct Maltidsliste: View {
    @EnvironmentObject var lager: Lager
    var dag: Date
    @Binding var ark: Ark?
    var body: some View {
        let m = Regler.paaDag(lager.maltider, dag)
        if m.isEmpty {
            ContentUnavailableView("Ingen mat logget", systemImage: "fork.knife", description: Text("Ta et bilde, eller skriv hva du spiste. Claude finner tallene."))
        } else {
            Kort {
                VStack(spacing: 0) {
                    ForEach(m) { x in
                        MaltidRad(m: x) { ark = .maltid(x.id) }
                        if x.id != m.last?.id { Strek() }
                    }
                }
            }
            .animation(.spring, value: m.map(\.id))
        }
    }
}

struct MaltidRad: View {
    @EnvironmentObject var lager: Lager
    var m: Maltid
    var trykk: () -> Void

    var body: some View {
        Button(action: trykk) {
            HStack(spacing: 11) {
                if lager.tolker.contains(m.id) { ClaudeRing() }
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.visTittel).font(.body).multilineTextAlignment(.leading).lineLimit(m.venter == nil ? nil : 3)   // kutt-ok: det han selv skrev, før det er tolket
                    Text(under).font(.caption).foregroundStyle(m.stopp == nil ? Farge.dempet : Farge.claude)
                }
                Spacer(minLength: 6)
                if m.venter == nil { Text(Regler.tall(m.verdi(.kcal), .kcal)).monospacedDigit().fixedSize() }
                else if m.stopp != nil { Image(systemName: "chevron.right").foregroundStyle(Farge.dempet) }
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if m.venter == nil { Button { lager.loggIgjen(m) } label: { Label("Logg igjen nå", systemImage: "plus") } }
            Button(role: .destructive) { lager.slett(m.id) } label: { Label("Slett måltidet", systemImage: "trash") }
        }
    }

    private var under: String {
        let kl = m.tid.formatted(date: .omitted, time: .shortened)
        if let s = m.stopp { return "\(kl) · \(s)" }
        if m.venter != nil { return "\(kl) · Claude kjenner igjen maten" }
        return "\(kl) · \(Regler.tall(m.verdi(.protein), .protein)) g protein" + (m.harAnslag ? " · anslag" : "")
    }
}

/// Arkene og kameraet, felles for I dag og en tidligere dag.
private struct LoggArk: ViewModifier {
    @EnvironmentObject var lager: Lager
    @Binding var ark: Ark?
    @Binding var kamera: Bool
    var dag: Date?
    /// Måltidet fra bildet åpnes først når kameraet er helt lukket
    @State private var nytt: UUID?

    func body(content: Content) -> some View {
        content
            .sheet(item: $ark) { a in
                Group {
                    switch a {
                    case .skriv(let d): SkrivArk(dag: d)
                    case .skann(let d): SkannArk(dag: d)
                    case .somFor(let d): SomForArk(dag: d)
                    case .maltid(let id): MaltidSide(id: id)
                    case .innstillinger: Innstillinger()
                    }
                }
                .meldinger()
            }
            .fullScreenCover(isPresented: $kamera, onDismiss: { if let n = nytt { nytt = nil; ark = .maltid(n) } }) {
                Kamera { bilde in
                    if let bilde, let liten = Komprimering.bilde(bilde, maksSide: 1024, kvalitet: 0.7) { nytt = lager.logg(tekst: "", bilde: liten, tid: tidspunkt(dag)) }
                    kamera = false
                }
                .ignoresSafeArea()
            }
    }
}

extension View {
    func loggArk(_ ark: Binding<Ark?>, kamera: Binding<Bool>, dag: Date?) -> some View { modifier(LoggArk(ark: ark, kamera: kamera, dag: dag)) }
}

/// Nå – eller klokka nå på en tidligere dag.
func tidspunkt(_ dag: Date?) -> Date {
    guard let dag, !Calendar.current.isDateInToday(dag) else { return Date() }
    let k = Calendar.current.dateComponents([.hour, .minute], from: Date())
    return Calendar.current.date(bySettingHour: k.hour ?? 12, minute: k.minute ?? 0, second: 0, of: dag) ?? dag
}
