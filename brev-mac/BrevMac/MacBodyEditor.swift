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
    /// ⌘V med et kopiert bilde eller filer fra Finder: legges ved e-posten (Tor 6.12.2026).
    /// antallVedlegg brukes til navnet «Bilde N».
    var onPasteFiles: ([Attachment]) -> Void = { _ in }
    var antallVedlegg: Int = 0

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
        tv.limInn = { [weak coordinator = context.coordinator] in
            guard let parent = coordinator?.parent else { return false }
            let filer = LimInnBilde.vedlegg(start: parent.antallVedlegg + 1)
            guard !filer.isEmpty else { return false }
            parent.onPasteFiles(filer)
            return true
        }
        tv.delegate = context.coordinator
        tv.font = .preferredFont(forTextStyle: .body)
        tv.textContainerInset = NSSize(width: 12, height: 12)
        tv.isRichText = rich
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.drawsBackground = false
        scroll.drawsBackground = false
        tv.string = text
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
                // Tilbake til ren tekst: fjern formateringen
                let plain = tv.string
                tv.string = plain
                tv.font = .preferredFont(forTextStyle: .body)
            } else {
                context.coordinator.changed(tv)
            }
        }
        if tv.string != text {
            let sel = tv.selectedRange()
            tv.string = text
            tv.font = .preferredFont(forTextStyle: .body)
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
            if parent.rich, let storage = tv.textStorage { parent.onRichHTML(RikTekst.html(storage)) }
        }
    }
}

/// NSTextView der ⌘V med et bilde eller filer på utklippstavla legger dem ved i stedet for å lime inn tekst
final class LimInnNSTextView: NSTextView {
    /// Returnerer true hvis noe ble lagt ved
    var limInn: () -> Bool = { false }

    override func paste(_ sender: Any?) {
        if !limInn() { super.paste(sender) }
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
