// UserDefaults i testene: samme navn som Apples, i samme modul som appkoden, men alt havner i testenes egne domener. Appenes
// innstillinger og det widgetene leser (app-gruppene), røres aldri – heller ikke når testene kjører på en Mac med appene på.
//
// Eget domene per kjøring (23.12.2026): macOS husker innstillingene (cfprefsd) også når fila er slettet. Et avbrutt prøvebygg
// etterlot derfor en Gmail-konto på MacBooken, og alle Brev-testene etterpå så to. Flere kjøringer samtidig på samme Mac delte dem også.
import Foundation

final class UserDefaults: Foundation.UserDefaults, @unchecked Sendable {
    private static let domene = "no.sparhell.tester.\(ProcessInfo.processInfo.processIdentifier)."
    private static let felles: UserDefaults = {
        let u = UserDefaults(suiteName: "standard")!
        u.removePersistentDomain(forName: domene + "standard")   // en tidligere kjøring kan ha hatt samme prosessnummer
        return u
    }()
    override class var standard: UserDefaults { felles }
    override init?(suiteName: String?) { super.init(suiteName: Self.domene + (suiteName ?? "standard")) }
}
