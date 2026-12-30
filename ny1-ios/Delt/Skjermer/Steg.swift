import SwiftUI

/// Det modellen gjorde før den svarte, foldet til én linje over svaret
struct Steglinje: View {
    let steg: [String]
    @State private var apen = false

    init(steg: [String]) { self.steg = steg }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { withAnimation(.snappy) { apen.toggle() } } label: {
                HStack(spacing: 6) {
                    Text(overskrift).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Image(systemName: apen ? "chevron.down" : "chevron.right").font(.caption2.weight(.semibold))
                }
                .font(.footnote).foregroundStyle(.secondary)
                .frame(minHeight: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(apen ? "Skjuler stegene" : "Viser stegene")
            if apen {
                ForEach(steg.indices, id: \.self) { i in
                    Label(steg[i], systemImage: "checkmark").font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    /// «3 steg · søker i e-posten»: det første den gjorde, i tjenestens egne ord
    private var overskrift: String {
        var t = steg.first ?? ""
        // Liten forbokstav, men ikke i forkortelser
        if let f = t.first, t.dropFirst().first?.isUppercase != true { t = f.lowercased() + t.dropFirst() }
        return "\(steg.count) steg · \(t)"
    }
}
