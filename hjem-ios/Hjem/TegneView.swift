import SwiftUI
import PencilKit

/// Ark for ny beskjed: tekst og/eller tegning med finger eller Apple Pencil.
struct TegneView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var fra = "Tor"
    @State private var til = "Elisabeth"
    @State private var tekst = Skjermtest.navn == "nybeskjed-tekst" ? "Husk at rørleggeren kommer mellom åtte og tolv i morgen, nøkkelen ligger under den blå blomsterpotta ved bakdøra, og katten må holdes inne." : ""
    @State private var tegning = PKDrawing()
    /// Tegningen før «Tøm», så angre-boblen kan hente den tilbake (designgjennomgangen 20.12.2026)
    @State private var tomt: PKDrawing?
    @State private var lerret = CGSize.zero
    @State private var sender = false
    @State private var sendt = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Fra", selection: $fra) {
                        Text("Tor").tag("Tor")
                        Text("Elisabeth").tag("Elisabeth")
                    }
                    Picker("Til", selection: $til) {
                        Text("Elisabeth").tag("Elisabeth")
                        Text("Tor").tag("Tor")
                        Text("Alle").tag("Alle")
                    }
                }
                Section {
                    TextField("Skriv en beskjed (valgfritt)", text: $tekst, axis: .vertical)
                        .lineLimit(1...4)
                }
                Section {
                    PencilLerret(tegning: $tegning, storrelse: $lerret)
                        .aspectRatio(4.0 / 3.0, contentMode: .fit)
                        .listRowInsets(EdgeInsets())
                } header: {
                    HStack {
                        Text("Tegning")
                        Spacer()
                        if !tegning.strokes.isEmpty {
                            Button("Tøm", role: .destructive) { withAnimation(.snappy) { tomt = tegning }; tegning = PKDrawing() }
                                .font(.footnote)
                                .textCase(nil)
                        }
                    }
                }
            }
            // Arket kan rulles, så tegneflata nås på den lave ytre skjermen også når tastaturet er ute
            // (designvalg punkt 19, Tor 12.12.2026). Lerretet fanger selv strekene.
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Ny beskjed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") { Task { await send() } }
                        .disabled(sender || (tekst.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && tegning.strokes.isEmpty))
                }
            }
            .sensoryFeedback(.success, trigger: sendt)
            .overlay(alignment: .bottom) {
                if let t = tomt {
                    HStack(spacing: 12) {
                        Text("Tegningen er tømt").font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        Button("Angre") { tegning = t; withAnimation(.snappy) { tomt = nil } }
                            .font(.subheadline.bold()).frame(minHeight: 44)
                    }
                    .padding(.horizontal, 18)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .task(id: tomt == nil) {
                guard tomt != nil else { return }
                try? await Task.sleep(for: .seconds(6))
                withAnimation(.snappy) { tomt = nil }
            }
            // Tegner han noe nytt etter «Tøm», gjelder ikke angre lenger
            .onChange(of: tegning.strokes.count) { _, n in if n > 0, tomt != nil { withAnimation(.snappy) { tomt = nil } } }
            // «Til» følger «Fra», så det aldri blir «Fra Elisabeth til Elisabeth» (feiljakt gj-b22-09)
            .onChange(of: fra) { _, ny in if til == ny { til = ny == "Tor" ? "Elisabeth" : "Tor" } }
            .onAppear {
                let start = store.erVegg ? (UserDefaults.standard.string(forKey: "sisteFra") ?? store.hvem) : store.hvem
                fra = start
                til = start == "Tor" ? "Elisabeth" : "Tor"
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(!tegning.strokes.isEmpty || !tekst.isEmpty)
    }

    private func send() async {
        sender = true
        defer { sender = false }
        UserDefaults.standard.set(fra, forKey: "sisteFra")
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        let ok = await store.send(fra: fra, til: til, tekst: t.isEmpty ? nil : t, tegning: Self.konverter(tegning, storrelse: lerret))
        if ok { sendt = true; dismiss() }
    }

    /// Gjør PencilKit-tegningen om til det felles strekformatet (0–1-koordinater og trykk).
    static func konverter(_ d: PKDrawing, storrelse: CGSize) -> Tegning? {
        guard !d.strokes.isEmpty, storrelse.width > 0, storrelse.height > 0 else { return nil }
        let r4 = { (x: Double) in (x * 10000).rounded() / 10000 }
        let r2 = { (x: Double) in (x * 100).rounded() / 100 }
        let streker: [Strek] = d.strokes.compactMap { s in
            var punkter: [[Double]] = []
            var sumBredde = 0.0
            for p in s.path.interpolatedPoints(by: .distance(3)) {
                let loc = p.location.applying(s.transform)
                let trykk = min(1, max(0.1, Double(p.force) * 0.5))
                punkter.append([r4(Double(loc.x / storrelse.width)), r4(Double(loc.y / storrelse.height)), r2(trykk)])
                sumBredde += Double(p.size.width)
            }
            guard !punkter.isEmpty else { return nil }
            let snittBredde = sumBredde / Double(punkter.count)
            let snittTrykk = punkter.reduce(0.0) { $0 + $1[2] } / Double(punkter.count)
            // Visningen tegner med bredde = w * (0.6 + trykk) * 1.6 * bredde/1000.
            let w = snittBredde / ((0.6 + snittTrykk) * 1.6) * 1000 / Double(storrelse.width)
            return Strek(c: s.ink.color.hex, w: r2(max(1, w)), p: punkter)
        }
        guard !streker.isEmpty else { return nil }
        return Tegning(w: Double(storrelse.width), h: Double(storrelse.height), strokes: streker)
    }
}

/// PKCanvasView med Apples verktøypalett. Tegning med finger er slått på.
struct PencilLerret: UIViewRepresentable {
    @Binding var tegning: PKDrawing
    @Binding var storrelse: CGSize

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PKCanvasView {
        let v = PKCanvasView()
        v.drawingPolicy = .anyInput
        v.backgroundColor = .secondarySystemGroupedBackground   // lik radene: skjemaets bakgrunn gjorde flaten usynlig
        v.isOpaque = false
        v.isScrollEnabled = false
        v.layer.cornerRadius = 0
        v.tool = PKInkingTool(.pen, color: .systemPink, width: 6)
        v.delegate = context.coordinator
        v.drawing = tegning
        let picker = PKToolPicker()
        picker.setVisible(true, forFirstResponder: v)
        picker.addObserver(v)
        context.coordinator.picker = picker
        DispatchQueue.main.async { v.becomeFirstResponder() }
        return v
    }

    func updateUIView(_ v: PKCanvasView, context: Context) {
        // «Tøm» setter en tom tegning, og «Angre» henter den tilbake; lerretet følger med.
        if tegning.strokes.count != v.drawing.strokes.count { v.drawing = tegning }
        let s = v.bounds.size
        if s != storrelse && s.width > 0 { DispatchQueue.main.async { storrelse = s } }
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var parent: PencilLerret
        var picker: PKToolPicker?
        init(_ p: PencilLerret) { parent = p }
        func canvasViewDrawingDidChange(_ v: PKCanvasView) {
            parent.tegning = v.drawing
            if v.bounds.size != parent.storrelse { parent.storrelse = v.bounds.size }
        }
    }
}
