import SwiftUI
import UIKit
import SwiftMail

/// Teksten i skrivevinduet som ekte UITextView (Tor 2.12.2026). SwiftUI sin TextEditor hoppet nedover
/// ved hvert tegn når markøren sto øverst over sitatet. UIKit holder markøren synlig og gir luft under teksten.
struct BodyTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    /// Markøren øverst første gang (svar og videresending)
    var cursorAtStart: Bool
    /// ⇧Tab på tastatur går tilbake til Emne (Tor 16.12.2026)
    var onBacktab: () -> Void = {}
    /// Ruller du i teksten (fingeren drar), kalles denne – toppen foldes da sammen
    var onUserScroll: () -> Void = {}
    /// Formatert tekst: fet, kursiv, understreket (av som standard, Tor 2.12.2026)
    var rich = false
    /// HTML-utgaven av teksten når formatering er på
    var onRichHTML: (String) -> Void = { _ in }
    /// Et kopiert bilde er limt inn i teksten: slå på formatering (Tor 6.12.2026)
    var onPasteImages: () -> Void = {}
    /// En kopiert fil (PDF o.l.) er limt inn: legges ved e-posten (Tor 11.12.2026)
    var onPasteFiles: ([Attachment]) -> Void = { _ in }
    /// Bildene som ligger inni teksten nå (sendes som inline-vedlegg)
    var onInlineImages: ([Attachment]) -> Void = { _ in }
    /// Bildene som skal settes inn igjen der teksten har U+FFFC (kladd eller minimert utkast)
    var startBilder: [Attachment] = []

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = LimInnTextView()
        view.onPasteImages = { [weak coordinator = context.coordinator] in coordinator?.parent.onPasteImages() }
        view.onPasteFiles = { [weak coordinator = context.coordinator] in coordinator?.parent.onPasteFiles($0) }
        view.onBacktab = { [weak coordinator = context.coordinator] in coordinator?.parent.onBacktab() }
        view.delegate = context.coordinator
        view.font = UIFont.preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.backgroundColor = .clear
        view.textColor = .label
        // Luft under siste linje, så du kan rulle teksten et stykke opp (som Spark). Lufta ligger i selve
        // teksten (textContainerInset), ikke i contentInset: UIKit regner contentInset som skjult område, og
        // med tastaturet oppe på den ytre skjermen var det nesten ikke plass igjen til markøren – teksten ble
        // rullet opp og ut av syne for hvert tegn (Tor 2.12.2026).
        view.textContainerInset = UIEdgeInsets(top: 8, left: 12, bottom: 240, right: 12)
        view.keyboardDismissMode = .interactive
        view.alwaysBounceVertical = true
        view.autocapitalizationType = .sentences
        view.dataDetectorTypes = []
        if text.contains("\u{FFFC}"), !startBilder.isEmpty {
            view.attributedText = LimInnBilde.gjenoppbygd(text, bilder: startBilder,
                                                          attributter: [.font: view.font as Any, .foregroundColor: UIColor.label])
        } else {
            view.text = text
        }
        context.coordinator.textView = view
        apply(rich: rich, to: view, context.coordinator)
        return view
    }

    private func apply(rich: Bool, to view: UITextView, _ c: Coordinator) {
        guard view.allowsEditingTextAttributes != rich || (rich && view.inputAccessoryView == nil) else { return }
        if !rich, view.text.contains("\u{FFFC}") {
            // Ren tekst kan ikke vise bilder: ta dem ut av teksten
            view.text = view.text.replacingOccurrences(of: "\u{FFFC}", with: "")
            c.changed(view)
        }
        view.allowsEditingTextAttributes = rich
        view.inputAccessoryView = rich ? c.formatBar() : nil
        if view.isFirstResponder { view.reloadInputViews() }
        if rich { c.changed(view) }
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        apply(rich: rich, to: view, context.coordinator)
        if view.text != text {
            let gammel = view.text ?? ""
            let lengde = (text as NSString).length, gammelLengde = (gammel as NSString).length
            if gammel.contains("\u{FFFC}"), lengde > gammelLengde, text.hasSuffix(gammel) {
                // Delt tekst lagt foran i et utkast med bilder i teksten: settes inn foran, så bildene blir
                // (Tor 12.12.2026: teksten forsvant når tekst og bilde ble delt inn i Brev)
                let foran = (text as NSString).substring(to: lengde - gammelLengde)
                let selected = view.selectedRange
                let ny = NSMutableAttributedString(attributedString: view.attributedText)
                ny.insert(NSAttributedString(string: foran, attributes: [.font: UIFont.preferredFont(forTextStyle: .body),
                                                                         .foregroundColor: UIColor.label]), at: 0)
                view.attributedText = ny
                view.selectedRange = NSRange(location: min(selected.location + (foran as NSString).length, lengde), length: 0)
                let c = context.coordinator
                DispatchQueue.main.async { [weak view] in if let view { c.changed(view) } }
            } else {
                let selected = view.selectedRange
                view.text = text
                view.selectedRange = NSRange(location: min(selected.location, lengde), length: 0)
            }
        }
        if isFocused && !view.isFirstResponder {
            Task { @MainActor in
                view.becomeFirstResponder()
                if cursorAtStart && !context.coordinator.placedCursor {
                    context.coordinator.placedCursor = true
                    view.selectedRange = NSRange(location: 0, length: 0)
                    view.setContentOffset(CGPoint(x: 0, y: -view.adjustedContentInset.top), animated: false)
                }
            }
        } else if !isFocused && view.isFirstResponder {
            view.resignFirstResponder()
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: BodyTextView
        var placedCursor = false
        weak var textView: UITextView?
        init(_ parent: BodyTextView) { self.parent = parent }

        func textViewDidChange(_ textView: UITextView) { changed(textView) }

        func changed(_ textView: UITextView) {
            parent.text = textView.text
            // allowsEditingTextAttributes er på med en gang et bilde limes inn, før parent.rich rekker å bli oppdatert
            if parent.rich || textView.allowsEditingTextAttributes {
                let rik = RikTekst.htmlOgBilder(textView.attributedText)
                parent.onRichHTML(rik.html)
                parent.onInlineImages(rik.bilder)
            }
        }

        /// Linja over tastaturet når formatering er på: fet, kursiv, understreket og punktliste
        func formatBar() -> UIToolbar {
            let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
            func knapp(_ symbol: String, _ navn: String, _ gjør: @escaping (UITextView) -> Void) -> UIBarButtonItem {
                let item = UIBarButtonItem(image: UIImage(systemName: symbol), primaryAction: UIAction { [weak self] _ in
                    guard let self, let tv = self.textView else { return }
                    gjør(tv)
                    self.changed(tv)
                })
                item.accessibilityLabel = navn
                return item
            }
            bar.items = [
                knapp("bold", "Fet") { $0.toggleBoldface(nil) },
                knapp("italic", "Kursiv") { $0.toggleItalics(nil) },
                knapp("underline", "Understreket") { $0.toggleUnderline(nil) },
                knapp("list.bullet", "Punktliste") { tv in
                    let ns = tv.text as NSString
                    let start = ns.lineRange(for: NSRange(location: tv.selectedRange.location, length: 0)).location
                    tv.textStorage.insert(NSAttributedString(string: "• ", attributes: tv.typingAttributes), at: start)
                    tv.selectedRange = NSRange(location: tv.selectedRange.location + 2, length: 0)
                },
                .flexibleSpace(),
            ]
            return bar
        }
        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isFocused { parent.isFocused = true }
            if parent.cursorAtStart && !placedCursor {
                placedCursor = true
                textView.selectedRange = NSRange(location: 0, length: 0)
            }
        }
        func textViewDidEndEditing(_ textView: UITextView) { if parent.isFocused { parent.isFocused = false } }
        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { parent.onUserScroll() }
    }
}

/// UITextView der Lim inn med et bilde på utklippstavla setter bildet inn i teksten der markøren står,
/// som i Mail og Gmail (Tor 6.12.2026). Formatering slås på, fordi bilder krever formatert e-post.
/// Lim inn-valget i menyen vises også når det bare er et bilde der.
final class LimInnTextView: UITextView {
    var onPasteImages: () -> Void = {}
    var onPasteFiles: ([Attachment]) -> Void = { _ in }
    var onBacktab: () -> Void = {}

    /// ⇧Tab på tastatur: tilbake til Emne (Tor 16.12.2026)
    override var keyCommands: [UIKeyCommand]? {
        let tilbake = UIKeyCommand(input: "\t", modifierFlags: .shift, action: #selector(tilEmne))
        tilbake.wantsPriorityOverSystemBehavior = true
        return (super.keyCommands ?? []) + [tilbake]
    }

    @objc private func tilEmne() { onBacktab() }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        // Bare hasImages her: å lese teksten på tavla (harBilde) gir iOS-spørsmålet «Brev ønsker å lime inn» hver gang menyen vises
        if action == #selector(paste(_:)), UIPasteboard.general.hasImages || LimInnBilde.harFil { return true }
        return super.canPerformAction(action, withSender: sender)
    }

    override func paste(_ sender: Any?) {
        // En kopiert PDF eller annen fil legges ved e-posten (Tor 11.12.2026)
        if LimInnBilde.harFil {
            let filer = LimInnBilde.filer(start: 1)
            if !filer.isEmpty { return onPasteFiles(filer) }
        }
        guard LimInnBilde.harBilde else { return super.paste(sender) }
        var antall = 0
        textStorage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: textStorage.length)) { v, _, _ in
            if v != nil { antall += 1 }
        }
        let bilder = LimInnBilde.bilder(start: antall + 1)
        guard !bilder.isEmpty else { return }
        allowsEditingTextAttributes = true
        let markør = LimInnBilde.settInn(bilder, i: textStorage, ved: selectedRange, attributter: typingAttributes)
        selectedRange = NSRange(location: markør, length: 0)
        scrollRangeToVisible(selectedRange)
        delegate?.textViewDidChange?(self)
        onPasteImages()
    }
}
