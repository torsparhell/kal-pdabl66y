import SwiftUI
import UniformTypeIdentifiers

/// Vedleggene på en hendelse, som i Google Kalender
struct MacVedleggListe: View {
    let vedlegg: [Vedlegg]
    var onFjern: ((Vedlegg) -> Void)? = nil
    @Environment(\.openURL) private var openURL

    var body: some View {
        ForEach(vedlegg) { v in
            HStack(spacing: 8) {
                Image(systemName: v.symbol)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 18)
                Button(v.tittel) { openURL(v.url) }
                    .buttonStyle(.link)
                    .multilineTextAlignment(.leading)
                    .help(v.url.absoluteString)
                Spacer(minLength: 0)
                if let onFjern {
                    Button { onFjern(v) } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                        .help("Fjern vedlegget fra hendelsen (filen blir liggende i Disk)")
                }
            }
            .contextMenu {
                Button("Åpne") { openURL(v.url) }
                Button("Kopier lenke") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(v.url.absoluteString, forType: .string)
                }
                if let onFjern { Divider(); Button("Fjern", role: .destructive) { onFjern(v) } }
            }
        }
    }
}

/// Knappene «Lag møtenotater» og «Legg ved» (lenke fra Disk eller fil fra Macen)
struct MacVedleggKnapper: View {
    /// Google-kontoen filene lages på (kontoen til kalenderen)
    let konto: Account?
    let tittel: String
    let start: Date
    let end: Date
    let allDay: Bool
    let sted: String
    let deltakere: [Attendee]
    /// Får alle nye vedlegg samlet, så flere filer på én gang lagres i én endring – ellers kunne den ene
    /// lagringen overskrive den andre, og ett vedlegg forsvant (feiljakt gk-felles-16)
    let onLagt: ([Vedlegg]) -> Void

    @EnvironmentObject var calendar: CalendarStore
    @State private var jobber = false
    @State private var manglerTilgang = false
    @State private var visLenke = false
    @State private var lenke = ""
    @State private var lenkeTittel = ""
    @State private var velgFil = false
    /// Av som standard: notatene deles bare når Tor krysser av (Tor 7.12.2026)
    @State private var delMedDeltakere = false

    private var gjester: [Attendee] { deltakere.filter { !$0.isSelf } }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                Task { await møtenotater() }
            } label: {
                Label("Lag møtenotater", systemImage: "doc.badge.plus")
            }
            .help("Lager et Google-dokument for notater og legger det ved hendelsen" + (gjester.isEmpty ? "" : (delMedDeltakere ? ". Deltakerne får tilgang." : ". Bare du får tilgang.")))
            if !gjester.isEmpty {
                Toggle("Del med deltakerne", isOn: $delMedDeltakere)
                    .toggleStyle(.checkbox)
                    .help("Gir deltakerne tilgang til notatdokumentet når det lages")
                    .fixedSize()
            }
            Menu {
                Button("Lenke fra Google Disk …") { visLenke = true }
                Button("Fil fra Macen …") { velgFil = true }
            } label: {
                Label("Legg ved", systemImage: "paperclip")
            }
            .fixedSize()
            if jobber { ProgressView().controlSize(.small) }
            if manglerTilgang, let konto {
                Button {
                    manglerTilgang = false
                    Task { await calendar.grantAccess(konto) }
                } label: {
                    Label("Gi tilgang til Disk", systemImage: "lock.open")
                }
                .help("Almanakk trenger tilgang til Google Disk for vedlegg og møtenotater")
                .fixedSize()
            }
        }
        .disabled(konto == nil || jobber)
        .fileImporter(isPresented: $velgFil, allowedContentTypes: [.item], allowsMultipleSelection: true) { resultat in
            guard case .success(let filer) = resultat else { return }
            Task { await lastOpp(filer) }
        }
        .sheet(isPresented: $visLenke) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Legg ved fra Google Disk").font(.headline)
                Text("Lim inn lenken til dokumentet (Del → Kopier lenke i Disk).")
                    .font(.callout).foregroundStyle(.secondary)
                TextField("https://docs.google.com/…", text: $lenke)
                    .textFieldStyle(.roundedBorder)
                TextField("Navn (valgfritt)", text: $lenkeTittel)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    Button("Avbryt") { visLenke = false }
                        .keyboardShortcut(.cancelAction)
                    Button("Legg ved") {
                        if let v = GoogleDrive.vedlegg(fraLenke: lenke, tittel: lenkeTittel) { onLagt([v]) }
                        lenke = ""; lenkeTittel = ""; visLenke = false
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(GoogleDrive.vedlegg(fraLenke: lenke, tittel: lenkeTittel) == nil)
                }
            }
            .padding(20)
            .frame(width: 440)
        }
    }

    /// Feil vises i banneret øverst (tjeneste, feilkode, «Prøv igjen»), ikke som OK-boks (gjennomgang 21.12.2026).
    /// Mangler Disk-tilgangen, står knappen for å gi den rett ved vedleggsknappene i stedet.
    private func vis(_ error: Error) {
        if case .manglerTilgang? = error as? GoogleDrive.Feil { manglerTilgang = true; return }
        calendar.meldFeil(KalenderApp.beskriv(error), feil: error, tjeneste: "Google Disk", sted: "vedlegg")
    }

    private func møtenotater() async {
        guard let konto else { return }
        jobber = true
        defer { jobber = false }
        do {
            let r = try await GoogleDrive.lagMøtenotater(tittel: tittel, start: start, end: end, allDay: allDay, sted: sted,
                                                       deltakere: gjester, konto: konto.id,
                                                       delMed: delMedDeltakere ? gjester.map(\.email) : [])
            onLagt([r.vedlegg])
            NSWorkspace.shared.open(r.vedlegg.url)
            if !r.ikkeDelt.isEmpty {
                calendar.meldFeil("Møtenotatene er laget, men disse fikk ikke tilgang: " + r.ikkeDelt.joined(separator: ", "),
                                  tjeneste: "Google Disk", sted: "vedlegg-deling")
            }
        } catch {
            vis(error)
        }
    }

    private func lastOpp(_ filer: [URL]) async {
        guard let konto else { return }
        jobber = true
        defer { jobber = false }
        var lagt: [Vedlegg] = []
        for fil in filer {
            do { lagt.append(try await GoogleDrive.lastOpp(fil: fil, konto: konto.id)) }
            catch { vis(error); break }
        }
        // De som kom opp før en eventuell feil, legges ved
        if !lagt.isEmpty { onLagt(lagt) }
    }
}

/// Lagrer nye eller fjernede vedlegg på en hendelse som finnes (bare denne forekomsten i en serie)
enum MacVedleggLagring {
    @MainActor
    static func sett(_ vedlegg: [Vedlegg], på e: CalEvent, calendar: CalendarStore) async -> String? {
        guard let cal = calendar.calendar(e.calendarKey) else {
            calendar.meldFeil("Fant ikke kalenderen vedlegget skulle lagres i.", sted: "vedlegg")
            return nil
        }
        var d = EventDraft.editing(e)
        d.vedlegg = vedlegg
        // I bakgrunnen, som skjemaet (gjennomgang 21.12.2026); avviser Google, kommer feilbanneret
        calendar.lagreIBakgrunnen(d, in: cal, scope: .this, send: false)
        return nil
    }
}
