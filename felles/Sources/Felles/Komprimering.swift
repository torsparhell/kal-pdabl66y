import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Krymper bilder på enheten før opplasting (Tor 14.12.2026: «vi trenger ikke bildene i stor oppløsning, det er bare
/// for illustrasjon»). Gratis, ingen KI. Tekst og PDF-er røres ikke her. Plan: ctx dok-komprimering i Supabase.
/// Ikke for bilag til Fiken/Regnskap – de skal være like originalen.
public enum Komprimering {
    /// Lengste side i piksler. 1600 px er skarpt på telefon og Mac, og lesbart for skannede A4-sider.
    public static let maksSide = 1600

    /// JPEG med lengste side høyst `maksSide`. Gir originalen tilbake hvis den allerede er minst, og nil hvis
    /// bildet ikke kunne leses.
    public static func bilde(_ data: Data, maksSide: Int = Komprimering.maksSide, kvalitet: Double = 0.75) -> Data? {
        guard let kilde = CGImageSourceCreateWithData(data as CFData, nil),
              let bilde = nedskalert(kilde, maksSide: maksSide) else { return nil }
        guard let jpeg = jpeg(bilde, kvalitet: kvalitet) else { return nil }
        return jpeg.count < data.count ? jpeg : data
    }

    /// Nedskalert CGImage (riktig vei opp, som bildet ble tatt)
    public static func nedskalert(_ kilde: CGImageSource, maksSide: Int = Komprimering.maksSide) -> CGImage? {
        let valg: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maksSide,
        ]
        return CGImageSourceCreateThumbnailAtIndex(kilde, 0, valg as CFDictionary)
    }

    /// JPEG-data for et CGImage
    public static func jpeg(_ bilde: CGImage, kvalitet: Double = 0.75) -> Data? {
        let ut = NSMutableData()
        guard let mal = CGImageDestinationCreateWithData(ut, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(mal, bilde, [kCGImageDestinationLossyCompressionQuality: kvalitet] as CFDictionary)
        guard CGImageDestinationFinalize(mal) else { return nil }
        return ut as Data
    }
}
