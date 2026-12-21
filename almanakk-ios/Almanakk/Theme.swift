import SwiftUI

/// Alt av farger og mål samlet ett sted, så designet er lett å justere.
enum Theme {
    static let accent = Color(red: 0.13, green: 0.45, blue: 0.95)

    /// Farger kontoene kan få (vises som en liten prikk på hver e-post).
    static let accountColors: [Color] = [
        Color(red: 0.13, green: 0.45, blue: 0.95),
        Color(red: 0.90, green: 0.30, blue: 0.25),
        Color(red: 0.20, green: 0.70, blue: 0.40),
        Color(red: 0.60, green: 0.35, blue: 0.85),
        Color(red: 0.95, green: 0.60, blue: 0.10),
        Color(red: 0.10, green: 0.65, blue: 0.75)
    ]

    /// Avatarfarger, valgt ut fra avsenderens adresse så samme person alltid får samme farge.
    static let avatarColors: [Color] = [
        Color(red: 0.36, green: 0.55, blue: 0.95),
        Color(red: 0.93, green: 0.45, blue: 0.40),
        Color(red: 0.30, green: 0.72, blue: 0.55),
        Color(red: 0.68, green: 0.48, blue: 0.90),
        Color(red: 0.96, green: 0.66, blue: 0.25),
        Color(red: 0.25, green: 0.70, blue: 0.80),
        Color(red: 0.85, green: 0.45, blue: 0.70),
        Color(red: 0.55, green: 0.60, blue: 0.68)
    ]

    static func avatarColor(for key: String) -> Color {
        // Stabil hash (String.hashValue endrer seg mellom oppstarter)
        let sum = key.lowercased().unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return avatarColors[sum % avatarColors.count]
    }
}

struct Avatar: View {
    let name: String
    let key: String
    var size: CGFloat = 40

    var body: some View {
        Circle()
            .fill(Theme.avatarColor(for: key).gradient)
            .frame(width: size, height: size)
            .overlay(
                Text(initials)
                    .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            )
    }

    private var initials: String {
        let words = name
            .replacingOccurrences(of: "\"", with: "")
            .split(whereSeparator: { $0 == " " || $0 == "." || $0 == "@" })
            .filter { !$0.isEmpty }
        let letters = words.prefix(2).compactMap { $0.first }
        let result = String(letters).uppercased()
        return result.isEmpty ? "?" : result
    }
}
