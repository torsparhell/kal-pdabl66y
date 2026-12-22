// UserDefaults i testene: samme navn som Apples, i samme modul som appkoden, men alt havner i testenes egne domener. Appenes
// innstillinger og det widgetene leser (app-gruppene), røres aldri – heller ikke når testene kjører på en Mac med appene på.
import Foundation

final class UserDefaults: Foundation.UserDefaults, @unchecked Sendable {
    private static let felles = UserDefaults(suiteName: "standard")!
    override class var standard: UserDefaults { felles }
    override init?(suiteName: String?) { super.init(suiteName: "no.sparhell.tester." + (suiteName ?? "standard")) }
}
