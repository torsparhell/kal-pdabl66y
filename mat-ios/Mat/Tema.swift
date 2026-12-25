import Felles
import SwiftUI

/// Safrangul = det Tor gjør og har spist. Lilla = Claude gjetter. Mørk bakgrunn, store tall. Aldri rødt (DESIGN.md).
enum Farge {
    static let bakgrunn = Color(red: 0.043, green: 0.043, blue: 0.051)
    static let kort = Color(red: 0.102, green: 0.102, blue: 0.122)
    static let kort2 = Color(red: 0.149, green: 0.149, blue: 0.173)
    static let spor = Color(red: 0.165, green: 0.165, blue: 0.192)
    static let gul = Color(red: 1, green: 0.824, blue: 0.247)
    static let paaGul = Color(red: 0.169, green: 0.129, blue: 0)
    static let rolig = Color(red: 0.36, green: 0.32, blue: 0.16)
    static let claude = Color(red: 0.71, green: 0.659, blue: 1)
    static let dempet = Color(red: 0.635, green: 0.635, blue: 0.675)
}

struct Kort<Innhold: View>: View {
    @ViewBuilder var innhold: Innhold
    var body: some View {
        innhold
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(Farge.kort, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct Strek: View { var body: some View { Divider().overlay(Farge.spor) } }

/// Liten knapp med avrundet form: porsjoner, svar og forslag.
struct Brikke: View {
    var tekst: String
    var symbol: String?
    var valgt = false
    var handling: () -> Void
    var body: some View {
        Button(action: handling) {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol) }
                Text(tekst)
            }
            .font(.subheadline)
            .padding(.horizontal, 13).frame(minHeight: 36)
            .foregroundStyle(valgt ? Farge.paaGul : .primary)
            .background(valgt ? Farge.gul : Farge.kort2, in: Capsule())
            .frame(minHeight: 44).contentShape(Rectangle())   // trykkflaten er 44, brikken ser ut som før
        }
        .buttonStyle(.plain)
        .padding(.vertical, -4)
        .accessibilityAddTraits(valgt ? .isSelected : [])
    }
}

/// Brikker som bryter til neste linje når de ikke får plass.
struct Flyt: Layout {
    var mellom: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { legg(subviews, bredde: proposal.width ?? .infinity).storrelse }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, legg(subviews, bredde: bounds.width).punkter) {
            v.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(width: min(bounds.width, v.sizeThatFits(.unspecified).width), height: nil))
        }
    }
    private func legg(_ s: Subviews, bredde: CGFloat) -> (punkter: [CGPoint], storrelse: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, rad: CGFloat = 0, maks: CGFloat = 0
        var ut: [CGPoint] = []
        for v in s {
            let naturlig = v.sizeThatFits(.unspecified)
            let b = min(naturlig.width, bredde)
            let h = naturlig.width > bredde ? v.sizeThatFits(ProposedViewSize(width: bredde, height: nil)).height : naturlig.height
            if x > 0, x + b > bredde { x = 0; y += rad + mellom; rad = 0 }
            ut.append(CGPoint(x: x, y: y))
            x += b + mellom; rad = max(rad, h); maks = max(maks, x - mellom)
        }
        return (ut, CGSize(width: maks, height: y + rad))
    }
}

/// Ringen som går rundt mens Claude kjenner igjen maten.
struct ClaudeRing: View {
    @Environment(\.accessibilityReduceMotion) private var rolig
    @State private var gaar = false
    var body: some View {
        Circle()
            .trim(from: 0.08, to: 0.78)
            .stroke(AngularGradient(colors: [Farge.claude.opacity(0.15), Farge.claude], center: .center), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .rotationEffect(.degrees(gaar ? 360 : 0))
            .overlay { Image(systemName: "sparkles").font(.caption2).foregroundStyle(Farge.claude) }
            .frame(width: 26, height: 26)
            .animation(rolig ? nil : .linear(duration: 1.1).repeatForever(autoreverses: false), value: gaar)
            .onAppear { gaar = !rolig }
            .accessibilityLabel("Claude kjenner igjen maten")
    }
}

/// − og + ved siden av en mengde.
struct Stegknapper: View {
    var navn: String
    var ned: () -> Void
    var opp: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            knapp("minus", "Mindre \(navn)", ned)
            knapp("plus", "Større mengde \(navn)", opp)
        }
        .padding(.horizontal, -3).padding(.vertical, -4)
        .buttonRepeatBehavior(.enabled)
    }
    private func knapp(_ s: String, _ t: String, _ h: @escaping () -> Void) -> some View {
        Button(action: h) { Image(systemName: s).font(.subheadline.weight(.semibold)).frame(width: 40, height: 36).background(Farge.kort2, in: Capsule()).frame(width: 46, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityLabel(t)
    }
}

/// Feilbanner øverst på siden (designreglene 7b). Ligger i innholdet, så det skyver resten ned og ikke dekker noe.
struct FeilBanner: View {
    @EnvironmentObject var lager: Lager
    var body: some View {
        if let f = lager.feil {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.icloud").foregroundStyle(Farge.gul)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(f.tjeneste) stoppet (\(f.kode))").font(.subheadline.weight(.semibold))
                    Text(f.tekst).font(.caption).foregroundStyle(Farge.dempet)
                }
                Spacer(minLength: 0)
                if let prov = f.prov { Button("Prøv igjen") { lager.feil = nil; prov() }.font(.subheadline).tint(Farge.gul) }
                Button { lager.feil = nil } label: { Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .padding(-12)
                    .accessibilityLabel("Skjul feilmeldingen").tint(Farge.dempet)
            }
            .padding(12)
            .background(Farge.kort2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

/// Angre-boble nederst (designreglene 7b).
struct Meldinger: ViewModifier {
    @EnvironmentObject var lager: Lager
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let a = lager.angre {
                    HStack {
                        Text(a.tekst).font(.subheadline)
                        Spacer()
                        Button("Angre") { lager.angre = nil; a.handling() }.font(.subheadline.weight(.semibold)).tint(Farge.gul)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.horizontal, 16).padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring, value: lager.angre)
    }
}

extension View {
    func meldinger() -> some View { modifier(Meldinger()) }
}
