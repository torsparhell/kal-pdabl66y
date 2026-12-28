import AVFoundation
import Contacts
import CoreBluetooth
import CoreLocation
import CoreMotion
import EventKit
import Felles
import MediaPlayer
import Photos
import Speech
import SwiftUI
import UserNotifications

/// Tilgangene appen kan be om (Tor 28.12.2026: «bedre å bare ha det og ikke trenge det»). iOS spør først når noe tas i bruk,
/// eller når han trykker på «Gi» i Innstillinger, «Tilganger». Ingenting spørres om ved oppstart.
enum RNTilgang: String, CaseIterable, Identifiable {
    case mikrofon, tale, kamera, bilder, posisjon, posisjonAlltid, varsler, bluetooth, kalender, paaminnelser, kontakter, bevegelse, musikk
    var id: String { rawValue }

    var navn: String {
        switch self {
        case .mikrofon: "Mikrofon"
        case .tale: "Diktering"
        case .kamera: "Kamera"
        case .bilder: "Bilder"
        case .posisjon: "Posisjon når appen er framme"
        case .posisjonAlltid: "Posisjon alltid"
        case .varsler: "Varsler"
        case .bluetooth: "Bluetooth"
        case .kalender: "Kalender på enheten"
        case .paaminnelser: "Påminnelser"
        case .kontakter: "Kontakter"
        case .bevegelse: "Bevegelse"
        case .musikk: "Apple Musikk"
        }
    }
    var ikon: String {
        switch self {
        case .mikrofon: "mic.fill"
        case .tale: "text.bubble.fill"
        case .kamera: "camera.fill"
        case .bilder: "photo.fill"
        case .posisjon: "location.fill"
        case .posisjonAlltid: "location.circle.fill"
        case .varsler: "bell.fill"
        case .bluetooth: "dot.radiowaves.left.and.right"
        case .kalender: "calendar"
        case .paaminnelser: "checklist"
        case .kontakter: "person.crop.circle.fill"
        case .bevegelse: "figure.walk"
        case .musikk: "music.note"
        }
    }

    /// «gitt», «nei» (må endres i iOS) eller «ikke spurt»
    @MainActor func status() async -> String {
        func tre(_ gitt: Bool, _ spurt: Bool) -> String { gitt ? "gitt" : spurt ? "nei" : "ikke spurt" }
        switch self {
        case .mikrofon: let s = AVAudioApplication.shared.recordPermission; return tre(s == .granted, s != .undetermined)
        case .tale: let s = SFSpeechRecognizer.authorizationStatus(); return tre(s == .authorized, s != .notDetermined)
        case .kamera: let s = AVCaptureDevice.authorizationStatus(for: .video); return tre(s == .authorized, s != .notDetermined)
        case .bilder: let s = PHPhotoLibrary.authorizationStatus(for: .readWrite); return tre(s == .authorized || s == .limited, s != .notDetermined)
        case .posisjon: let s = CLLocationManager().authorizationStatus; return tre(s == .authorizedWhenInUse || s == .authorizedAlways, s != .notDetermined)
        // Med «når appen er framme» kan det fortsatt spørres om alltid
        case .posisjonAlltid: let s = CLLocationManager().authorizationStatus; return tre(s == .authorizedAlways, s == .denied || s == .restricted)
        case .varsler: let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus; return tre(s == .authorized || s == .provisional, s != .notDetermined)
        case .bluetooth: let s = CBManager.authorization; return tre(s == .allowedAlways, s != .notDetermined)
        case .kalender: let s = EKEventStore.authorizationStatus(for: .event); return tre(s == .fullAccess, s != .notDetermined)
        case .paaminnelser: let s = EKEventStore.authorizationStatus(for: .reminder); return tre(s == .fullAccess, s != .notDetermined)
        case .kontakter: let s = CNContactStore.authorizationStatus(for: .contacts); return tre(s == .authorized || s == .limited, s != .notDetermined)
        case .bevegelse: let s = CMMotionActivityManager.authorizationStatus(); return tre(s == .authorized, s != .notDetermined)
        case .musikk: let s = MPMediaLibrary.authorizationStatus(); return tre(s == .authorized, s != .notDetermined)
        }
    }

    @MainActor func be() async -> String {
        switch self {
        case .mikrofon: _ = await AVAudioApplication.requestRecordPermission()
        case .tale: _ = await Self.spørTale()
        case .kamera: _ = await AVCaptureDevice.requestAccess(for: .video)
        case .bilder: _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        case .posisjon: await Posisjonsspørsmål.shared.spør(alltid: false)
        case .posisjonAlltid: await Posisjonsspørsmål.shared.spør(alltid: true)
        case .varsler: _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        case .bluetooth: await Blåtannspørsmål.shared.spør()
        case .kalender: _ = try? await EKEventStore().requestFullAccessToEvents()
        case .paaminnelser: _ = try? await EKEventStore().requestFullAccessToReminders()
        case .kontakter: _ = try? await CNContactStore().requestAccess(for: .contacts)
        case .bevegelse: await Self.spørBevegelse()
        case .musikk: _ = await Self.spørMusikk()
        }
        return await status()
    }

    // Svarene kommer på en annen tråd enn hovedtråden: utenfor MainActor, ellers stopper Swift appen
    nonisolated static func spørTale() async -> Bool {
        await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) } }
    }
    private nonisolated static func spørMusikk() async -> Bool {
        await withCheckedContinuation { c in MPMediaLibrary.requestAuthorization { c.resume(returning: $0 == .authorized) } }
    }
    private nonisolated static func spørBevegelse() async {
        guard CMMotionActivityManager.isActivityAvailable() else { return }
        let m = CMMotionActivityManager()
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            m.queryActivityStarting(from: .now.addingTimeInterval(-60), to: .now, to: OperationQueue()) { _, _ in c.resume() }
        }
    }
}

@MainActor
private final class Posisjonsspørsmål {
    static let shared = Posisjonsspørsmål()
    private let leder = CLLocationManager()
    func spør(alltid: Bool) async {
        let før = leder.authorizationStatus
        if alltid { leder.requestAlwaysAuthorization() } else { leder.requestWhenInUseAuthorization() }
        // Svaret kommer når han har trykket. iOS spør ikke igjen etter et nei, så ventingen er begrenset.
        for _ in 0..<60 where leder.authorizationStatus == før { try? await Task.sleep(for: .milliseconds(500)) }
    }
}

@MainActor
private final class Blåtannspørsmål {
    static let shared = Blåtannspørsmål()
    private var leder: CBCentralManager?
    func spør() async {
        guard CBManager.authorization == .notDetermined else { return }
        leder = CBCentralManager(delegate: nil, queue: nil)
        for _ in 0..<60 where CBManager.authorization == .notDetermined { try? await Task.sleep(for: .milliseconds(500)) }
        leder = nil
    }
}

/// Innstillinger, «Tilganger»: alle på ett sted, så han kan gi dem på forhånd
struct TilgangerSide: View {
    @State private var status: [RNTilgang: String] = [:]
    @State private var spør: RNTilgang?
    @Environment(\.scenePhase) private var fase

    var body: some View {
        List {
            Section {
                ForEach(RNTilgang.allCases) { t in
                    HStack {
                        Label(t.navn, systemImage: t.ikon)
                        Spacer(minLength: 8)
                        switch status[t] {
                        case "gitt": Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Gitt")
                        case "nei":
                            Button { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } } label: { KnappEtikett(tekst: "Slå på", symbol: "gearshape") }
                                .buttonStyle(.bordered)
                        case nil: ProgressView()
                        default:
                            Button { Task { spør = t; status[t] = await t.be(); spør = nil } } label: { KnappEtikett(tekst: "Gi", symbol: "hand.raised") }
                                .buttonStyle(.bordered).disabled(spør != nil)
                        }
                    }
                    .frame(minHeight: 44)
                }
            } footer: {
                Text("Mikrofon og kamera er bare på mens det synes på skjermen.")
            }
        }
        .navigationTitle("Tilganger")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: fase) { for t in RNTilgang.allCases { status[t] = await t.status() } }
    }
}
