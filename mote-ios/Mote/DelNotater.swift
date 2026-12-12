import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// Del notatene mine og skriv ut sakslista med notater (funksjonsgjennomgangen 12.12.2026).
// Innholdet er det samme i delingen og utskriften: møtetittel og dato, møtenotatet, og for hver sak som har et
// standpunkt eller et notat: nummeret (bare når saken har et), tittelen, standpunktet og notatet.
// Fast regel (Tor 12.12.2026): en sak uten nummer får aldri et nummer her.
// Delingen er ren tekst (markdown-tegnene fra NotatFelt er tatt bort). Utskriften beholder fet, kursiv og understrek.

enum DelNotater {
    /// Notatet uten markdown-tegn (**fet** → fet)
    static func ren(_ md: String) -> String {
        String(NotatMarkdown.les(md).map(\.t)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func standpunkt(_ sak: Sak) -> String? {
        sak.mitt_standpunkt.flatMap(Standpunkt.init(rawValue:))?.navn
    }

    /// Sakene som er med: de som har et standpunkt eller et notat
    static func medNotater(_ saker: [Sak]) -> [Sak] {
        saker.filter { standpunkt($0) != nil || !ren($0.mine_notater).isEmpty }
    }

    /// Er det noe å dele eller skrive ut?
    static func harInnhold(notat: String, saker: [Sak]) -> Bool {
        !ren(notat).isEmpty || !medNotater(saker).isEmpty
    }

    /// Ren tekst til delingsarket
    static func tekst(mote: Mote, notat: String, saker: [Sak]) -> String {
        var deler: [String] = [mote.tittel + "\n" + Dato.medTid(mote.startDato)]
        let n = ren(notat)
        if !n.isEmpty { deler.append("Notater til møtet\n" + n) }
        for sak in medNotater(saker) { deler.append(tekst(sak: sak, notat: sak.mine_notater)) }
        return deler.joined(separator: "\n\n")
    }

    /// Ren tekst for én sak («Sak 54/26: Tittel» når saken har nummer, ellers bare tittelen)
    static func tekst(sak: Sak, notat: String) -> String {
        var linjer = [sak.tittelMedNr]
        if let s = standpunkt(sak) { linjer.append("Standpunkt: " + s) }
        let n = ren(notat)
        if !n.isEmpty { linjer.append(n) }
        return linjer.joined(separator: "\n")
    }

    // MARK: Utskrift

    #if os(iOS)
    private static var svart: UIColor { .black }
    #else
    private static var svart: NSColor { .black }
    #endif

    private static func skrift(_ storrelse: CGFloat, fet: Bool) -> NotatFont {
        fet ? NotatFont.boldSystemFont(ofSize: storrelse) : NotatFont.systemFont(ofSize: storrelse)
    }

    private static func linje(_ s: String, _ storrelse: CGFloat, fet: Bool = false) -> NSAttributedString {
        NSAttributedString(string: s + "\n", attributes: [.font: skrift(storrelse, fet: fet), .foregroundColor: svart])
    }

    /// Notatet med fet, kursiv og understrek, i svart (notatfeltet bruker systemfargen, som er hvit i mørk modus)
    private static func notatTilUtskrift(_ md: String) -> NSAttributedString {
        let ut = NSMutableAttributedString(attributedString: NotatTekst.bygg(md.trimmingCharacters(in: .whitespacesAndNewlines)))
        ut.addAttribute(.foregroundColor, value: svart, range: NSRange(location: 0, length: ut.length))
        ut.append(NSAttributedString(string: "\n", attributes: [.font: skrift(12, fet: false), .foregroundColor: svart]))
        return ut
    }

    /// Samme innhold som `tekst(mote:notat:saker:)`, satt opp for papir
    static func tilUtskrift(mote: Mote, notat: String, saker: [Sak]) -> NSAttributedString {
        let ut = NSMutableAttributedString()
        ut.append(linje(mote.tittel, 20, fet: true))
        ut.append(linje(Dato.medTid(mote.startDato), 12))
        if !ren(notat).isEmpty {
            ut.append(linje("", 12))
            ut.append(linje("Notater til møtet", 14, fet: true))
            ut.append(notatTilUtskrift(notat))
        }
        for sak in medNotater(saker) {
            ut.append(linje("", 12))
            ut.append(linje(sak.tittelMedNr, 14, fet: true))
            if let s = standpunkt(sak) { ut.append(linje("Standpunkt: " + s, 12)) }
            if !ren(sak.mine_notater).isEmpty { ut.append(notatTilUtskrift(sak.mine_notater)) }
        }
        return ut
    }

    /// Åpner systemets utskriftsdialog
    @MainActor static func skrivUt(mote: Mote, notat: String, saker: [Sak]) {
        let innhold = tilUtskrift(mote: mote, notat: notat, saker: saker)
        #if os(iOS)
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = mote.tittel
        let format = UISimpleTextPrintFormatter(attributedText: innhold)
        format.perPageContentInsets = UIEdgeInsets(top: 48, left: 48, bottom: 48, right: 48)
        let dialog = UIPrintInteractionController.shared
        dialog.printInfo = info
        dialog.printFormatter = format
        dialog.present(animated: true, completionHandler: nil)
        #else
        guard let info = NSPrintInfo.shared.copy() as? NSPrintInfo else { return }
        info.topMargin = 56
        info.bottomMargin = 56
        info.leftMargin = 56
        info.rightMargin = 56
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        let bredde = max(200, info.paperSize.width - info.leftMargin - info.rightMargin)
        let felt = NSTextView(frame: NSRect(x: 0, y: 0, width: bredde, height: 200))
        felt.isEditable = false
        felt.drawsBackground = false
        felt.isVerticallyResizable = true
        felt.isHorizontallyResizable = false
        felt.textContainerInset = .zero
        felt.textStorage?.setAttributedString(innhold)
        felt.sizeToFit()
        let jobb = NSPrintOperation(view: felt, printInfo: info)
        jobb.jobTitle = mote.tittel
        if let vindu = NSApp.keyWindow ?? NSApp.mainWindow {
            jobb.runModal(for: vindu, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            jobb.run()
        }
        #endif
    }

    #if os(macOS)
    /// Mac-menyen (Arkiv → Del notatene mine): systemets delingsmeny, øverst i vinduet som er framme
    @MainActor static func delFraMenyen(mote: Mote, notat: String, saker: [Sak]) {
        guard let visning = (NSApp.keyWindow ?? NSApp.mainWindow)?.contentView else { return }
        let velger = NSSharingServicePicker(items: [tekst(mote: mote, notat: notat, saker: saker)])
        let sted = NSRect(x: visning.bounds.midX - 1, y: visning.isFlipped ? 1 : visning.bounds.maxY - 2, width: 2, height: 1)
        velger.show(relativeTo: sted, of: visning, preferredEdge: .minY)
    }
    #endif
}

/// Liten deleknapp til høyre i overskriften «Mine notater» i en sak: deler den ene saken som ren tekst.
/// Vises bare når saken har et standpunkt eller et notat.
struct DelSakKnapp: View {
    let sak: Sak
    /// Det som står i notatfeltet nå (kan være ett sekund foran det som er lagret)
    let notat: String

    var body: some View {
        if sak.mitt_standpunkt != nil || !DelNotater.ren(notat).isEmpty {
            ShareLink(item: DelNotater.tekst(sak: sak, notat: notat)) {
                Image(systemName: "square.and.arrow.up")
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            // Trykkflaten er 44 pt, men overskriften skal ikke bli høyere av den
            .padding(.vertical, -12)
            .accessibilityLabel("Del notatene til saken")
            .help("Del notatene til saken")
        }
    }
}

// Nøkkelen finnes på begge plattformer (MoterView deles), men bare Mac-menyen leser den
/// Møtet som er åpent i vinduet, så menylinja (Arkiv) vet hva som skal deles og skrives ut – også i Magasin
struct AapentMoteKey: FocusedValueKey {
    typealias Value = String
}

extension FocusedValues {
    var aapentMote: String? {
        get { self[AapentMoteKey.self] }
        set { self[AapentMoteKey.self] = newValue }
    }
}
