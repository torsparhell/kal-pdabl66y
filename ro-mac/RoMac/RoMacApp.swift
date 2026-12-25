// Ro på Mac (skissen 23.12.2026): samme valg som på iPhone, med faner øverst. Skjermene, lageret og utvidelsen
// deles med iPhone-appen (ro-ios/) – endringer der bygger begge.
import SafariServices
import SwiftUI

private let utvidelseID = "no.sparhell.ro.utvidelse"

@main
struct RoMacApp: App {
    var body: some Scene {
        Window("Ro", id: "ro") { Hovedvindu() }
            .defaultSize(width: 560, height: 640)
    }
}

struct Hovedvindu: View {
    @StateObject private var lager = Lager()
    @Environment(\.scenePhase) private var fase
    @AppStorage("fane") private var fane = "verktoy"
    @State private var slaattPaa: Bool?

    var body: some View {
        Group {
            if slaattPaa == false {
                ForsteStartMac()
            } else {
                TabView(selection: $fane) {
                    Tab("Verktøy", systemImage: "slider.horizontal.3", value: "verktoy") { NavigationStack { VerktoySkjerm() } }
                    Tab("Fokus", systemImage: "scope", value: "fokus") { NavigationStack { FokusSkjerm() } }
                    Tab("Nettsteder", systemImage: "globe", value: "nettsteder") { NavigationStack { NettstederSkjerm() } }
                }
                .padding(.top, 8)
            }
        }
        .frame(minWidth: 480, minHeight: 500)
        .overlay(alignment: .bottom) { AngreBoble().padding(.bottom, 16) }
        .overlay(alignment: .top) { FeilBanner() }
        .environmentObject(lager)
        .task { sjekk() }
        .onChange(of: fase) { _, ny in if ny == .active { lager.hentPaaNytt(); sjekk() } }
        .onOpenURL { url in if let f = url.host, ["verktoy", "fokus", "nettsteder"].contains(f) { fane = f } }
    }

    private func sjekk() {
        SFSafariExtensionManager.getStateOfSafariExtension(withIdentifier: utvidelseID) { tilstand, _ in
            let paa = tilstand?.isEnabled
            Task { @MainActor in slaattPaa = paa }
        }
    }
}

struct ForsteStartMac: View {
    @EnvironmentObject var lager: Lager

    var body: some View {
        Form {
            Section("Slå på Ro i Safari") {
                Label("Åpne Safari-innstillingene", systemImage: "1.circle.fill")
                Label("Huk av for Ro", systemImage: "2.circle.fill")
                Label("Tillat Ro på alle nettsteder", systemImage: "3.circle.fill")
            }
            Button("Åpne Safari-innstillinger") { aapneSafari() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .formStyle(.grouped)
    }

    private func aapneSafari() {
        SFSafariApplication.showPreferencesForExtension(withIdentifier: utvidelseID) { feil in
            guard let feil else { return }
            let kode = (feil as NSError).code
            Task { @MainActor in
                lager.feil = "Safari: feil \(kode)"
                lager.feilProvIgjen = { aapneSafari() }
            }
        }
    }
}
