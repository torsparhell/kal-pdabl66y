import SwiftUI
#if os(iOS)
import UIKit
typealias NotatFont = UIFont
#else
import AppKit
typealias NotatFont = NSFont
#endif

// Notatfelt med fet, kursiv og understrek (Tor 9.12.2026, bygget 12.12.2026).
// Brukes for «Mine notater» i møtet og i saken, på iPhone og Mac (mote-mac deler denne fila).
// Teksten lagres som markdown i de samme feltene som før (mine_notater):
//   **fet**   _kursiv_ (eller *kursiv* midt i et ord, <i>kursiv</i> i nødsfall)   <u>understrek</u>   ~~gjennomstreket~~
// Gamle notater uten slike tegn er uendret. iPhone: Fet/Kursiv/Understrek og «Ferdig» over tastaturet,
// og «Format» i tekstmenyen. Mac: ⌘B, ⌘I og ⌘U (menyen «Format»).

struct NotatStil: OptionSet, Hashable {
    let rawValue: Int
    static let fet = NotatStil(rawValue: 1)
    static let kursiv = NotatStil(rawValue: 2)
    static let understrek = NotatStil(rawValue: 4)
    static let strek = NotatStil(rawValue: 8)
}

struct NotatTegn {
    var t: Character
    var stil: NotatStil
}

/// Markdown ↔ tegn med stil. Ren Swift, lik logikk som `mdLes`/`mdSkriv` i artefakten (mote-web/artefakt.html).
enum NotatMarkdown {
    private struct Apen {
        let merke: String
        let stil: NotatStil
        let start: Int
    }

    private struct Lag {
        let stil: NotatStil
        let lukk: String
    }

    private static let vernetegn: [Character] = ["*", "_", "~", "<", "\\"]
    private static func erNyLinje(_ c: Character) -> Bool { c == "\n" || c == "\r\n" }
    private static func erBokstav(_ c: Character) -> Bool { c.isLetter || c.isNumber }

    /// Markdown → tegn med stil (linjeskift er vanlige tegn uten stil)
    static func les(_ md: String) -> [NotatTegn] {
        let linjer = md.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var ut: [NotatTegn] = []
        for (nr, linje) in linjer.enumerated() {
            if nr > 0 { ut.append(NotatTegn(t: "\n", stil: [])) }
            ut.append(contentsOf: lesLinje(linje))
        }
        return ut
    }

    /// Tegn med stil → markdown
    static func skriv(_ tegn: [NotatTegn]) -> String {
        var linjer: [String] = []
        var linje: [NotatTegn] = []
        for t in tegn {
            if erNyLinje(t.t) {
                linjer.append(skrivLinje(linje))
                linje = []
            } else {
                linje.append(t)
            }
        }
        linjer.append(skrivLinje(linje))
        return linjer.joined(separator: "\n")
    }

    private static func lesLinje(_ linje: String) -> [NotatTegn] {
        let k = Array(linje)
        let antall = k.count
        var ut: [NotatTegn] = []
        var apne: [Apen] = []
        var na: NotatStil = []
        var i = 0

        // Utenfor linja regnes som mellomrom (et merke kan ikke åpne mot slutten eller lukke mot starten)
        func mellomrom(_ idx: Int) -> Bool { idx < 0 || idx >= antall || k[idx].isWhitespace }
        func bokstav(_ idx: Int) -> Bool { idx >= 0 && idx < antall && erBokstav(k[idx]) }
        func er(_ idx: Int, _ c: Character) -> Bool { idx >= 0 && idx < antall && k[idx] == c }
        func starterMed(_ idx: Int, _ s: String) -> Bool {
            let m = Array(s)
            if idx + m.count > antall { return false }
            for j in 0..<m.count where k[idx + j] != m[j] { return false }
            return true
        }

        while i < antall {
            let c = k[i]

            // «\» foran et merketegn: tegnet er vanlig tekst
            if c == "\\", i + 1 < antall, vernetegn.contains(k[i + 1]) {
                ut.append(NotatTegn(t: k[i + 1], stil: na))
                i += 2
                continue
            }

            if c == "*" {
                var n = 1
                while i + n < antall, k[i + n] == "*" { n += 1 }
                let kanLukke = !mellomrom(i - 1)
                let kanApne = !mellomrom(i + n)
                var igjen = n
                while igjen > 0 {
                    let fetApen = apne.lastIndex(where: { $0.merke == "**" })
                    let kursivApen = apne.lastIndex(where: { $0.merke == "*" })
                    if kanLukke, let ki = kursivApen, apne[ki].start < ut.count, (fetApen == nil || ki > (fetApen ?? -1) || igjen < 2) {
                        apne.remove(at: ki)
                        na.remove(.kursiv)
                        igjen -= 1
                    } else if kanLukke, igjen >= 2, let fi = fetApen, apne[fi].start < ut.count {
                        apne.remove(at: fi)
                        na.remove(.fet)
                        igjen -= 2
                    } else if kanApne, igjen >= 2, !na.contains(.fet) {
                        apne.append(Apen(merke: "**", stil: .fet, start: ut.count))
                        na.insert(.fet)
                        igjen -= 2
                    } else if kanApne, !na.contains(.kursiv) {
                        apne.append(Apen(merke: "*", stil: .kursiv, start: ut.count))
                        na.insert(.kursiv)
                        igjen -= 1
                    } else {
                        break
                    }
                }
                if igjen > 0 {
                    for _ in 0..<igjen { ut.append(NotatTegn(t: "*", stil: na)) }
                }
                i += n
                continue
            }

            if c == "_" {
                if let ai = apne.lastIndex(where: { $0.merke == "_" }),
                   apne[ai].start < ut.count, !mellomrom(i - 1), !er(i - 1, "_"), !bokstav(i + 1) {
                    apne.remove(at: ai)
                    na.remove(.kursiv)
                } else if !na.contains(.kursiv), !bokstav(i - 1), !mellomrom(i + 1), !er(i + 1, "_") {
                    apne.append(Apen(merke: "_", stil: .kursiv, start: ut.count))
                    na.insert(.kursiv)
                } else {
                    ut.append(NotatTegn(t: c, stil: na))
                }
                i += 1
                continue
            }

            if c == "~", er(i + 1, "~") {
                if let ai = apne.lastIndex(where: { $0.merke == "~~" }), apne[ai].start < ut.count, !mellomrom(i - 1) {
                    apne.remove(at: ai)
                    na.remove(.strek)
                } else if !na.contains(.strek), !mellomrom(i + 2) {
                    apne.append(Apen(merke: "~~", stil: .strek, start: ut.count))
                    na.insert(.strek)
                } else {
                    ut.append(NotatTegn(t: "~", stil: na))
                    ut.append(NotatTegn(t: "~", stil: na))
                }
                i += 2
                continue
            }

            if c == "<" {
                if starterMed(i, "<u>"), !na.contains(.understrek) {
                    apne.append(Apen(merke: "<u>", stil: .understrek, start: ut.count))
                    na.insert(.understrek)
                    i += 3
                    continue
                }
                if starterMed(i, "</u>"), let ai = apne.lastIndex(where: { $0.merke == "<u>" }) {
                    apne.remove(at: ai)
                    na.remove(.understrek)
                    i += 4
                    continue
                }
                if starterMed(i, "<i>"), !na.contains(.kursiv) {
                    apne.append(Apen(merke: "<i>", stil: .kursiv, start: ut.count))
                    na.insert(.kursiv)
                    i += 3
                    continue
                }
                if starterMed(i, "</i>"), let ai = apne.lastIndex(where: { $0.merke == "<i>" }) {
                    apne.remove(at: ai)
                    na.remove(.kursiv)
                    i += 4
                    continue
                }
            }

            ut.append(NotatTegn(t: c, stil: na))
            i += 1
        }

        // Merker som aldri ble lukket, er vanlig tekst (f.eks. «2*3» eller «**» alene)
        for a in apne.reversed() {
            if a.start < ut.count {
                for j in a.start..<ut.count { ut[j].stil.remove(a.stil) }
            }
            let stil: NotatStil = a.start < ut.count ? ut[a.start].stil : []
            let merke = Array(a.merke).map { NotatTegn(t: $0, stil: stil) }
            ut.insert(contentsOf: merke, at: a.start)
        }
        return ut
    }

    /// Vanligvis uten «\». Bare når tegn i teksten ellers ville blitt lest som merker, settes «\» foran dem
    /// (og kursiv skrives <i>slik</i>), så det som lagres alltid leses tilbake likt.
    private static func skrivLinje(_ inn: [NotatTegn]) -> String {
        let ut = skrivRa(inn, vern: false)
        return erLik(lesLinje(ut), inn) ? ut : skrivRa(inn, vern: true)
    }

    private static func erLik(_ a: [NotatTegn], _ b: [NotatTegn]) -> Bool {
        if a.count != b.count { return false }
        for i in 0..<a.count {
            if a[i].t != b[i].t { return false }
            if !a[i].t.isWhitespace, a[i].stil != b[i].stil { return false }
        }
        return true
    }

    private static func skrivRa(_ inn: [NotatTegn], vern: Bool) -> String {
        var k = inn
        let n = k.count
        if n == 0 { return "" }

        // Mellomrom får bare stilen som tegnene på begge sider har, så et merke aldri står inntil et mellomrom
        var venstre: NotatStil? = nil
        var forrige: [NotatStil?] = Array(repeating: nil, count: n)
        for i in 0..<n {
            if k[i].t.isWhitespace { forrige[i] = venstre } else { venstre = k[i].stil }
        }
        var hoyre: NotatStil? = nil
        for i in stride(from: n - 1, through: 0, by: -1) {
            if k[i].t.isWhitespace {
                if let v = forrige[i], let h = hoyre { k[i].stil = v.intersection(h) } else { k[i].stil = [] }
            } else {
                hoyre = k[i].stil
            }
        }

        // Kursiv skrives _slik_ ved ordgrenser og *slik* midt i et ord
        var medUnderstrek = Array(repeating: false, count: n)
        var p = 0
        while p < n {
            if k[p].stil.contains(.kursiv) {
                var q = p
                while q < n, k[q].stil.contains(.kursiv) { q += 1 }
                let fri = (p == 0 || !erBokstav(k[p - 1].t)) && (q == n || !erBokstav(k[q].t))
                if fri, k[p].t != "_", k[q - 1].t != "_" {
                    for x in p..<q { medUnderstrek[x] = true }
                }
                p = q
            } else {
                p += 1
            }
        }

        let rekkefolge: [NotatStil] = [.fet, .kursiv, .understrek, .strek]
        var ut = ""
        var stabel: [Lag] = []
        for idx in 0..<n {
            let onsket = k[idx].stil
            if let lav = stabel.firstIndex(where: { !onsket.contains($0.stil) }) {
                for l in stabel[lav...].reversed() { ut += l.lukk }
                stabel.removeSubrange(lav...)
            }
            if !k[idx].t.isWhitespace {
                for s in rekkefolge {
                    if !onsket.contains(s) || stabel.contains(where: { $0.stil == s }) { continue }
                    if s == .fet {
                        ut += "**"
                        stabel.append(Lag(stil: s, lukk: "**"))
                    } else if s == .kursiv {
                        if vern {
                            ut += "<i>"
                            stabel.append(Lag(stil: s, lukk: "</i>"))
                        } else {
                            let m = medUnderstrek[idx] ? "_" : "*"
                            ut += m
                            stabel.append(Lag(stil: s, lukk: m))
                        }
                    } else if s == .understrek {
                        ut += "<u>"
                        stabel.append(Lag(stil: s, lukk: "</u>"))
                    } else {
                        ut += "~~"
                        stabel.append(Lag(stil: s, lukk: "~~"))
                    }
                }
            }
            if vern, vernetegn.contains(k[idx].t) { ut += "\\" }
            ut.append(k[idx].t)
        }
        for l in stabel.reversed() { ut += l.lukk }
        return ut
    }
}

/// Stil ↔ skrift og attributter (UIKit og AppKit)
enum NotatTekst {
    static var grunnFont: NotatFont {
        #if os(iOS)
        return UIFont.preferredFont(forTextStyle: .body)
        #else
        return NSFont.systemFont(ofSize: NSFont.systemFontSize)
        #endif
    }

    static var linjehoyde: CGFloat {
        let f = grunnFont
        #if os(iOS)
        return ceil(f.lineHeight)
        #else
        return ceil(f.ascender - f.descender + f.leading)
        #endif
    }

    static func font(_ stil: NotatStil) -> NotatFont {
        let g = grunnFont
        #if os(iOS)
        var trekk: UIFontDescriptor.SymbolicTraits = []
        if stil.contains(.fet) { trekk.insert(.traitBold) }
        if stil.contains(.kursiv) { trekk.insert(.traitItalic) }
        guard !trekk.isEmpty, let d = g.fontDescriptor.withSymbolicTraits(trekk) else { return g }
        return UIFont(descriptor: d, size: 0)
        #else
        var trekk: NSFontDescriptor.SymbolicTraits = []
        if stil.contains(.fet) { trekk.insert(.bold) }
        if stil.contains(.kursiv) { trekk.insert(.italic) }
        if trekk.isEmpty { return g }
        return NSFont(descriptor: g.fontDescriptor.withSymbolicTraits(trekk), size: g.pointSize) ?? g
        #endif
    }

    static func attributter(_ stil: NotatStil) -> [NSAttributedString.Key: Any] {
        var a: [NSAttributedString.Key: Any] = [.font: font(stil)]
        #if os(iOS)
        a[.foregroundColor] = UIColor.label
        #else
        a[.foregroundColor] = NSColor.labelColor
        #endif
        if stil.contains(.understrek) { a[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if stil.contains(.strek) { a[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        return a
    }

    static func stil(_ attr: [NSAttributedString.Key: Any]) -> NotatStil {
        var s: NotatStil = []
        if let f = attr[.font] as? NotatFont {
            let trekk = f.fontDescriptor.symbolicTraits
            #if os(iOS)
            if trekk.contains(.traitBold) { s.insert(.fet) }
            if trekk.contains(.traitItalic) { s.insert(.kursiv) }
            #else
            if trekk.contains(.bold) { s.insert(.fet) }
            if trekk.contains(.italic) { s.insert(.kursiv) }
            #endif
        }
        if let u = attr[.underlineStyle] as? Int, u != 0 { s.insert(.understrek) }
        if let u = attr[.strikethroughStyle] as? Int, u != 0 { s.insert(.strek) }
        return s
    }

    /// Markdown → tekst med skrift og streker
    static func bygg(_ md: String) -> NSAttributedString {
        let ut = NSMutableAttributedString()
        var bit = ""
        var bitStil: NotatStil = []
        for t in NotatMarkdown.les(md) {
            if t.stil != bitStil, !bit.isEmpty {
                ut.append(NSAttributedString(string: bit, attributes: attributter(bitStil)))
                bit = ""
            }
            bitStil = t.stil
            bit.append(t.t)
        }
        if !bit.isEmpty { ut.append(NSAttributedString(string: bit, attributes: attributter(bitStil))) }
        return ut
    }

    /// Tekst med skrift og streker → markdown
    static func markdown(_ tekst: NSAttributedString) -> String {
        var tegn: [NotatTegn] = []
        tekst.enumerateAttributes(in: NSRange(location: 0, length: tekst.length), options: []) { attr, omrade, _ in
            let s = stil(attr)
            for c in tekst.attributedSubstring(from: omrade).string { tegn.append(NotatTegn(t: c, stil: s)) }
        }
        return NotatMarkdown.skriv(tegn)
    }

    /// Slår stilen av hvis hele området har den, ellers på
    static func veksle(_ hva: NotatStil, i lager: NSMutableAttributedString, omrade: NSRange) {
        var biter: [(NSRange, NotatStil)] = []
        lager.enumerateAttributes(in: omrade, options: []) { attr, omr, _ in
            biter.append((omr, stil(attr)))
        }
        let alle = !biter.contains(where: { !$0.1.contains(hva) })
        lager.beginEditing()
        for (omr, gammel) in biter {
            var ny = gammel
            if alle { ny.remove(hva) } else { ny.insert(hva) }
            lager.setAttributes(attributter(ny), range: omr)
        }
        lager.endEditing()
    }
}

/// Notatfeltet. `tekst` er markdown, så autolagringen og `folgServer` virker som med et vanlig tekstfelt.
struct NotatFelt: View {
    let hint: String
    @Binding var tekst: String
    var minLinjer: Int

    init(_ hint: String, tekst: Binding<String>, minLinjer: Int = 3) {
        self.hint = hint
        self._tekst = tekst
        self.minLinjer = minLinjer
    }

    private var hintFarge: Color {
        #if os(iOS)
        Color(uiColor: .placeholderText)
        #else
        Color(nsColor: .placeholderTextColor)
        #endif
    }

    var body: some View {
        NotatRedigerer(tekst: $tekst, hint: hint, minHoyde: CGFloat(minLinjer) * NotatTekst.linjehoyde)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .overlay(alignment: .topLeading) {
                if tekst.isEmpty {
                    Text(hint).foregroundStyle(hintFarge).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }
}

#if os(iOS)

/// Tekstfeltet på iPhone: Fet, Kursiv, Understrek og «Ferdig» over tastaturet. Systemets «Format» i tekstmenyen
/// og ⌘B/⌘I/⌘U på et tastatur går gjennom de samme funksjonene.
final class NotatUITextView: UITextView {
    var vedEndring: (() -> Void)?
    private var fetKnapp: UIBarButtonItem?
    private var kursivKnapp: UIBarButtonItem?
    private var understrekKnapp: UIBarButtonItem?

    func lagLinje() {
        let linje = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        let fet = UIBarButtonItem(image: UIImage(systemName: "bold"), style: .plain, target: self, action: #selector(trykkFet))
        fet.accessibilityLabel = "Fet"
        let kursiv = UIBarButtonItem(image: UIImage(systemName: "italic"), style: .plain, target: self, action: #selector(trykkKursiv))
        kursiv.accessibilityLabel = "Kursiv"
        let understrek = UIBarButtonItem(image: UIImage(systemName: "underline"), style: .plain, target: self, action: #selector(trykkUnderstrek))
        understrek.accessibilityLabel = "Understrek"
        let luft = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let ferdig = UIBarButtonItem(title: "Ferdig", style: .plain, target: self, action: #selector(trykkFerdig))
        linje.items = [fet, kursiv, understrek, luft, ferdig]
        linje.sizeToFit()
        fetKnapp = fet
        kursivKnapp = kursiv
        understrekKnapp = understrek
        inputAccessoryView = linje
    }

    func veksle(_ hva: NotatStil) {
        let omrade = selectedRange
        if omrade.length > 0 {
            NotatTekst.veksle(hva, i: textStorage, omrade: omrade)
            selectedRange = omrade
            vedEndring?()
        } else {
            var s = NotatTekst.stil(typingAttributes)
            if s.contains(hva) { s.remove(hva) } else { s.insert(hva) }
            typingAttributes = NotatTekst.attributter(s)
        }
        oppdaterKnapper()
    }

    /// Knappene over tastaturet viser hva som er slått på der markøren står
    func oppdaterKnapper() {
        let omrade = selectedRange
        var s = NotatTekst.stil(typingAttributes)
        if omrade.length > 0, omrade.location < textStorage.length {
            s = NotatTekst.stil(textStorage.attributes(at: omrade.location, effectiveRange: nil))
        }
        fetKnapp?.isSelected = s.contains(.fet)
        kursivKnapp?.isSelected = s.contains(.kursiv)
        understrekKnapp?.isSelected = s.contains(.understrek)
    }

    @objc private func trykkFet() { veksle(.fet) }
    @objc private func trykkKursiv() { veksle(.kursiv) }
    @objc private func trykkUnderstrek() { veksle(.understrek) }
    @objc private func trykkFerdig() { resignFirstResponder() }

    override func toggleBoldface(_ sender: Any?) { veksle(.fet) }
    override func toggleItalics(_ sender: Any?) { veksle(.kursiv) }
    override func toggleUnderline(_ sender: Any?) { veksle(.understrek) }

    /// Lim inn som ren tekst, så skrift og farger fra andre apper ikke følger med
    override func paste(_ sender: Any?) {
        if let s = UIPasteboard.general.string {
            insertText(s)
        } else {
            super.paste(sender)
        }
    }
}

private struct NotatRedigerer: UIViewRepresentable {
    @Binding var tekst: String
    let hint: String
    let minHoyde: CGFloat

    func makeCoordinator() -> Koordinator { Koordinator(self) }

    func makeUIView(context: Context) -> NotatUITextView {
        let v = NotatUITextView()
        let k = context.coordinator
        v.delegate = k
        v.backgroundColor = .clear
        v.isScrollEnabled = false
        v.textContainerInset = .zero
        v.textContainer.lineFragmentPadding = 0
        v.allowsEditingTextAttributes = true
        v.adjustsFontForContentSizeCategory = true
        v.font = NotatTekst.grunnFont
        v.textColor = UIColor.label
        v.accessibilityLabel = hint
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.lagLinje()
        v.vedEndring = { [weak v, weak k] in
            if let v, let k { k.endret(v) }
        }
        k.last(tekst, i: v)
        return v
    }

    func updateUIView(_ uiView: NotatUITextView, context: Context) {
        context.coordinator.forelder = self
        if tekst != context.coordinator.sistMd { context.coordinator.last(tekst, i: uiView) }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: NotatUITextView, context: Context) -> CGSize? {
        guard let bredde = proposal.width, bredde > 0, bredde.isFinite else { return nil }
        let h = uiView.sizeThatFits(CGSize(width: bredde, height: CGFloat.greatestFiniteMagnitude)).height
        return CGSize(width: bredde, height: max(ceil(h), minHoyde))
    }

    final class Koordinator: NSObject, UITextViewDelegate {
        var forelder: NotatRedigerer
        /// Markdownen feltet viser nå – teksten leses bare inn på nytt når den endres et annet sted
        var sistMd = ""

        init(_ forelder: NotatRedigerer) { self.forelder = forelder }

        func last(_ md: String, i v: NotatUITextView) {
            let valg = v.selectedRange
            let gammel = v.textStorage.string
            if md.isEmpty {
                v.text = ""
                v.font = NotatTekst.grunnFont
                v.textColor = UIColor.label
            } else {
                v.attributedText = NotatTekst.bygg(md)
            }
            v.typingAttributes = NotatTekst.attributter([])
            if v.isFirstResponder {
                v.selectedRange = NSRange(location: Flettegrunnlag.markor(valg.location, gammel: gammel, ny: v.textStorage.string), length: 0)
            }
            sistMd = md
            v.invalidateIntrinsicContentSize()
        }

        func endret(_ v: NotatUITextView) {
            let md = NotatTekst.markdown(v.attributedText)
            sistMd = md
            if forelder.tekst != md { forelder.tekst = md }
            v.invalidateIntrinsicContentSize()
        }

        func textViewDidChange(_ textView: UITextView) {
            if let v = textView as? NotatUITextView { endret(v) }
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            (textView as? NotatUITextView)?.oppdaterKnapper()
        }
    }
}

#else

/// Tekstfeltet på Mac: ⌘B, ⌘I og ⌘U (også i menyen «Format», se MoteKommandoer i mote-mac).
final class NotatNSTextView: NSTextView {
    func veksle(_ hva: NotatStil) {
        let omrade = selectedRange()
        if omrade.length > 0, let lager = textStorage {
            guard shouldChangeText(in: omrade, replacementString: nil) else { return }
            NotatTekst.veksle(hva, i: lager, omrade: omrade)
            didChangeText()
        } else {
            var s = NotatTekst.stil(typingAttributes)
            if s.contains(hva) { s.remove(hva) } else { s.insert(hva) }
            typingAttributes = NotatTekst.attributter(s)
        }
    }

    @objc func notatFet(_ sender: Any?) { veksle(.fet) }
    @objc func notatKursiv(_ sender: Any?) { veksle(.kursiv) }
    @objc func notatUnderstrek(_ sender: Any?) { veksle(.understrek) }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self,
           event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           let tast = event.charactersIgnoringModifiers?.lowercased() {
            if tast == "b" { veksle(.fet); return true }
            if tast == "i" { veksle(.kursiv); return true }
            if tast == "u" { veksle(.understrek); return true }
        }
        return super.performKeyEquivalent(with: event)
    }

    /// Lim inn som ren tekst, så skrift og farger fra andre programmer ikke følger med
    override func paste(_ sender: Any?) { pasteAsPlainText(sender) }
}

private struct NotatRedigerer: NSViewRepresentable {
    @Binding var tekst: String
    let hint: String
    let minHoyde: CGFloat

    func makeCoordinator() -> Koordinator { Koordinator(self) }

    func makeNSView(context: Context) -> NotatNSTextView {
        let v = NotatNSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: minHoyde))
        v.delegate = context.coordinator
        v.isRichText = true
        v.importsGraphics = false
        v.allowsUndo = true
        v.drawsBackground = false
        v.usesFontPanel = false
        v.usesRuler = false
        v.isVerticallyResizable = false
        v.isHorizontallyResizable = false
        v.textContainerInset = NSSize(width: 0, height: 0)
        v.textContainer?.lineFragmentPadding = 0
        v.textContainer?.widthTracksTextView = true
        v.textContainer?.heightTracksTextView = false
        v.textContainer?.size = NSSize(width: 200, height: CGFloat.greatestFiniteMagnitude)
        v.font = NotatTekst.grunnFont
        v.textColor = NSColor.labelColor
        v.setAccessibilityLabel(hint)
        context.coordinator.last(tekst, i: v)
        return v
    }

    func updateNSView(_ nsView: NotatNSTextView, context: Context) {
        context.coordinator.forelder = self
        if tekst != context.coordinator.sistMd { context.coordinator.last(tekst, i: nsView) }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NotatNSTextView, context: Context) -> CGSize? {
        guard let bredde = proposal.width, bredde > 0, bredde.isFinite else { return nil }
        let tekst = nsView.attributedString()
        var h = tekst.boundingRect(with: NSSize(width: bredde, height: CGFloat.greatestFiniteMagnitude),
                                   options: [.usesLineFragmentOrigin, .usesFontLeading]).height
        // Plass til linja markøren står på når teksten er tom eller slutter med linjeskift
        if tekst.length == 0 || tekst.string.hasSuffix("\n") { h += NotatTekst.linjehoyde }
        return CGSize(width: bredde, height: max(ceil(h) + 2, minHoyde))
    }

    final class Koordinator: NSObject, NSTextViewDelegate {
        var forelder: NotatRedigerer
        /// Markdownen feltet viser nå – teksten leses bare inn på nytt når den endres et annet sted
        var sistMd = ""

        init(_ forelder: NotatRedigerer) { self.forelder = forelder }

        func last(_ md: String, i v: NotatNSTextView) {
            let valg = v.selectedRange()
            let gammel = v.string
            v.textStorage?.setAttributedString(NotatTekst.bygg(md))
            v.typingAttributes = NotatTekst.attributter([])
            if v.window?.firstResponder === v {
                v.setSelectedRange(NSRange(location: Flettegrunnlag.markor(valg.location, gammel: gammel, ny: v.string), length: 0))
            }
            sistMd = md
            v.invalidateIntrinsicContentSize()
        }

        func textDidChange(_ notification: Notification) {
            guard let v = notification.object as? NotatNSTextView else { return }
            let md = NotatTekst.markdown(v.attributedString())
            sistMd = md
            if forelder.tekst != md { forelder.tekst = md }
            v.invalidateIntrinsicContentSize()
        }
    }
}

#endif
