import XCTest
import UIKit
/// Lagrer skjermen slik den ser ut nå i bilder/<navn>.png, liten nok til at modellen kan lese den. Fila er låst.
extension XCTestCase {
    func skjermbilde(_ navn: String) {
        guard let mappe = ProcessInfo.processInfo.environment["BILDER"], navn.range(of: "^[a-z0-9-]{1,40}$", options: .regularExpression) != nil else { return }
        Thread.sleep(forTimeInterval: 0.7)
        let b = XCUIScreen.main.screenshot().image, s = CGSize(width: 480, height: 480 * b.size.height / b.size.width), f = UIGraphicsImageRendererFormat(); f.scale = 1
        let liten = UIGraphicsImageRenderer(size: s, format: f).image { _ in b.draw(in: CGRect(origin: .zero, size: s)) }
        try? FileManager.default.createDirectory(atPath: mappe, withIntermediateDirectories: true); FileManager.default.createFile(atPath: "\(mappe)/\(navn).png", contents: liten.pngData())
    }
}
