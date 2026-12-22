import SwiftUI

/// Alt av farger og mål samlet ett sted, så designet er lett å justere.
enum Theme {
    static let accent = Color(red: 0.13, green: 0.45, blue: 0.95)
    static let archive = Color(red: 0.20, green: 0.70, blue: 0.40)
    static let flag = Color.orange
    static let unreadDot = accent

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

    // MARK: Skrift

    /// Skrifttype i appen (Innstillinger → Utseende → Skrift). Standard er som Spark: systemskriften
    /// med roligere tykkelse – halvfet avsender, vanlig emne og forhåndsvisning.
    enum FontStyle: String, CaseIterable, Identifiable {
        case spark, apple, rounded, serif, light
        var id: String { rawValue }
        var title: String {
            switch self {
            case .spark: return "Som Spark"
            case .apple: return "Som Apple Mail"
            case .rounded: return "Avrundet"
            case .serif: return "Serif (New York)"
            case .light: return "Lett"
            }
        }
        var design: Font.Design {
            switch self {
            case .rounded: return .rounded
            case .serif: return .serif
            default: return .default
            }
        }
        /// Avsender i ulest e-post
        var nameWeight: Font.Weight {
            switch self {
            case .light: return .medium
            default: return .semibold
            }
        }
        /// Emne i ulest e-post
        var subjectWeight: Font.Weight {
            switch self {
            case .apple: return .medium
            case .light: return .light
            default: return .regular
            }
        }
        /// Lest e-post
        var readWeight: Font.Weight { self == .light ? .light : .regular }
    }

    static let fontStyleKey = "brev.fontStyle"

    // MARK: Mørk modus

    /// Hvilken mørk bakgrunn Brev bruker (Innstillinger → Utseende). Standard er grå som i Spark.
    enum DarkStyle: String, CaseIterable, Identifiable {
        case spark, light, black
        var id: String { rawValue }
        var title: String {
            switch self {
            case .spark: return "Grå"
            case .light: return "Lysere grå"
            case .black: return "Svart"
            }
        }
        #if os(iOS)
        var color: UIColor {
            switch self {
            case .spark: return UIColor(red: 0x20 / 255, green: 0x20 / 255, blue: 0x21 / 255, alpha: 1)
            case .light: return UIColor(red: 0x2B / 255, green: 0x2B / 255, blue: 0x2E / 255, alpha: 1)
            case .black: return .black
            }
        }
        #endif
    }

    static let darkStyleKey = "brev.darkStyle"
    static var darkStyle: DarkStyle {
        DarkStyle(rawValue: UserDefaults.standard.string(forKey: darkStyleKey) ?? "") ?? .spark
    }

    #if os(iOS)
    /// Bakgrunnen i lister, lesevisning og skrivevindu: hvit i lys modus, valgt grå/svart i mørk
    static let uiBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark ? Theme.darkStyle.color : .systemBackground
    }
    static let background = Color(uiColor: uiBackground)

    /// Lesevisningen (som Spark): litt mørkere side med e-postene som kort oppå
    static let uiReaderBackground = UIColor { traits in
        guard traits.userInterfaceStyle == .dark else { return .systemGroupedBackground }
        switch Theme.darkStyle {
        case .spark: return UIColor(red: 0x16 / 255, green: 0x16 / 255, blue: 0x17 / 255, alpha: 1)
        case .light: return UIColor(red: 0x22 / 255, green: 0x22 / 255, blue: 0x24 / 255, alpha: 1)
        case .black: return .black
        }
    }
    static let readerBackground = Color(uiColor: uiReaderBackground)

    static let uiCard = UIColor { traits in
        guard traits.userInterfaceStyle == .dark else { return .secondarySystemGroupedBackground }
        switch Theme.darkStyle {
        case .spark: return UIColor(red: 0x24 / 255, green: 0x24 / 255, blue: 0x26 / 255, alpha: 1)
        case .light: return UIColor(red: 0x30 / 255, green: 0x30 / 255, blue: 0x33 / 255, alpha: 1)
        case .black: return UIColor(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255, alpha: 1)
        }
    }
    static let card = Color(uiColor: uiCard)
    #else
    static let background = Color(nsColor: .textBackgroundColor)
    static let readerBackground = Color(nsColor: .windowBackgroundColor)
    static let card = Color(nsColor: .textBackgroundColor)
    #endif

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

    private var initials: String { Self.bokstaver(name) }

    /// Høyst to bokstaver. Tegn foran navnet hoppes over: «(Post) Eksempel AS» gir PE, ikke en parentes (Tor 22.12.2026)
    static func bokstaver(_ navn: String) -> String {
        let ord = navn.split(whereSeparator: { $0 == " " || $0 == "." || $0 == "@" })
        let bokstaver = ord.compactMap { $0.first(where: \.isLetter) }
        if !bokstaver.isEmpty { return String(bokstaver.prefix(2)).uppercased() }
        return navn.first(where: \.isNumber).map(String.init) ?? "?"
    }
}

enum DateText {
    private static let time: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "HH:mm"; return f
    }()
    private static let weekday: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "EEE"; return f
    }()
    private static let short: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "d. MMM"; return f
    }()
    static let long: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "d. MMMM yyyy 'kl.' HH:mm"; return f
    }()

    private static let dagTid: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "d. MMM HH:mm"; return f
    }()
    private static let dagAarTid: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "d. MMM yyyy HH:mm"; return f
    }()

    /// Toppen av åpen e-post: «i dag 12:53», «i går 09:10», «3. des. 12:53», «3. des. 2025 12:53»
    static func topp(_ date: Date, nå: Date = Date()) -> String {
        let cal = Calendar.current
        if cal.isDate(date, inSameDayAs: nå) { return "i dag " + time.string(from: date) }
        if let igår = cal.date(byAdding: .day, value: -1, to: nå), cal.isDate(date, inSameDayAs: igår) { return "i går " + time.string(from: date) }
        return (cal.isDate(date, equalTo: nå, toGranularity: .year) ? dagTid : dagAarTid).string(from: date)
    }

    /// Kort tid for lista: «14:05», «i går», «tir», «3. nov.»
    static func list(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return time.string(from: date) }
        if cal.isDateInYesterday(date) { return "i går" }
        if let days = cal.dateComponents([.day], from: date, to: Date()).day, days < 7 {
            return weekday.string(from: date)
        }
        return short.string(from: date)
    }
}

/// Skillelinjer i lista som i Spark: I dag, I går, Denne uken, Forrige uke, så måned for måned
struct DateSection: Identifiable {
    let id: String
    let title: String?
    var items: [MailItem]
}

enum DateSections {
    /// `byYear`: søket – i dag, i går, denne uken … som i innboksen, men eldre år samlet under årstallet (Tor 2.12.2026)
    static func group(_ items: [MailItem], enabled: Bool = true, byYear: Bool = false, now: Date = Date()) -> [DateSection] {
        guard enabled else { return [DateSection(id: "alle", title: nil, items: items)] }
        var sections: [DateSection] = []
        // ID-en må ikke avhenge av hvor mange seksjoner som står over (Tor 4.12.2026): forsvant den siste
        // e-posten i «I går», fikk alle seksjonene under ny ID, ble bygget på nytt og lista hoppet.
        var seen: [String: Int] = [:]
        // Tittelen er lik for alle e-poster fra samme dag: regnes ut én gang per dag, ikke 4–6 kalenderoppslag
        // (med ukegrensen) per e-post ved hver tegning (yt-brev-04)
        let cal = CalendarMath.cal
        var perDag: [Date: String] = [:]
        for item in items {
            let dag = cal.startOfDay(for: item.date)
            let title: String
            if let kjent = perDag[dag] {
                title = kjent
            } else {
                title = byYear ? Self.searchTitle(for: item.date, now: now) : Self.title(for: item.date, now: now)
                perDag[dag] = title
            }
            if sections.last?.title == title {
                sections[sections.count - 1].items.append(item)
            } else {
                let n = seen[title, default: 0]
                seen[title] = n + 1
                sections.append(DateSection(id: n == 0 ? title : title + "#\(n)", title: title, items: [item]))
            }
        }
        return sections
    }

    static func searchTitle(for date: Date, now: Date = Date()) -> String {
        let cal = CalendarMath.cal
        if cal.isDate(date, equalTo: now, toGranularity: .year) { return title(for: date, now: now) }
        return String(cal.component(.year, from: date))
    }

    static func title(for date: Date, now: Date = Date()) -> String {
        let cal = CalendarMath.cal
        if cal.isDateInToday(date) { return "I dag" }
        if cal.isDateInYesterday(date) { return "I går" }
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: now)
        if let thisWeek, thisWeek.contains(date) { return "Denne uken" }
        if let thisWeek, let lastStart = cal.date(byAdding: .weekOfYear, value: -1, to: thisWeek.start),
           date >= lastStart, date < thisWeek.start { return "Forrige uke" }
        let f = cal.isDate(date, equalTo: now, toGranularity: .year) ? måned : månedOgÅr
        return f.string(from: date).capitalized(with: Locale(identifier: "nb_NO"))
    }

    // Lages én gang, ikke én per e-post ved hver tegning av lista (feiljakt b09-03, hakking på Mac 7.12.2026)
    private static let måned = formatter("LLLL")
    private static let månedOgÅr = formatter("LLLL yyyy")
    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = format
        return f
    }
}
