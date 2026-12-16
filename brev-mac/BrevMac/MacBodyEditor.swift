import SwiftUI
import AppKit
import SwiftMail

/// Teksten i skrivevinduet. Ren tekst som standard; med formatering på kan du bruke ⌘B, ⌘I og ⌘U
/// (Format-menyen) og knappene over teksten (Tor 2.12.2026).
struct MacBodyEditor: NSViewRepresentable {
    @Binding var text: String
    var rich: Bool
    /// Markøren øverst i teksten med en gang vinduet åpnes (svar: bare begynn å skrive, Tor 2.12.2026)
    var startFokus: Bool = false
    var onRichHTML: (String) -> Void
    /// ⌘V med andre filer enn bilder fra Finder: legges ved e-posten (Tor 6.12.2026)
    var onPasteFiles: ([Attachment]) -> Void = { _ in }
    /// Filer dratt inn i teksten fra Finder: legges ved som vedlegg, ikke som filsti (Tor 16.12.2026)
    var onDropFiles: ([URL]) -> Void = { _ in }
    /// ⇧Tab i teksten går tilbake til Emne, slik Tab går fra Emne til teksten (Tor 16.12.2026)
    var onBacktab: () -> Void = {}
    /// ⌘V med et bilde: bildet settes inn i teksten, og formatering slås på (som Mail og Gmail)
    var onPasteImages: () -> Void = {}
    /// Bildene som ligger inni teksten nå (sendes som inline-vedlegg)
    var onInlineImages: ([Attachment]) -> Void = { _ in }
    /// Bildene som skal settes inn igjen der teksten har U+FFFC (kladd eller minimert utkast)
    var startBilder: [Attachment] = []

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        // Som NSTextView.scrollableTextView(), men med LimInnNSTextView så ⌘V kan legge ved bilder
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        let size = scroll.contentSize
        let tv = LimInnNSTextView(frame: NSRect(origin: .zero, size: size))
        tv.minSize = NSSize(width: 0, height: size.height)
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.containerSize = NSSize(width: size.width, height: CGFloat.greatestFiniteMagnitude)
        tv.textContainer?.widthTracksTextView = true
        scroll.documentView = tv
        tv.onPasteFiles = { [weak coordinator = context.coordinator] in coordinator?.parent.onPasteFiles($0) }
        tv.onPasteImages = { [weak coordinator = context.coordinator] in coordinator?.parent.onPasteImages() }
        tv.onDropFiles = { [weak coordinator = context.coordinator] in coordinator?.parent.onDropFiles($0) }
        tv.onBacktab = { [weak coordinator = context.coordinator] in coordinator?.parent.onBacktab() }
        tv.delegate = context.coordinator
        tv.font = .preferredFont(forTextStyle: .body)
        tv.textContainerInset = NSSize(width: 12, height: 12)
        tv.isRichText = rich
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.drawsBackground = false
        scroll.drawsBackground = false
        if text.contains("\u{FFFC}"), !startBilder.isEmpty, let lager = tv.textStorage {
            lager.setAttributedString(LimInnBilde.gjenoppbygd(text, bilder: startBilder,
                                                              attributter: [.font: NSFont.preferredFont(forTextStyle: .body),
                                                                            .foregroundColor: NSColor.textColor]))
        } else {
            tv.string = text
        }
        context.coordinator.textView = tv
        if startFokus {
            // Vinduet må finnes før teksten kan få markøren
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                tv.window?.makeFirstResponder(tv)
                tv.setSelectedRange(NSRange(location: 0, length: 0))
                tv.scrollRangeToVisible(NSRange(location: 0, length: 0))
            }
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scroll.documentView as? NSTextView else { return }
        if tv.isRichText != rich {
            tv.isRichText = rich
            if !rich {
                // Tilbake til ren tekst: fjern formateringen (og bildene, ren tekst kan ikke vise dem)
                let plain = tv.string.replacingOccurrences(of: "\u{FFFC}", with: "")
                tv.string = plain
                tv.font = .preferredFont(forTextStyle: .body)
            } else {
                context.coordinator.changed(tv)
            }
        }
        if tv.string != text {
            let sel = tv.selectedRange()
            if tv.isRichText, let storage = tv.textStorage {
                // Med formatering: bytt bare det som er endret (f.eks. signaturen når «Fra» byttes), så fet,
                // kursiv og innlimte bilder blir stående, og HTML-en som sendes følger med (gj-b12-07)
                let gammel = tv.string as NSString
                let ny = text as NSString
                let maks = min(gammel.length, ny.length)
                var start = 0
                while start < maks && gammel.character(at: start) == ny.character(at: start) { start += 1 }
                var slutt = 0
                while slutt < maks - start
                        && gammel.character(at: gammel.length - 1 - slutt) == ny.character(at: ny.length - 1 - slutt) {
                    slutt += 1
                }
                let område = NSRange(location: start, length: gammel.length - start - slutt)
                let inn = ny.substring(with: NSRange(location: start, length: ny.length - start - slutt))
                storage.replaceCharacters(in: område, with: inn)
                let koordinator = context.coordinator
                DispatchQueue.main.async { koordinator.changed(tv) }
            } else {
                tv.string = text
                tv.font = .preferredFont(forTextStyle: .body)
            }
            tv.setSelectedRange(NSRange(location: min(sel.location, (text as NSString).length), length: 0))
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MacBodyEditor
        weak var textView: NSTextView?
        init(_ parent: MacBodyEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            changed(tv)
        }

        func changed(_ tv: NSTextView) {
            parent.text = tv.string
            // isRichText slås på med en gang et bilde limes inn, før parent.rich rekker å bli oppdatert
            if parent.rich || tv.isRichText, let storage = tv.textStorage {
                let rik = RikTekst.htmlOgBilder(storage)
                parent.onRichHTML(rik.html)
                parent.onInlineImages(rik.bilder)
            }
        }
    }
}

/// NSTextView der ⌘V med et bilde setter bildet inn i teksten der markøren står (som Mail og Gmail),
/// og andre filer fra Finder legges ved. Vanlig tekst limes inn som før (Tor 6.12.2026).
final class LimInnNSTextView: NSTextView {
    var onPasteFiles: ([Attachment]) -> Void = { _ in }
    var onPasteImages: () -> Void = {}
    var onDropFiles: ([URL]) -> Void = { _ in }
    var onBacktab: () -> Void = {}

    /// ⇧Tab: tilbake til Emne (Tor 16.12.2026)
    override func insertBacktab(_ sender: Any?) { onBacktab() }

    /// Filer fra Finder sluppet i teksten blir vedlegg, som når du slipper dem ellers i vinduet.
    /// Før satte tekstfeltet inn filstien («/Users/…/fil.pdf») der du slapp (Tor 16.12.2026).
    private func filer(_ info: NSDraggingInfo) -> [URL] {
        let urler = info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                                        options: [.urlReadingFileURLsOnly: true]) as? [URL]
        return urler ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        filer(sender).isEmpty ? super.draggingEntered(sender) : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        filer(sender).isEmpty ? super.draggingUpdated(sender) : .copy
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        filer(sender).isEmpty ? super.prepareForDragOperation(sender) : true
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urler = filer(sender)
        guard !urler.isEmpty else { return super.performDragOperation(sender) }
        onDropFiles(urler)
        return true
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {
        if let sender, !filer(sender).isEmpty { return }
        super.concludeDragOperation(sender)
    }

    /// Lim inn skal virke også når tavla bare har en fil (kopiert PDF) – Tor 11.12.2026
    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(paste(_:)),
           NSPasteboard.general.types?.contains(where: { LimInnBilde.erFiltype($0.rawValue) }) == true { return true }
        return super.validateUserInterfaceItem(item)
    }

    override func paste(_ sender: Any?) {
        guard let lager = textStorage else { return super.paste(sender) }
        var antall = 0
        lager.enumerateAttribute(.attachment, in: NSRange(location: 0, length: lager.length)) { v, _, _ in
            if v != nil { antall += 1 }
        }
        let innhold = LimInnBilde.innhold(start: antall + 1)
        if innhold.bilder.isEmpty && innhold.filer.isEmpty { return super.paste(sender) }
        if !innhold.filer.isEmpty { onPasteFiles(innhold.filer) }
        guard !innhold.bilder.isEmpty else { return }
        isRichText = true
        let område = selectedRange()
        guard shouldChangeText(in: område, replacementString: nil) else { return }
        let markør = LimInnBilde.settInn(innhold.bilder, i: lager, ved: område, attributter: typingAttributes)
        didChangeText()
        setSelectedRange(NSRange(location: markør, length: 0))
        scrollRangeToVisible(selectedRange())
        onPasteImages()
    }
}

/// Knappene for formatering over teksten (bare når formatering er på)
struct MacFormatBar: View {
    var body: some View {
        HStack(spacing: 4) {
            knapp("bold", "Fet (⌘B)") { NSFontManager.shared.addFontTrait(Self.trait(.boldFontMask)) }
            knapp("italic", "Kursiv (⌘I)") { NSFontManager.shared.addFontTrait(Self.trait(.italicFontMask)) }
            knapp("underline", "Understreket (⌘U)") { NSApp.sendAction(#selector(NSText.underline(_:)), to: nil, from: nil) }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func knapp(_ symbol: String, _ navn: String, _ gjør: @escaping () -> Void) -> some View {
        Button(action: gjør) { Image(systemName: symbol).frame(width: 24, height: 20) }
            .buttonStyle(.borderless)
            .help(navn)
            .accessibilityLabel(navn)
    }

    /// NSFontManager bruker en «avsender» med tag for hvilken egenskap som skal slås av/på
    private static func trait(_ mask: NSFontTraitMask) -> NSMenuItem {
        let item = NSMenuItem()
        item.tag = Int(mask.rawValue)
        return item
    }
}
