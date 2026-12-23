import SwiftUI
import UIKit
import QuickLook
import PDFKit
import UniformTypeIdentifiers
import Photos
import Felles

/// Forhåndsvisning av vedlegg (Quick Look) der bilder kan sveipes ned for å lukkes,
/// som i Bilder og Mail (Tor 6.12.2026). Erstatter SwiftUIs `.quickLookPreview`,
/// som ikke lar seg dra ned.
/// Dra ned virker når bildet ikke er zoomet inn; er det zoomet, ruller du i bildet som før.
/// PDF og andre filer oppfører seg som før (lukkes med Ferdig), så rullingen i dem ikke forstyrres.
///
/// Med `alle` kan du bla mellom vedleggene (Tor 8.12.2026): sveip sidelengs som i Bilder,
/// eller trykk på pilene ‹ › på sidene. `url` er det som vises først.
extension View {
    func vedleggsvisning(_ url: Binding<URL?>, alle: [URL] = []) -> some View {
        background(VedleggsvisningAnker(url: url, alle: alle).frame(width: 0, height: 0).allowsHitTesting(false))
    }
}

private struct VedleggsvisningAnker: UIViewControllerRepresentable {
    @Binding var url: URL?
    var alle: [URL]

    func makeCoordinator() -> Koordinator { Koordinator() }
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ vc: UIViewController, context: Context) {
        let k = context.coordinator
        let binding = $url
        k.lukket = { binding.wrappedValue = nil }
        if let url {
            guard k.vist == nil, !k.paVei else { return }
            k.paVei = true
            let liste = alle.contains(url) ? alle : [url]
            DispatchQueue.main.async { k.vis(url, alle: liste, fra: vc) }
        } else if let vist = k.vist {
            k.vist = nil
            vist.dismiss(animated: true)
        }
    }

    final class Koordinator: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate, UIGestureRecognizerDelegate {
        var lukket: (() -> Void)?
        var vist: QLPreviewController?
        var paVei = false
        private var filer: [URL] = []
        private var forrigeKnapp: UIButton?
        private var nesteKnapp: UIButton?
        private var lagreKnapp: UIButton?
        /// Del-knappen til bildevisningen (Quick Look), for å følge med på når knappene vises
        private weak var delKnapp: UIView?
        /// Trykk på bildet skjuler alle knappene, trykk igjen viser dem (Tor 15.12.2026)
        private var knapperSkjult = false
        private var indeksVakt: NSKeyValueObservation?
        private var autoutfyllIndeks: NSKeyValueObservation?
        private var autoutfyllOppgave: Task<Void, Never>?

        func vis(_ url: URL, alle: [URL], fra anker: UIViewController) {
            paVei = false
            guard let rot = anker.view.window?.rootViewController else { lukket?(); return }
            var topp = rot
            while let neste = topp.presentedViewController, !neste.isBeingDismissed { topp = neste }

            filer = alle
            let ql = QLPreviewController()
            ql.dataSource = self
            ql.delegate = self
            ql.currentPreviewItemIndex = alle.firstIndex(of: url) ?? 0
            // Over hele skjermen, men med e-posten under, så den synes mens bildet dras ned
            ql.modalPresentationStyle = .overFullScreen
            vist = ql
            topp.present(ql, animated: true) { [weak self] in
                guard let self else { return }
                let dra = UIPanGestureRecognizer(target: self, action: #selector(self.dra(_:)))
                dra.delegate = self
                ql.view.addGestureRecognizer(dra)
                self.leggTilTrykk(i: ql)
                if self.filer.count > 1 { self.leggTilPiler(i: ql) }
                self.leggTilLagre(i: ql)
                self.startAutoutfyllVakt(ql)
            }
        }

        // MARK: Ingen autoutfyll-boble på PDF-skjemaer (Tor 9.12.2026)
        // iOS 26 viser «Autoutfyll kan være til hjelp med å fylle ut skjemaet» øverst på PDF-er som ser ut
        // som skjemaer (f.eks. reiseregninger). Brev skal bare vise vedlegget. Apple har ingen offentlig bryter,
        // så vi slår av dokumentanalysen i PDF-visningen og skjuler boblen hvis den likevel dukker opp.
        // Før ble hele visningstreet gått gjennom hvert 0,4 sekund så lenge vedlegget var åpent (gk-brev-2-18).
        // Nå bare noen få ganger rett etter at vedlegget åpnes og når du blar til et annet – det er da Quick Look
        // bygger PDF-visningen og boblen kan dukke opp.

        private func startAutoutfyllVakt(_ ql: QLPreviewController) {
            sjekkAutoutfyll(ql)
            autoutfyllIndeks = ql.observe(\.currentPreviewItemIndex, options: [.new]) { [weak self] ql, _ in
                Task { @MainActor in self?.sjekkAutoutfyll(ql) }
            }
        }

        private func sjekkAutoutfyll(_ ql: QLPreviewController) {
            autoutfyllOppgave?.cancel()
            autoutfyllOppgave = Task { @MainActor [weak ql] in
                for ms in [0, 250, 700, 1500, 3000] {
                    if ms > 0 { try? await Task.sleep(for: .milliseconds(ms)) }
                    guard !Task.isCancelled, let ql, ql.viewIfLoaded?.window != nil else { return }
                    Self.fjernAutoutfyll(i: ql.view)
                }
            }
        }

        private static let autoutfyllOrd = ["autoutfyll", "autofill", "auto-fill"]

        private static func erAutoutfyllTekst(_ v: UIView) -> Bool {
            var tekster: [String] = []
            if let l = v as? UILabel, let t = l.text { tekster.append(t) }
            if let b = v as? UIButton {
                if let t = b.currentTitle { tekster.append(t) }
                if let t = b.configuration?.title { tekster.append(t) }
            }
            if let t = v.accessibilityLabel { tekster.append(t) }
            return tekster.contains { t in autoutfyllOrd.contains { t.lowercased().contains($0) } }
        }

        private static func fjernAutoutfyll(i rot: UIView) {
            let skjerm = rot.bounds
            var funnet: [UIView] = []
            func gaa(_ v: UIView) {
                if let pdf = v as? PDFView {
                    let bryter = NSSelectorFromString("setDocumentAnalysisEnabled:")
                    if pdf.responds(to: bryter), (pdf.value(forKey: "documentAnalysisEnabled") as? Bool) != false {
                        pdf.setValue(false, forKey: "documentAnalysisEnabled")
                    }
                }
                if !v.isHidden, erAutoutfyllTekst(v) { funnet.append(v) }
                for under in v.subviews { gaa(under) }
            }
            gaa(rot)
            for v in funnet {
                // Gå opp til boblen: den største forelderen som fortsatt er en innrykket boble – aldri en
                // fullbredde-del (der ligger tittelen og lukkeknappen) eller hele skjermen
                var boble = v
                while let forelder = boble.superview, forelder !== rot,
                      forelder.bounds.height < skjerm.height * 0.35,
                      forelder.bounds.width < skjerm.width * 0.95 {
                    boble = forelder
                }
                if !boble.isHidden { boble.isHidden = true }
            }
        }

        // MARK: Piler ‹ › mellom vedleggene (Tor 8.12.2026)

        private func leggTilPiler(i ql: QLPreviewController) {
            func knapp(_ symbol: String, _ etikett: String, _ steg: Int) -> UIButton {
                var oppsett = UIButton.Configuration.glass()
                oppsett.image = UIImage(systemName: symbol,
                                        withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))
                oppsett.cornerStyle = .capsule
                let b = UIButton(configuration: oppsett, primaryAction: UIAction { [weak self, weak ql] _ in
                    guard let self, let ql else { return }
                    let ny = max(0, min(self.filer.count - 1, ql.currentPreviewItemIndex + steg))
                    guard ny != ql.currentPreviewItemIndex else { return }
                    UISelectionFeedbackGenerator().selectionChanged()
                    ql.currentPreviewItemIndex = ny
                    self.oppdaterPiler(ql)
                })
                b.accessibilityLabel = etikett
                b.translatesAutoresizingMaskIntoConstraints = false
                ql.view.addSubview(b)
                NSLayoutConstraint.activate([
                    b.widthAnchor.constraint(equalToConstant: 44),
                    b.heightAnchor.constraint(equalToConstant: 44),
                    b.centerYAnchor.constraint(equalTo: ql.view.safeAreaLayoutGuide.centerYAnchor),
                ])
                return b
            }
            let forrige = knapp("chevron.left", "Forrige vedlegg", -1)
            let neste = knapp("chevron.right", "Neste vedlegg", 1)
            NSLayoutConstraint.activate([
                forrige.leadingAnchor.constraint(equalTo: ql.view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
                neste.trailingAnchor.constraint(equalTo: ql.view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            ])
            forrigeKnapp = forrige
            nesteKnapp = neste
            oppdaterPiler(ql)
            // Pilene følger med når du sveiper til et annet vedlegg
            indeksVakt = ql.observe(\.currentPreviewItemIndex, options: [.new]) { [weak self] ql, _ in
                DispatchQueue.main.async { self?.oppdaterPiler(ql) }
            }
        }

        private func oppdaterPiler(_ ql: QLPreviewController) {
            oppdaterLagre(ql)
            let i = ql.currentPreviewItemIndex
            let forrigeSynlig = i > 0 && !knapperSkjult
            let nesteSynlig = i < filer.count - 1 && !knapperSkjult
            UIView.animate(withDuration: 0.2) {
                self.forrigeKnapp?.alpha = forrigeSynlig ? 1 : 0
                self.nesteKnapp?.alpha = nesteSynlig ? 1 : 0
            }
            forrigeKnapp?.isUserInteractionEnabled = forrigeSynlig
            nesteKnapp?.isUserInteractionEnabled = nesteSynlig
        }

        // MARK: Lagre bildet i Bilder (Tor 15.12.2026)
        // Synlig rund knapp i søylen til høyre, rett over Del-knappen. Lagrer originalfila (full kvalitet) i kamerarullen,
        // med dagens dato som bildedato (Tor 16.12.2026).
        // Ingen popup: knappen blir «Lagret» med hake en liten stund. Bare for bilder.

        private func lagreOppsett(_ tekst: String, _ symbol: String) -> UIButton.Configuration {
            // Rund knapp med bare symbol, som Del-knappen under den (Tor 15.12.2026: «Lagre» fløt midt på bildet)
            var o = UIButton.Configuration.glass()
            o.image = UIImage(systemName: symbol,
                              withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold))
            o.cornerStyle = .capsule
            // Feilet det, står det hva du må gjøre ved siden av symbolet
            if symbol == "exclamationmark.triangle" { o.title = tekst; o.imagePadding = 6 }
            lagreKnapp?.accessibilityLabel = tekst == "Lagre" ? "Lagre bildet i Bilder" : tekst
            return o
        }

        private func leggTilLagre(i ql: QLPreviewController) {
            let b = UIButton(configuration: lagreOppsett("Lagre", "square.and.arrow.down"),
                             primaryAction: UIAction { [weak self, weak ql] _ in
                guard let self, let ql else { return }
                self.lagre(ql)
            })
            b.accessibilityLabel = "Lagre bildet i Bilder"
            b.translatesAutoresizingMaskIntoConstraints = false
            ql.view.addSubview(b)
            // I søylen til høyre, rett over Del-knappen til bildevisningen (Tor 15.12.2026). Til Del-knappen er
            // funnet, står den på omtrent samme sted ut fra kanten.
            let reserveX = b.centerXAnchor.constraint(equalTo: ql.view.trailingAnchor, constant: -44)
            let reserveY = b.bottomAnchor.constraint(equalTo: ql.view.safeAreaLayoutGuide.bottomAnchor, constant: -72)
            reserveX.priority = .defaultHigh
            reserveY.priority = .defaultHigh
            NSLayoutConstraint.activate([
                b.heightAnchor.constraint(equalToConstant: 48),
                b.widthAnchor.constraint(equalToConstant: 48),
                reserveX, reserveY,
            ])
            lagreKnapp = b
            festOverDel(b, i: ql, forsok: 0)
            oppdaterLagre(ql)
            // Med bare ett vedlegg finnes ingen pil-vakt, så knappen følger indeksen selv
            if filer.count <= 1 {
                indeksVakt = ql.observe(\.currentPreviewItemIndex, options: [.new]) { [weak self] ql, _ in
                    DispatchQueue.main.async { self?.oppdaterLagre(ql) }
                }
            }
        }

        /// Finner Del-knappen i bildevisningen og setter Lagre rett over den, med samme midtlinje
        private func festOverDel(_ b: UIButton, i ql: QLPreviewController, forsok: Int) {
            // Venter til bildevisningen har lagt ut knappene sine (prøver høyst 8 ganger)
            Task { @MainActor [weak ql, weak b] in
                try? await Task.sleep(for: .milliseconds(250))
                guard let ql, let b, b.superview != nil else { return }
                func finn(_ v: UIView) -> UIView? {
                    if v !== b, !v.isHidden, v.alpha > 0.01, v.bounds.width >= 30 {
                        let etikett = (v.accessibilityLabel ?? "").lowercased()
                        let ident = (v.accessibilityIdentifier ?? "").lowercased()
                        if ["del", "share", "deling"].contains(etikett) || ident.contains("share") { return v }
                        if let knapp = v as? UIButton, knapp.currentImage?.description.contains("square.and.arrow.up") == true { return v }
                    }
                    for u in v.subviews { if let t = finn(u) { return t } }
                    return nil
                }
                guard let del = finn(ql.view) else {
                    if forsok < 8 { self.festOverDel(b, i: ql, forsok: forsok + 1) }
                    return
                }
                self.delKnapp = del
                NSLayoutConstraint.activate([
                    b.centerXAnchor.constraint(equalTo: del.centerXAnchor),
                    b.bottomAnchor.constraint(equalTo: del.topAnchor, constant: -12),
                ])
            }
        }

        // MARK: Trykk skjuler og viser alle knappene (Tor 15.12.2026)
        // Alle knappene synes når bildet åpnes. Ett trykk på bildet skjuler dem (Quick Look skjuler sine egne),
        // og våre (Lagre, pilene) følger med. Dobbelttrykk zoomer som før og rører ikke knappene.

        private func leggTilTrykk(i ql: QLPreviewController) {
            let dobbelt = UITapGestureRecognizer(target: nil, action: nil)
            dobbelt.numberOfTapsRequired = 2
            dobbelt.cancelsTouchesInView = false
            dobbelt.delegate = self
            let enkelt = UITapGestureRecognizer(target: self, action: #selector(trykket(_:)))
            enkelt.cancelsTouchesInView = false
            enkelt.delegate = self
            enkelt.require(toFail: dobbelt)
            ql.view.addGestureRecognizer(dobbelt)
            ql.view.addGestureRecognizer(enkelt)
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // Trykk på en knapp er ikke et trykk på bildet
            guard g is UITapGestureRecognizer else { return true }
            var v = touch.view
            while let u = v { if u is UIControl { return false }; v = u.superview }
            return true
        }

        @objc private func trykket(_ g: UITapGestureRecognizer) {
            guard let ql = vist else { return }
            let i = ql.currentPreviewItemIndex
            guard filer.indices.contains(i), Self.erBilde(filer[i]) else { return }
            // Følg Quick Look sine knapper når Del-knappen er funnet, ellers bare bytt
            Task { @MainActor [weak self, weak ql] in
                try? await Task.sleep(for: .milliseconds(400))
                guard let self, let ql else { return }
                if let del = self.delKnapp, del.window != nil {
                    self.knapperSkjult = !Self.erSynlig(del)
                } else {
                    self.knapperSkjult.toggle()
                }
                self.oppdaterPiler(ql)
            }
        }

        private static func erSynlig(_ v: UIView) -> Bool {
            var u: UIView? = v
            while let x = u { if x.isHidden || x.alpha < 0.05 { return false }; u = x.superview }
            return true
        }

        private func oppdaterLagre(_ ql: QLPreviewController) {
            guard let b = lagreKnapp else { return }
            let i = ql.currentPreviewItemIndex
            let synlig = filer.indices.contains(i) && Self.erBilde(filer[i]) && !knapperSkjult
            b.configuration = lagreOppsett("Lagre", "square.and.arrow.down")
            b.isEnabled = true
            UIView.animate(withDuration: 0.2) { b.alpha = synlig ? 1 : 0 }
            b.isUserInteractionEnabled = synlig
        }

        private func lagre(_ ql: QLPreviewController) {
            let i = ql.currentPreviewItemIndex
            guard filer.indices.contains(i), Self.erBilde(filer[i]) else { return }
            let fil = filer[i]
            lagreKnapp?.isEnabled = false
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
                guard status == .authorized || status == .limited else {
                    DispatchQueue.main.async {
                        Feillogg.logg("Lagre bilde", "Brev har ikke lov til å legge til i Bilder",
                                      detaljer: ["status": "\(status.rawValue)", "fil": fil.lastPathComponent])
                        self?.visLagreResultat(ok: false, tekst: "Slå på Bilder for Brev")
                    }
                    return
                }
                PHPhotoLibrary.shared().performChanges({
                    let ny = PHAssetCreationRequest.forAsset()
                    let valg = PHAssetResourceCreationOptions()
                    valg.originalFilename = fil.lastPathComponent
                    ny.addResource(with: .photo, fileURL: fil, options: valg)
                    // Datoen da Tor lagret bildet, ikke datoen i bildet – så det havner nederst i Bilder (Tor 16.12.2026)
                    ny.creationDate = Date()
                }) { ok, feil in
                    DispatchQueue.main.async {
                        if !ok {
                            Feillogg.logg("Lagre bilde", "Kunne ikke lagre bildet i Bilder",
                                          detaljer: ["feil": feil.map { "\($0)" } ?? "ukjent", "fil": fil.lastPathComponent])
                        }
                        self?.visLagreResultat(ok: ok, tekst: ok ? "Lagret" : "Ikke lagret")
                    }
                }
            }
        }

        private func visLagreResultat(ok: Bool, tekst: String) {
            guard let b = lagreKnapp else { return }
            if ok {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else {
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
            }
            b.isEnabled = true
            b.configuration = lagreOppsett(tekst, ok ? "checkmark" : "exclamationmark.triangle")
            // Står som «Lagret» til du blar til et annet bilde (ingen tidtaker)
        }

        /// Store bokstaver i filendelsen (IMG_0189.JPG fra iPhone) skal også telle som bilde (Tor 9.12.2026)
        private static func erBilde(_ url: URL) -> Bool {
            let ext = url.pathExtension.lowercased()
            if ["jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "tif", "tiff", "bmp"].contains(ext) { return true }
            return UTType(filenameExtension: ext)?.conforms(to: .image) ?? false
        }

        private func ferdig() {
            vist = nil
            filer = []
            indeksVakt = nil
            autoutfyllIndeks = nil
            autoutfyllOppgave?.cancel()
            forrigeKnapp = nil
            nesteKnapp = nil
            lagreKnapp = nil
            lukket?()
        }

        // MARK: Quick Look

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { filer.count }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            (filer.indices.contains(index) ? filer[index] : URL(fileURLWithPath: "/")) as NSURL
        }
        func previewControllerDidDismiss(_ controller: QLPreviewController) {
            if controller === vist { ferdig() }
        }

        // MARK: Dra ned for å lukke

        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            // Trykkene (skjul/vis knappene) gjelder alltid; resten her er bare for dra-ned
            if g is UITapGestureRecognizer { return true }
            guard let pan = g as? UIPanGestureRecognizer, let v = pan.view, let ql = vist else { return false }
            // Bare bilder dras ned; PDF og andre filer skal rulle som før
            let i = ql.currentPreviewItemIndex
            guard filer.indices.contains(i), Self.erBilde(filer[i]) else { return false }
            // Retningen leses av farten, eller av hvor langt fingeren har flyttet seg når farten ennå er 0
            // (rolige drag startet aldri, Tor 9.12.2026)
            let fart = pan.velocity(in: v)
            let flytt = pan.translation(in: v)
            let ned = (fart.y != 0 || fart.x != 0) ? fart : flytt
            // Bare tydelig nedover, og ikke når bildet er zoomet inn (da skal det rulle)
            guard ned.y > 0, ned.y > abs(ned.x) * 1.2 else { return false }
            // Bare bildet under fingeren teller. Med flere vedlegg ligger nabobildene klare utenfor skjermen,
            // ofte i en annen zoom, og da startet dra-ned aldri (Tor 15.12.2026, tre bilder i én e-post)
            let punkt = pan.location(in: v)
            let underFingeren = Self.scrollvisninger(i: v).filter { s in
                !s.isPagingEnabled && s.window != nil && !s.isHidden
                    && s.convert(s.bounds, to: v).intersection(v.bounds).contains(punkt)
            }
            return !underFingeren.contains(where: Self.erZoometInn)
        }

        /// Zoomet inn = bildet er større enn skjermen og kan rulles. Quick Look setter ofte minste zoom lavere
        /// enn «hele bildet synlig» for store fotografier, så zoomScale > minimumZoomScale alene sa at et bilde som
        /// var helt synlig var zoomet, og da kunne det ikke dras ned (Tor 9.12.2026, IMG_0189.JPG på 3,8 MB).
        private static func erZoometInn(_ s: UIScrollView) -> Bool {
            guard s.zoomScale > s.minimumZoomScale + 0.01 else { return false }
            // Mot hele flaten, ikke fratrukket søylen og kantene: på den lave ytre skjermen fyller bildet også området
            // under dem, og da så et bilde som var helt synlig ut som zoomet og kunne ikke dras ned (Tor 23.12.2026,
            // små bilder trykket inne i e-posten). Et høyt bilde som står øverst, kan også dras ned.
            if s.contentSize.width > s.bounds.width * 1.02 { return true }
            let øverst = s.contentOffset.y <= -s.adjustedContentInset.top + 1
            return s.contentSize.height > s.bounds.height * 1.02 && !øverst
        }

        func gestureRecognizer(_ g: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        private static func scrollvisninger(i v: UIView) -> [UIScrollView] {
            var alle: [UIScrollView] = []
            if let s = v as? UIScrollView { alle.append(s) }
            for under in v.subviews { alle += scrollvisninger(i: under) }
            return alle
        }

        @objc private func dra(_ g: UIPanGestureRecognizer) {
            guard let v = g.view, let ql = vist else { return }
            let y = max(0, g.translation(in: v.window).y)
            let hoyde = max(v.bounds.height, 1)
            switch g.state {
            case .changed:
                v.transform = CGAffineTransform(translationX: 0, y: y)
                v.alpha = 1 - min(0.6, y / hoyde)
            case .ended, .cancelled, .failed:
                let fart = g.velocity(in: v.window).y
                if g.state == .ended, y > 110 || fart > 700 {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    let varighet = UIAccessibility.isReduceMotionEnabled ? 0.15 : 0.25
                    UIView.animate(withDuration: varighet, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                        if !UIAccessibility.isReduceMotionEnabled {
                            v.transform = CGAffineTransform(translationX: 0, y: hoyde)
                        }
                        v.alpha = 0
                    } completion: { _ in
                        ql.dismiss(animated: false) { [weak self] in self?.ferdig() }
                    }
                } else {
                    UIView.animate(springDuration: 0.35, bounce: 0.15, options: [.beginFromCurrentState, .allowUserInteraction]) {
                        v.transform = .identity
                        v.alpha = 1
                    }
                }
            default:
                break
            }
        }
    }
}
