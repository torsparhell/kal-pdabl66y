import SwiftUI

/// Tre farger med hver sin betydning (Tor valgte skisse v2, 15.12.2026):
/// oransje = handling, mint = kroppen, lilla = coachen. Mørk bakgrunn, store tall.
enum Farge {
    static let bakgrunn = Color(red: 0.039, green: 0.039, blue: 0.051)
    static let kort = Color(red: 0.082, green: 0.082, blue: 0.106)
    static let kort2 = Color(red: 0.106, green: 0.106, blue: 0.133)
    static let strek = Color(red: 0.165, green: 0.165, blue: 0.2)
    static let handling = Color(red: 1, green: 0.478, blue: 0.102)
    static let paaHandling = Color(red: 0.165, green: 0.063, blue: 0)
    static let rekord = Color(red: 1, green: 0.698, blue: 0.478)
    static let rekordBunn = Color(red: 0.165, green: 0.102, blue: 0.031)
    static let kropp = Color(red: 0.204, green: 0.878, blue: 0.631)
    static let kroppMork = Color(red: 0.118, green: 0.42, blue: 0.322)
    static let kroppTrett = Color(red: 0.227, green: 0.165, blue: 0.125)
    static let coach = Color(red: 0.608, green: 0.549, blue: 1)
    static let coachBunn = Color(red: 0.09, green: 0.078, blue: 0.165)
    static let dempet = Color(red: 0.549, green: 0.549, blue: 0.596)
}

struct Kort<Innhold: View>: View {
    var farge: Color = Farge.kort
    @ViewBuilder var innhold: Innhold
    var body: some View {
        innhold
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(farge, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Liten pille med symbol og tekst.
struct Pille: View {
    var tekst: String
    var symbol: String?
    var farge: Color = Farge.kort2
    var tekstfarge: Color = .primary
    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol) }
            Text(tekst)
        }
        .font(.caption)
        .padding(.horizontal, 9).padding(.vertical, 4)
        .foregroundStyle(tekstfarge)
        .background(farge, in: Capsule())
    }
}

/// Valgknapper på én rad (dagsform, følelse).
struct Valg: View {
    var alternativer: [String]
    @Binding var valgt: String
    var body: some View {
        // Med stor skrift deles raden i to, eller stables, i stedet for å bryte ord midt i
        ViewThatFits(in: .horizontal) {
            rad(alternativer)
            VStack(spacing: 6) {
                rad(Array(alternativer.prefix((alternativer.count + 1) / 2)))
                rad(Array(alternativer.dropFirst((alternativer.count + 1) / 2)))
            }
            VStack(spacing: 6) { ForEach(alternativer, id: \.self) { knapp($0) } }
        }
        .sensoryFeedback(.selection, trigger: valgt)
    }
    private func rad(_ a: [String]) -> some View {
        HStack(spacing: 6) { ForEach(a, id: \.self) { knapp($0) } }
    }
    private func knapp(_ a: String) -> some View {
        Button { valgt = a } label: {
            Text(a)
                .font(.subheadline)
                .fixedSize()
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .foregroundStyle(valgt == a ? Farge.paaHandling : .primary)
                .background(valgt == a ? Farge.handling : Farge.kort2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Stor oransje hovedknapp (bare én per skjerm).
struct Hovedknapp: View {
    var tekst: String
    var symbol: String
    var opptatt = false
    var handling: () -> Void
    var body: some View {
        Button(action: handling) {
            HStack(spacing: 8) {
                if opptatt { ProgressView().tint(Farge.paaHandling) } else { Image(systemName: symbol) }
                Text(tekst)
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(Farge.paaHandling)
            .background(Farge.handling, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(opptatt)
    }
}

/// Feilbanner øverst og angre-boble nederst (designreglene 7b).
struct Meldinger: ViewModifier {
    @EnvironmentObject var lager: Lager
    @Environment(\.dynamicTypeSize) private var skrift
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let f = lager.feil {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.icloud").foregroundStyle(Farge.handling)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(f.tjeneste) svarte ikke (\(f.kode))").font(.subheadline.weight(.semibold))
                            Text(f.tekst).font(.caption).foregroundStyle(Farge.dempet)
                            if skrift.isAccessibilitySize, let prov = f.prov {
                                Button("Prøv igjen") { lager.feil = nil; prov() }.font(.subheadline).tint(Farge.handling)
                            }
                        }
                        Spacer(minLength: 0)
                        if !skrift.isAccessibilitySize, let prov = f.prov {
                            Button("Prøv igjen") { lager.feil = nil; prov() }.font(.subheadline).tint(Farge.handling)
                        }
                        Button { lager.feil = nil } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Skjul feilmeldingen").tint(Farge.dempet)
                    }
                    .padding(12)
                    .background(Farge.kort2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.horizontal, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .overlay(alignment: .bottom) {
                if let a = lager.angre {
                    HStack {
                        Text(a.tekst).font(.subheadline)
                        Spacer()
                        Button("Angre") { lager.angre = nil; a.handling() }.font(.subheadline.weight(.semibold)).tint(Farge.handling)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(.thinMaterial, in: Capsule())
                    .padding(.horizontal, 16).padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring, value: lager.feil)
            .animation(.spring, value: lager.angre)
    }
}

extension View {
    func meldinger() -> some View { modifier(Meldinger()) }
}

/// Side om side til vanlig, under hverandre med de største skriftstørrelsene.
struct RadEllerStabel<Innhold: View>: View {
    @Environment(\.dynamicTypeSize) var skrift
    var mellomrom: CGFloat = 6
    @ViewBuilder var innhold: Innhold
    var body: some View {
        let oppsett = skrift.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: mellomrom))
                                                 : AnyLayout(HStackLayout(spacing: mellomrom))
        oppsett { innhold }
    }
}

extension Binding where Value == String {
    /// For felt som brytes over flere linjer så lange navn vises helt: retur lukker tastaturet i stedet for å lage linjeskift.
    var enLinje: Binding<String> {
        Binding(get: { wrappedValue }, set: { ny in
            guard ny.contains("\n") else { wrappedValue = ny; return }
            wrappedValue = ny.replacingOccurrences(of: "\n", with: "")
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        })
    }
}
