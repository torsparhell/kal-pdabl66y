#if DEBUG
import AppKit

/// Tegner appens egne vinduer (aldri skjermen) og skriver dem som base64 på stdout, så sandkassen kan stå på.
@MainActor
enum SkjermProve {
    static func tegn(etter sekunder: Double = 4) {
        DispatchQueue.main.asyncAfter(deadline: .now() + sekunder) {
            for v in NSApp.windows where v.isVisible {
                guard let flate = v.contentView?.superview ?? v.contentView, flate.bounds.width > 50,
                      let bilde = flate.bitmapImageRepForCachingDisplay(in: flate.bounds) else { continue }
                flate.cacheDisplay(in: flate.bounds, to: bilde)
                if let png = bilde.representation(using: .png, properties: [:]) { print("PNG " + png.base64EncodedString()) }
            }
            fflush(stdout)
            exit(0)
        }
    }
}
#endif
