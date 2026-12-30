import SwiftUI
import XCTest

// LÅST FIL: tar bilde av en side i størrelsen til den ytre skjermen på iPhone Duo.
@MainActor func bilde<V: View>(_ side: V, _ navn: String, moerk: Bool = false, stor: Bool = false) {
    guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return XCTFail("Fant ingen skjerm") }
    let v = UIWindow(windowScene: scene); v.frame = CGRect(x: 0, y: 0, width: 466, height: 678); v.overrideUserInterfaceStyle = moerk ? .dark : .light
    v.rootViewController = UIHostingController(rootView: side.environment(\.dynamicTypeSize, stor ? .accessibility1 : .large).environment(\.locale, Locale(identifier: "nb_NO"))); v.makeKeyAndVisible()
    RunLoop.main.run(until: Date().addingTimeInterval(0.8))
    let png = UIGraphicsImageRenderer(bounds: v.bounds).pngData { _ in v.drawHierarchy(in: v.bounds, afterScreenUpdates: true) }; v.isHidden = true
    guard let mappe = ProcessInfo.processInfo.environment["BILDER"] else { return }
    try? FileManager.default.createDirectory(atPath: mappe, withIntermediateDirectories: true); XCTAssertTrue(FileManager.default.createFile(atPath: "\(mappe)/\(navn).png", contents: png), "Fikk ikke lagret bildet")
}
