import Felles
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
typealias PlattformBilde = UIImage
#else
import AppKit
typealias PlattformBilde = NSImage
#endif

// Små broer mellom iPhone og Mac. Skjermene er de samme.

extension ToolbarItemPlacement {
    /// iPhone: øverst i søylen. Mac: verktøylinja.
    static var soyleTopp: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .automatic
        #endif
    }
    /// iPhone: nederst i søylen, der tommelen hviler. Mac: hovedhandlingen.
    static var soyleBunn: ToolbarItemPlacement {
        #if os(iOS)
        .bottomBar
        #else
        .primaryAction
        #endif
    }
}

extension View {
    @ViewBuilder func tittelInline() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
    @ViewBuilder func listeGruppert() -> some View {
        #if os(iOS)
        listStyle(.insetGrouped)
        #else
        listStyle(.inset)
        #endif
    }
    /// Mac-ark får ingen størrelse av seg selv
    @ViewBuilder func arkstorrelse(_ b: CGFloat = 480, _ h: CGFloat = 520) -> some View {
        #if os(iOS)
        self
        #else
        frame(minWidth: b, minHeight: h)
        #endif
    }
    @ViewBuilder func epostfelt() -> some View {
        #if os(iOS)
        keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        autocorrectionDisabled()
        #endif
    }
}

/// Fast bakgrunn bak tittelen øverst, så det som ruller forbi, ikke skinner gjennom teksten. Mac har det fra vinduet selv.
struct FastTopp: ViewModifier {
    let gruppert: Bool
    @State private var rullet = false
    func body(content: Content) -> some View {
        #if os(iOS)
        let farge = Color(uiColor: gruppert ? .systemGroupedBackground : .systemBackground)
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 2 } action: { _, n in rullet = n }
            .overlay(alignment: .top) {
                // Helt ut til kanten, også over søylen til høyre
                Color.clear.frame(height: 1).background(farge, ignoresSafeAreaEdges: [.top, .horizontal])
                    .overlay(alignment: .bottom) { if rullet { Divider().ignoresSafeArea(edges: .horizontal) } }
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        #else
        content
        #endif
    }
}
/// Panel nederst i sidens egen farge, helt ut til kantene. Ingen glass eller uskarp tekst under.
struct FastBunn: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content.frame(maxWidth: .infinity).background(Color(uiColor: .systemGroupedBackground), ignoresSafeAreaEdges: [.bottom, .horizontal])
            .overlay(alignment: .top) { Divider().ignoresSafeArea(edges: .horizontal) }
        #else
        content.frame(maxWidth: .infinity).background(Color(nsColor: .windowBackgroundColor)).overlay(alignment: .top) { Divider() }
        #endif
    }
}
extension View { func fastTopp(gruppert: Bool = false) -> some View { modifier(FastTopp(gruppert: gruppert)) } }

extension Image {
    init(plattform b: PlattformBilde) {
        #if os(iOS)
        self.init(uiImage: b)
        #else
        self.init(nsImage: b)
        #endif
    }
}

enum Utklipp {
    /// `bareHer`: følger ikke med til de andre enhetene (delt utklippstavle går gjennom iCloud), og er borte etter ti minutter
    static func kopier(_ s: String, bareHer: Bool = false) {
        #if os(iOS)
        if bareHer { return UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: s]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)]) }
        UIPasteboard.general.string = s
        #else
        if bareHer { NSPasteboard.general.prepareForNewContents(with: .currentHostOnly) } else { NSPasteboard.general.clearContents() }
        NSPasteboard.general.setString(s, forType: .string)
        #endif
    }
    static var tekst: String? {
        #if os(iOS)
        UIPasteboard.general.string
        #else
        NSPasteboard.general.string(forType: .string)
        #endif
    }
    /// Bare om det ligger et bilde der: å lese det ville gitt spørsmålet om lov hver gang menyen bygges
    static var harBilde: Bool {
        #if os(iOS)
        UIPasteboard.general.hasImages
        #else
        NSPasteboard.general.canReadObject(forClasses: [NSImage.self], options: nil)
        #endif
    }
    #if os(iOS)
    /// Bare typen sjekkes her, så menyen aldri spør om lov
    static var harPDF: Bool { UIPasteboard.general.contains(pasteboardTypes: [UTType.pdf.identifier]) }
    static var pdf: Data? { UIPasteboard.general.data(forPasteboardType: UTType.pdf.identifier) }
    #endif
    static var bilde: Data? {
        #if os(iOS)
        UIPasteboard.general.image.flatMap { $0.jpegData(compressionQuality: 0.9) }
        #else
        return NSPasteboard.general.data(forType: .tiff)
        #endif
    }
}

/// Grønn ring som fylles. Uten tall går den rundt.
struct Ring: View {
    var framdrift: Double?
    var bredde: CGFloat = 3
    @Environment(\.accessibilityReduceMotion) private var rolig
    var body: some View {
        ZStack {
            Circle().stroke(Color.accentColor.opacity(0.2), lineWidth: bredde)
            if let framdrift {
                Circle().trim(from: 0, to: max(0.03, min(1, framdrift))).stroke(Color.accentColor, style: StrokeStyle(lineWidth: bredde, lineCap: .round))
                    .rotationEffect(.degrees(-90)).animation(rolig ? nil : .smooth, value: framdrift)
            } else {
                TimelineView(.animation(paused: rolig)) { t in
                    Circle().trim(from: 0, to: 0.3).stroke(Color.accentColor, style: StrokeStyle(lineWidth: bredde, lineCap: .round))
                        .rotationEffect(.degrees(t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) / 1.2 * 360))
                }
            }
        }
        .padding(bredde / 2)
        .accessibilityLabel(framdrift.map { "\(Int($0 * 100)) prosent" } ?? "Jobber")
    }
}

/// Knapper som brytes til neste linje når det ikke er plass
struct Flyt: Layout {
    var mellom: CGFloat = 8
    func sizeThatFits(proposal p: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { plasser(p.width ?? .infinity, subviews).1 }
    func placeSubviews(in b: CGRect, proposal p: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, o) in zip(subviews, plasser(b.width, subviews).0) { v.place(at: CGPoint(x: b.minX + o.x, y: b.minY + o.y), proposal: ProposedViewSize(width: b.width, height: nil)) }
    }
    private func plasser(_ maks: CGFloat, _ s: Subviews) -> ([CGPoint], CGSize) {
        var p: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, h: CGFloat = 0, b: CGFloat = 0
        for v in s {
            let g = v.sizeThatFits(ProposedViewSize(width: maks.isFinite ? maks : nil, height: nil))
            if x > 0, x + g.width > maks { x = 0; y += h + mellom; h = 0 }
            p.append(CGPoint(x: x, y: y)); x += g.width + mellom; h = max(h, g.height); b = max(b, x - mellom)
        }
        return (p, CGSize(width: b, height: y + h))
    }
}

/// Liten knapp med symbol og tekst, lik overalt
struct Liten: View {
    let tekst: String, symbol: String?
    let gjor: () -> Void
    init(_ tekst: String, _ symbol: String? = nil, _ gjor: @escaping () -> Void) { self.tekst = tekst; self.symbol = symbol; self.gjor = gjor }
    var body: some View {
        Button(action: gjor) { KnappEtikett(tekst: tekst, symbol: symbol, hoyde: 28).font(.subheadline) }
            .buttonStyle(.bordered).buttonBorderShape(.capsule)
    }
}

/// Bare symbolet, til lave rader med flere like viktige valg. Navnet leses opp og vises når musa hviler over.
/// Trykkflata er 44 punkt høy, men raden tar bare 30.
struct SymbolEtikett: View {
    let navn: String, symbol: String
    var body: some View { Label(navn, systemImage: symbol).labelStyle(.iconOnly).font(.callout).frame(width: 44, height: 44).contentShape(Rectangle()) }
}
struct Symbolknapp: View {
    let navn: String, symbol: String
    let gjor: () -> Void
    init(_ navn: String, _ symbol: String, _ gjor: @escaping () -> Void) { self.navn = navn; self.symbol = symbol; self.gjor = gjor }
    var body: some View { Button(action: gjor) { SymbolEtikett(navn: navn, symbol: symbol) }.buttonStyle(.borderless).help(navn) }
}

/// Angre-boblen nederst, som i Mail
struct Boble: Equatable, Identifiable {
    let id = UUID()
    var tekst: String
    var knapp = "Angre"
    var angre: (@MainActor () -> Void)?
    static func == (a: Boble, b: Boble) -> Bool { a.id == b.id }
}
struct Boblelag: ViewModifier {
    @Binding var boble: Boble?
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let b = boble {
                HStack(spacing: 14) {
                    Text(b.tekst).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    if let a = b.angre { Button(b.knapp) { a(); boble = nil }.font(.subheadline.weight(.semibold)) }
                }
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.horizontal, 16).padding(.bottom, 76)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: b.id) { try? await Task.sleep(for: .seconds(6)); if !Task.isCancelled, boble?.id == b.id { boble = nil } }
            }
        }
        .animation(.snappy, value: boble)
    }
}
