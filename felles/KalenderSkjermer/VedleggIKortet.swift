// FELLES KALENDER (felles/KalenderSkjermer) – se felles/README.md.
import SwiftUI
import UniformTypeIdentifiers

/// Vedleggene i hendelseskortet på iPhone, med «Møtenotater» og «Legg ved» som bobler rett i kortet
/// (Tor valgte skisse B 21.12.2026 – før gikk det bare på Mac). Samme Google Disk-kode som Mac (GoogleDrive).
struct VedleggIKortet: View {
    let event: CalEvent
    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.openURL) private var openURL
    @State private var jobber = false
    @State private var velgFil = false
    @State private var visLenke = false
    @State private var lenke = ""
    @State private var lenkeTittel = ""
    @State private var spørDeling = false
    @State private var manglerTilgang = false

    private var cal: GCalendar? { calendar.calendar(event.calendarKey) }
    private var konto: Account? { calendar.googleAccounts.first { $0.id == cal?.accountID } }
    private var kanEndre: Bool {
        cal?.writable == true && !calendar.erAndresJobbkalender(event.calendarKey) && !event.id.hasPrefix("lokal-")
    }
    private var gjester: [Attendee] { event.attendees.filter { !$0.isSelf } }

    var body: some View {
        let vedlegg = event.vedlegg ?? []
        if !vedlegg.isEmpty || kanEndre {
            VStack(alignment: .leading, spacing: 6) {
                Label("Vedlegg", systemImage: "paperclip")
                    .font(.subheadline)
                    .padding(.top, 5)
                FlytRad(avstand: 6) {
                    ForEach(vedlegg) { v in
                        Button { openURL(v.url) } label: {
                            Label(v.tittel, systemImage: v.symbol)
                                .font(.caption)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(.fill.tertiary, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Vedlegg: " + v.tittel)
                        .accessibilityHint("Åpner vedlegget")
                    }
                    if kanEndre {
                        Button { møtenotaterTrykk() } label: { omriss("Møtenotater", "doc.badge.plus") }
                            .buttonStyle(.plain)
                            .accessibilityHint("Lager et Google-dokument for notater og legger det ved")
                        Menu {
                            Button { velgFil = true } label: { Label("Fil fra iPhone", systemImage: "folder") }
                            Button { visLenke = true } label: { Label("Lenke fra Google Disk", systemImage: "link") }
                        } label: { omriss("Legg ved", "paperclip") }
                        if manglerTilgang, let konto {
                            Button {
                                manglerTilgang = false
                                Task { await calendar.grantAccess(konto) }
                            } label: { omriss("Gi tilgang til Disk", "lock.open") }
                            .buttonStyle(.plain)
                        }
                        if jobber { ProgressView().controlSize(.small) }
                    }
                }
                .disabled(jobber)
            }
            .fileImporter(isPresented: $velgFil, allowedContentTypes: [.item], allowsMultipleSelection: true) { r in
                guard case .success(let filer) = r else { return }
                Task { await lastOpp(filer) }
            }
            // Valgboks uten tittel: knappene sier hele handlingen (Tor 9.12.2026)
            .confirmationDialog("", isPresented: $spørDeling, titleVisibility: .hidden) {
                Button("Lag notater bare for meg") { Task { await møtenotater(del: false) } }
                Button("Lag notater og del med de \(gjester.count)") { Task { await møtenotater(del: true) } }
                Button("Avbryt", role: .cancel) {}
            }
            .sheet(isPresented: $visLenke) { lenkeArk }
            .sensoryFeedback(.success, trigger: (event.vedlegg ?? []).count)
        }
    }

    private func omriss(_ tekst: String, _ symbol: String) -> some View {
        Label(tekst, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .overlay(Capsule().strokeBorder(Color.accentColor, lineWidth: 1))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }

    private var lenkeArk: some View {
        NavigationStack {
            Form {
                TextField("Lenke (Del → Kopier lenke i Disk)", text: $lenke)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Navn", text: $lenkeTittel)
            }
            .navigationTitle("Lenke fra Google Disk")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { lenke = ""; lenkeTittel = ""; visLenke = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Legg ved") {
                        if let v = GoogleDrive.vedlegg(fraLenke: lenke, tittel: lenkeTittel) { leggTil([v]) }
                        lenke = ""; lenkeTittel = ""; visLenke = false
                    }
                    .disabled(GoogleDrive.vedlegg(fraLenke: lenke, tittel: lenkeTittel) == nil)
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: Handlinger

    private func møtenotaterTrykk() {
        if gjester.isEmpty { Task { await møtenotater(del: false) } } else { spørDeling = true }
    }

    private func møtenotater(del: Bool) async {
        guard let konto else { return }
        jobber = true
        defer { jobber = false }
        do {
            let r = try await GoogleDrive.lagMøtenotater(tittel: event.title, start: event.start, end: event.end,
                                                         allDay: event.allDay, sted: event.location ?? "",
                                                         deltakere: gjester, konto: konto.id,
                                                         delMed: del ? gjester.map(\.email) : [])
            leggTil([r.vedlegg])
            openURL(r.vedlegg.url)
            if !r.ikkeDelt.isEmpty {
                calendar.meldFeil("Møtenotatene er laget, men disse fikk ikke tilgang: " + r.ikkeDelt.joined(separator: ", "),
                                  tjeneste: "Google Disk", sted: "vedlegg-deling")
            }
        } catch { vis(error) }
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
        if !lagt.isEmpty { leggTil(lagt) }
    }

    /// Alle nye vedlegg i én lagring, så det ene ikke overskriver det andre
    private func leggTil(_ nye: [Vedlegg]) {
        let nå = calendar.event(event.id) ?? event
        VedleggLagring.sett((nå.vedlegg ?? []) + nye, på: nå, calendar: calendar)
    }

    private func vis(_ error: Error) {
        if case .manglerTilgang? = error as? GoogleDrive.Feil { manglerTilgang = true; return }
        calendar.meldFeil(KalenderApp.beskriv(error), feil: error, tjeneste: "Google Disk", sted: "vedlegg")
    }
}

/// Bobler som brytes over flere linjer
struct FlytRad: Layout {
    var avstand: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let bredde = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, linje: CGFloat = 0, maks: CGFloat = 0
        for s in subviews {
            let str = s.sizeThatFits(ProposedViewSize(width: bredde, height: nil))
            if x > 0 && x + str.width > bredde { x = 0; y += linje + avstand; linje = 0 }
            x += str.width + avstand
            linje = max(linje, str.height)
            maks = max(maks, x - avstand)
        }
        return CGSize(width: min(maks, bredde), height: y + linje)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, linje: CGFloat = 0
        for s in subviews {
            let str = s.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if x > bounds.minX && x + str.width > bounds.maxX { x = bounds.minX; y += linje + avstand; linje = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: min(str.width, bounds.width), height: str.height))
            x += str.width + avstand
            linje = max(linje, str.height)
        }
    }
}
