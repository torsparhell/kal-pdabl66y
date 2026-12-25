import SwiftUI
import Felles
import QuickLookThumbnailing
import QuickLook
import SwiftMail
import UniformTypeIdentifiers
import WebKit
import PDFKit

// Det iPhone-appen har over e-posten, nå også på Macen (Tor 2.12.2026: «gjør den feature complete»):
// invitasjoner med svar og kalenderdagen, kalenderforslag, vedlegg, avmelding og gjøremål.

// MARK: - Invitasjon

struct MacInvitationCard: View {
    let item: MailItem
    let invitation: Invitation
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var calendar: CalendarStore
    @State private var sending: Invitation.Response?
    @State private var result: String?
    @State private var answered: Invitation.Response?
    @State private var visDeltakere = false

    private static let when: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "EEEE d. MMMM yyyy 'kl.' HH:mm"
        return f
    }()
    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "EEEE d. MMMM yyyy"
        return f
    }()
    private static let tid: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "HH:mm"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: invitation.isCancelled ? "calendar.badge.exclamationmark" : "calendar")
                    .font(.title2)
                    .foregroundStyle(invitation.isCancelled ? .orange : Theme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(invitation.isCancelled ? "Avlyst: \(invitation.title)" : invitation.title)
                        .font(.headline)
                    // Året vises alltid, så du ser om møtet alt har vært (Tor 2.12.2026)
                    Text(whenText.capitalizedFirst)
                        .foregroundStyle(invitation.end < Date() ? .secondary : .primary)
                    if invitation.end < Date() {
                        Text("Dette møtet har allerede vært").font(.callout).foregroundStyle(.orange)
                    }
                    if let location = invitation.location, !location.isEmpty {
                        Label(location, systemImage: "mappin.and.ellipse").font(.callout).foregroundStyle(.secondary)
                    }
                    deltakere
                }
                Spacer()
            }
            // Svar på din invitasjon, avlyst møte og endret møte (Tor 6.12.2026)
            InvitasjonsTillegg(invitation: invitation)
            // Står møtet alt i kalenderen, sier kortet det (Tor 7.12.2026, som på iPhone)
            if (answered ?? invitation.savedResponse) == nil, invitation.iKalenderen(calendar) != nil {
                let svar = invitation.kalenderSvar(calendar)
                Label(svar.map { "Står i kalenderen · du har svart \($0.title.lowercased())" }
                          ?? (invitation.canReply ? "Står i kalenderen · du har ikke svart arrangøren" : "Står i kalenderen"),
                      systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.green)
            }
            if invitation.canReply {
                // Samme knapper som på iPhone og i kalenderen (felles/Kalender/Svar.swift, Tor 11.12.2026)
                SvarKnapper(markert: (answered ?? invitation.savedResponse ?? invitation.kalenderSvar(calendar)).flatMap { MoteSvar(rawValue: $0.rawValue.lowercased()) },
                            sender: sending.flatMap { MoteSvar(rawValue: $0.rawValue.lowercased()) }) { valg in
                    if let r = Invitation.Response(rawValue: valg.rawValue.uppercased()) { Task { await svar(r) } }
                }
                .frame(maxWidth: 360)
            }
            if let result { Text(result).font(.callout).foregroundStyle(.secondary) }
            if !invitation.isCancelled {
                MacUkeKalender(tittel: invitation.title, start: invitation.start, slutt: invitation.end, heleDagen: invitation.allDay)
            }
        }
        .padding(12)
        .background(Theme.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
    }

    /// Arrangør og deltakere på én linje, klikk for navnene (som på iPhone, Tor 16.12.2026)
    @ViewBuilder private var deltakere: some View {
        let navn = invitation.attendeeNames
        let fra = invitation.organizer.flatMap { $0.isEmpty ? nil : "Fra \($0)" }
        if navn.isEmpty {
            if let fra { Text(fra).font(.callout).foregroundStyle(.secondary) }
        } else {
            let antall = navn.count == 1 ? "1 deltaker" : "\(navn.count) deltakere"
            Button {
                withAnimation(.snappy) { visDeltakere.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Text(fra.map { "\($0) · \(antall)" } ?? antall)
                    Image(systemName: visDeltakere ? "chevron.up" : "chevron.down").font(.caption)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(visDeltakere ? "Skjul deltakerne" : "Vis deltakerne")
            if visDeltakere {
                Text(navn.joined(separator: ", "))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var whenText: String {
        // Slutten med, som på iPhone: før sto bare starten, også for møter over flere dager (kontroll 22.12.2026)
        let start = invitation.allDay ? Self.day.string(from: invitation.start) : Self.when.string(from: invitation.start)
        let slutt = invitation.allDay ? max(invitation.start, invitation.end.addingTimeInterval(-1)) : invitation.end
        if CalendarMath.cal.isDate(slutt, inSameDayAs: invitation.start)
            || !invitation.allDay && slutt.timeIntervalSince(invitation.start) < 24 * 3600 {
            return invitation.allDay || slutt <= invitation.start ? start : start + "–" + Self.tid.string(from: slutt)
        }
        return start + " – " + (invitation.allDay ? Self.day : Self.when).string(from: slutt)
    }

    private func svar(_ response: Invitation.Response) async {
        // Samme svar en gang til sendes ikke på nytt (feiljakt 2026-12-07-gj-b13-06)
        guard response != (answered ?? invitation.savedResponse) else { return }
        sending = response
        defer { sending = nil }
        do {
            try await InvitationReply.send(invitation, response: response, item: item, accounts: accounts)
        } catch {
            result = "Svaret ble ikke sendt: " + MailStore.describe(error)
            // Også i feilbanneret øverst, så det ikke er lett å tro at svaret gikk (gk-brev-4-02)
            NotificationCenter.default.post(name: .brevNedlastingFeilet, object: "Svaret på invitasjonen ble ikke sendt: " + MailStore.describe(error))
            return
        }
        answered = response
        invitation.saveResponse(response)
        do {
            switch try await calendar.applyInvitation(invitation, response: response, sourceItemID: item.id,
                                                      accountID: item.accountID,
                                                      attendee: InvitationReply.attendee(for: invitation, item: item, accounts: accounts)) {
            case .added(let name): result = "Svaret er sendt og møtet er lagt i «\(name)»."
            case .alreadyThere(let name): result = "Svaret er sendt. Møtet står allerede i «\(name)»."
            case .removed(let name): result = "Svaret er sendt og møtet er tatt ut av «\(name)»."
            case .nothing: result = "Svaret er sendt."
            }
        } catch {
            result = "Svaret er sendt, men møtet kom ikke i kalenderen: " + MailStore.describe(error)
        }
    }
}

// MARK: - Kalenderdagen (bare dine egne kalendere)

/// Hva som står i dine egne kalendere den dagen, så du har kontekst. Delte kalendere (f.eks. «Leder Foreningen»)
/// er ikke med (Tor 2.12.2026).
struct MacCalendarDay: View {
    let date: Date
    var highlight: String
    var highlightStart: Date
    @EnvironmentObject var calendar: CalendarStore

    private static let time: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "HH:mm"; return f
    }()

    private var events: [CalEvent] {
        calendar.events(on: date).filter { calendar.isOwn($0.calendarKey) }.sorted { $0.start < $1.start }
    }

    /// Står forslaget/møtet alt i kalenderen (samme start, eller lik tittel samme dag)?
    private var existing: CalEvent? {
        let t = highlight.lowercased().trimmingCharacters(in: .whitespaces)
        return events.first {
            abs($0.start.timeIntervalSince(highlightStart)) < 60
                || $0.title.lowercased().trimmingCharacters(in: .whitespaces) == t
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let existing {
                Label("Står alt i kalenderen: «\(existing.title)»", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.callout.weight(.semibold))
            }
            Text(events.isEmpty ? "Ingenting annet i kalenderen din den dagen" : "I kalenderen din den dagen:")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(events) { e in
                HStack(spacing: 8) {
                    Circle().fill(calendar.calendar(e.calendarKey)?.color ?? .gray).frame(width: 7, height: 7)
                    Text(e.allDay ? "Hele dagen" : Self.time.string(from: e.start))
                        .monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 70, alignment: .leading)
                    Text(e.title).fixedSize(horizontal: false, vertical: true)
                }
                .font(.callout)
            }
        }
        .task(id: date) { await calendar.oppdaterFersk(around: date) }
    }
}

// MARK: - Kalenderforslag fra e-posten

struct MacSuggestionCard: View {
    let item: MailItem
    let suggestion: EventSuggestion
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var calendar: CalendarStore
    @State private var adding = false
    @State private var result: String?
    /// Uka er lukket som standard; «Vis uka» åpner den (Tor 3.12.2026)
    @State private var visUka = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "calendar.badge.plus").foregroundStyle(Theme.accent).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(suggestion.title).fontWeight(.semibold)
                    Text(suggestion.whenText + (suggestion.location.isEmpty ? "" : " · " + suggestion.location)
                         + (sammeDag.map { " · samme dag: " + $0 } ?? ""))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button {
                    withAnimation(.snappy) { visUka.toggle() }
                } label: {
                    Label(visUka ? "Skjul uka" : "Vis uka", systemImage: visUka ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.borderless)
                if let alt = altIKalenderen {
                    Label("Står alt i kalenderen: «\(alt)»", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green).font(.callout.weight(.semibold))
                    Button("Skjul forslaget") { mail.dismissSuggestion(item.id) }
                } else if result == nil {
                    Button {
                        Task { await leggTil() }
                    } label: {
                        if adding { ProgressView().controlSize(.small) } else { Text("Legg i kalender") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(adding)
                    Button("Nei takk") { mail.dismissSuggestion(item.id) }
                }
            }
            if let avvik = suggestion.datoavvik {
                // Ukedag og dato stemmer ikke – velg riktig dag (Tor 7.12.2026, som på iPhone)
                HStack(spacing: 8) {
                    Label(Datosjekk.forklaring(avvik), systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).font(.callout.weight(.semibold))
                    ForEach(avvik.forslag, id: \.self) { dag in
                        Button {
                            mail.velgDag(item.id, dag)
                        } label: {
                            Label(Datosjekk.knapp(dag),
                                  systemImage: CalendarMath.cal.isDate(dag, inSameDayAs: suggestion.start) ? "checkmark" : "calendar")
                        }
                    }
                }
            }
            if let result { Text(result).font(.callout).foregroundStyle(.secondary) }
            if visUka {
                MacUkeKalender(tittel: suggestion.title, start: suggestion.start, slutt: suggestion.end, heleDagen: suggestion.allDay)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(12)
        .background(Theme.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
    }

    /// Det som ellers står i kalenderen den dagen
    private var sammeDag: String? {
        let andre = calendar.events(on: suggestion.start).filter { calendar.isOwn($0.calendarKey) && $0.title != suggestion.title }
        return andre.isEmpty ? nil : andre.prefix(3).map(\.title).joined(separator: " · ")
    }

    /// Står forslaget alt i kalenderen? (Claude fant det, eller samme dag og tid/navn)
    private var altIKalenderen: String? {
        suggestion.iKalenderen ?? calendar.samme(som: suggestion)?.title
    }

    /// Legger hendelsen rett i hovedkalenderen til kontoen e-posten kom til, uten skjema (som på iPhone)
    private func leggTil() async {
        adding = true
        defer { adding = false }
        await calendar.loadCalendarsIfNeeded()
        let target = calendar.writableCalendars.first { $0.accountID == item.accountID && $0.primary }
            ?? calendar.defaultCalendar
        guard let target else { result = "Fant ingen kalender å legge den i."; return }
        var draft = suggestion.draft(from: item.id, subject: item.subject, sender: item.senderName)
        if draft.allDay { draft.end = draft.start }
        do {
            _ = try await calendar.save(draft, in: target, scope: .this, send: false)
            result = "Lagt i «\(target.name)»."
            mail.dismissSuggestion(item.id)
        } catch {
            result = "Kom ikke i kalenderen: " + MailStore.describe(error)
        }
    }
}

// MARK: - Vedlegg

/// Vedleggene øverst i e-posten som store kort med forhåndsvisning (første side av PDF, bildet osv.),
/// som i Spark og Gmail (Tor 2.12.2026: «vedleggene er ofte det viktigste»).
/// Klikk = marker, mellomrom = Hurtigvisning (piltastene blar), dobbeltklikk = åpne, dra kortet til Finder eller et
/// annet program, høyreklikk for flere valg. «Lagre alle» lagrer alt i én mappe.
struct MacAttachmentsRow: View {
    let parts: [MessagePart]
    @State private var hurtigvisning: URL?
    /// Markert vedlegg: mellomrom åpner Hurtigvisning, piltastene flytter markeringen (som i Finder og Spark)
    @FocusState private var valgt: Int?
    /// Linja «hva som er lest og hvor langt det har kommet» under hvert kort (Tor 18.12.2026, som på iPhone)
    @ObservedObject private var fakta = VedleggFakta.delt

    /// E-posten vedleggene hører til. Med nøkkel dekodes og skrives filene bare én gang, ikke ved hver
    /// tegning (fokus, markering, mus over) – store PDF-er ga hakking (Tor 7.12.2026, feiljakt b13-03).
    var nøkkel: String = ""
    @MainActor private static var buffer: [String: [Vedleggsfil]] = [:]

    /// Dekoding, sjekksum og skriving til disk skjer i bakgrunnen første gang (gk-brev-4-10: store vedlegg ga et
    /// hakk på hovedtråden). Til de er klare, vises antallet uten kort.
    @State private var lastetFor: (nøkkel: String, filer: [Vedleggsfil])?
    private var lastet: [Vedleggsfil]? { lastetFor?.nøkkel == bufferNøkkel ? lastetFor?.filer : nil }
    private var bufferNøkkel: String {
        nøkkel + "|" + parts.map { "\($0.suggestedFilename)|\($0.size.map { String($0) } ?? "")" }.joined(separator: ",")
    }
    private var filer: [Vedleggsfil] {
        if let lastet { return lastet }
        if !nøkkel.isEmpty, let funnet = Self.buffer[bufferNøkkel] { return funnet }
        return []
    }
    private func lagFiler() async {
        let k = bufferNøkkel
        if !nøkkel.isEmpty, let funnet = Self.buffer[k] { lastetFor = (k, funnet); return }
        let deler = parts
        let nye = await Task.detached(priority: .userInitiated) {
            deler.enumerated().compactMap { Vedleggsfil($0.element, nr: $0.offset) }
        }.value
        if !nøkkel.isEmpty {
            if Self.buffer.count > 20 { Self.buffer.removeAll() }
            Self.buffer[k] = nye
        }
        lastetFor = (k, nye)
    }

    var body: some View {
        let alle = filer
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                let antall = lastet == nil ? parts.count : alle.count
                Label(antall == 1 ? "1 vedlegg" : "\(antall) vedlegg", systemImage: "paperclip")
                    .font(.headline)
                Text(ByteCountFormatter.string(fromByteCount: Int64(alle.reduce(0) { $0 + $1.data.count }), countStyle: .file))
                    .foregroundStyle(.secondary)
                Spacer()
                if alle.count > 1 {
                    Button { lagreAlle(alle) } label: { Label("Lagre alle", systemImage: "square.and.arrow.down.on.square") }
                        .buttonStyle(.borderless)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(alle) { fil in
                        VedleggKort(fil: fil, info: fakta.linje(fil.sha), markert: valgt == fil.id,
                                    marker: { valgt = fil.id },
                                    vis: { valgt = fil.id; hurtigvisning = fil.url },
                                    lagre: { lagre(fil) })
                            .focusable()
                            .focusEffectDisabled()
                            .focused($valgt, equals: fil.id)
                            .onKeyPress(.space) {
                                hurtigvisning = hurtigvisning == nil ? fil.url : nil
                                return .handled
                            }
                            .onKeyPress(.return) { NSWorkspace.shared.open(fil.url); return .handled }
                            .onKeyPress(.rightArrow) { flytt(1, alle); return .handled }
                            .onKeyPress(.leftArrow) { flytt(-1, alle); return .handled }
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .quickLookPreview($hurtigvisning, in: alle.map(\.url))
        .task(id: bufferNøkkel) { await lagFiler() }
        .task(id: alle.map(\.sha).joined()) { await VedleggFakta.delt.hent(alle.map(\.sha)) }
    }

    /// Piltast: neste/forrige vedlegg, og Hurtigvisning følger med hvis den er åpen (som i Finder)
    private func flytt(_ steg: Int, _ alle: [Vedleggsfil]) {
        guard let nå = valgt, let i = alle.firstIndex(where: { $0.id == nå }) else { return }
        let ny = alle[max(0, min(alle.count - 1, i + steg))]
        valgt = ny.id
        if hurtigvisning != nil { hurtigvisning = ny.url }
    }

    private func lagre(_ fil: Vedleggsfil) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = fil.navn
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try fil.data.write(to: url) } catch { MacLagring.feil(fil.navn, error) }
    }

    private func lagreAlle(_ alle: [Vedleggsfil]) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Lagre her"
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let mappe = panel.url else { return }
        // To vedlegg med samme navn overskrev hverandre, og skrivefeil ble svelget (gj-b13-02):
        // nå får de « 2», « 3» …, navnet renses, og det som ikke ble lagret, sies fra om
        var lagret: [URL] = []
        var feilet: [String] = []
        var sisteFeil: Error?
        for fil in alle {
            let url = MacLagring.ledigNavn(fil.navn, i: mappe, brukt: lagret)
            do { try fil.data.write(to: url); lagret.append(url) } catch { feilet.append(fil.navn); sisteFeil = error }
        }
        if !lagret.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(lagret) }
        if let sisteFeil { MacLagring.feil(feilet.joined(separator: ", "), sisteFeil) }
    }
}

/// Lagring av vedlegg og PDF til en mappe Tor velger
enum MacLagring {
    /// Trygt filnavn (bare siste ledd) som ikke finnes i mappa: «faktura.pdf», «faktura 2.pdf» …
    static func ledigNavn(_ navn: String, i mappe: URL, brukt: [URL]) -> URL {
        var trygt = (navn as NSString).lastPathComponent.replacingOccurrences(of: ":", with: "-")
        if trygt.isEmpty || trygt == "." || trygt == ".." { trygt = "Vedlegg" }
        let stamme = (trygt as NSString).deletingPathExtension
        let ext = (trygt as NSString).pathExtension
        var url = mappe.appendingPathComponent(trygt)
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) || brukt.contains(url) {
            url = mappe.appendingPathComponent(ext.isEmpty ? "\(stamme) \(n)" : "\(stamme) \(n).\(ext)")
            n += 1
        }
        return url
    }

    /// Skrivefeil vises (før ble de svelget, og Tor trodde fila var lagret)
    /// Feilbanneret øverst i stedet for en boks som må trykkes bort (gk-brev-4-03); lagres i app_feil
    @MainActor static func feil(_ hva: String, _ error: Error) {
        NotificationCenter.default.post(name: .brevNedlastingFeilet, object: "Fikk ikke lagret \(hva): " + MailStore.describe(error))
    }
}

/// Ett vedlegg skrevet til en midlertidig fil (trengs for forhåndsvisning, Hurtigvisning og dra-og-slipp)
struct Vedleggsfil: Identifiable {
    let id: Int
    let navn: String
    let data: Data
    let url: URL
    /// sha256 av fila – nøkkelen for det som alt er lest i den (VedleggFakta)
    let sha: String

    init?(_ part: MessagePart, nr: Int) {
        guard let data = part.decodedData() else { return nil }
        id = nr
        sha = VedleggFakta.sha(data)
        navn = part.filename ?? part.suggestedFilename
        self.data = data
        let mappe = FileManager.default.temporaryDirectory
            // sha-en, ikke hashValue (som er ny for hver oppstart): samme vedlegg får samme mappe, og filene hoper seg
            // ikke opp. Mapper eldre enn et døgn ryddes (gk-brev-4-11)
            .appendingPathComponent("Brev-vedlegg/\(String(sha.prefix(24)))", isDirectory: true)
        _ = Self.ryddGamle
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        // Filnavnet kommer fra e-posten: bare siste ledd brukes, så «../» ikke kan skrive utenfor mappa
        // (som på iPhone; gjennomgang 12.12.2026)
        let trygt = (navn as NSString).lastPathComponent
        url = mappe.appendingPathComponent(trygt.isEmpty || trygt == "." || trygt == ".." ? "Vedlegg" : trygt)
        if !FileManager.default.fileExists(atPath: url.path) { try? data.write(to: url) }
    }

    /// Sletter vedleggsmapper som ikke er brukt på et døgn (én gang per oppstart)
    /// Kjøres ferdig FØR den første fila legges ut (de andre venter på den): gikk den samtidig, kunne den slette mappa til
    /// et vedlegg fra i går som akkurat var åpnet igjen, og vedlegget lot seg ikke åpne (kontroll 22.12.2026)
    private static let ryddGamle: Void = {
        let fm = FileManager.default
        let rot = fm.temporaryDirectory.appendingPathComponent("Brev-vedlegg", isDirectory: true)
        let grense = Date().addingTimeInterval(-86400)
        for u in (try? fm.contentsOfDirectory(at: rot, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            let dato = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if dato < grense { try? fm.removeItem(at: u) }
        }
    }()

    var type: String {
        let ext = (navn as NSString).pathExtension.uppercased()
        return ext.isEmpty ? "Fil" : ext
    }
}

private struct VedleggKort: View {
    let fil: Vedleggsfil
    var info: String? = nil
    let markert: Bool
    let marker: () -> Void
    let vis: () -> Void
    let lagre: () -> Void
    @State private var bilde: NSImage?
    @State private var over = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                Rectangle().fill(.quaternary)
                if let bilde {
                    Image(nsImage: bilde).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: fil.url.path))
                        .resizable().frame(width: 48, height: 48)
                }
            }
            .frame(width: 176, height: 116)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if over {
                    HStack(spacing: 4) {
                        Button(action: vis) { Image(systemName: "eye") }.help("Hurtigvisning")
                            .accessibilityLabel("Hurtigvisning")
                        Button(action: lagre) { Image(systemName: "arrow.down.circle") }.help("Lagre som")
                            .accessibilityLabel("Lagre")
                        Button { NSWorkspace.shared.open(fil.url) } label: { Image(systemName: "arrow.up.forward.app") }
                            .help("Åpne i standardprogrammet").accessibilityLabel("Åpne")
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .padding(6)
                }
            }
            HStack(alignment: .top, spacing: 6) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: fil.url.path))
                    .resizable().frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(fil.navn).font(.callout.weight(.medium))
                    Text("\(fil.type) · \(ByteCountFormatter.string(fromByteCount: Int64(fil.data.count), countStyle: .file))")
                        .font(.callout).foregroundStyle(.secondary)
                    if let info {
                        Text(info).font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(width: 176, alignment: .leading)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(markert ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : over ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(markert ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.separator), lineWidth: markert ? 2 : 1))
        .contentShape(Rectangle())
        .onHover { over = $0 }
        // Som i Finder: klikk markerer, mellomrom forhåndsviser, dobbeltklikk åpner
        .onTapGesture(count: 2) { NSWorkspace.shared.open(fil.url) }
        .onTapGesture(perform: marker)
        // Dra ut til Finder, Safari (opplasting på nettsider) og andre apper (Tor 16.12.2026: virket ikke i Safari).
        // Fila legges også ved som fil-URL, som Safari og nettsider trenger.
        .onDrag {
            let p = NSItemProvider(contentsOf: fil.url) ?? NSItemProvider()
            p.registerObject(fil.url as NSURL, visibility: .all)
            p.suggestedName = fil.navn
            return p
        }
        .contextMenu {
            Button("Hurtigvisning", action: vis)
            Button("Åpne") { NSWorkspace.shared.open(fil.url) }
            Button("Lagre som", action: lagre)
            Button("Vis i Finder") { NSWorkspace.shared.activateFileViewerSelecting([fil.url]) }
        }
        .help("Klikk for å markere, mellomrom for forhåndsvisning, dobbeltklikk for å åpne, dra til Finder for å lagre")
        .task(id: fil.url) {
            let req = QLThumbnailGenerator.Request(fileAt: fil.url, size: CGSize(width: 352, height: 232),
                                                   scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail)
            if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) {
                bilde = rep.nsImage
            }
        }
    }
}

// MARK: - Avmelding

struct MacUnsubscribeRow: View {
    let item: MailItem
    @ObservedObject private var unsubscriber = Unsubscriber.shared

    var body: some View {
        let links = Unsubscriber.headerLinks(item.info)
        if let status = unsubscriber.status[item.id] {
            HStack(spacing: 8) {
                switch status {
                case .working:
                    ProgressView().controlSize(.small)
                    Text("Melder deg av").foregroundStyle(.secondary)
                case .done(let text):
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text(text)
                case .needsPage(let url):
                    Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                    Text("Siden må bekreftes").foregroundStyle(.secondary)
                    Button("Åpne siden") { NSWorkspace.shared.open(url) }
                case .bekreftAdresse(let adresse, let url):
                    Image(systemName: "envelope").foregroundStyle(.orange)
                    Text("Avmeldingen går til utsendelsestjenesten, ikke avsenderen selv").foregroundStyle(.secondary)
                    Button("Send avmelding til \(adresse)") { Task { await unsubscriber.sendAvmelding(item, til: url) } }
                        .buttonStyle(.link)
                case .failed(let text):
                    Image(systemName: "xmark.circle").foregroundStyle(.orange)
                    Text(text).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .font(.callout)
        } else if !links.https.isEmpty || !links.mailto.isEmpty {
            HStack {
                Spacer()
                Button {
                    Task { await unsubscriber.unsubscribe(item, info: item.info, clicked: nil) }
                } label: {
                    Label("Meld av", systemImage: "envelope.badge.minus")
                }
                .buttonStyle(.link)
                .help("Melder deg av i bakgrunnen, uten å åpne nettleseren")
            }
            .font(.callout)
        }
    }
}

// MARK: - Gjøremål fra e-posten

struct MacTaskSheet: View {
    let item: MailItem
    let message: Message?
    /// Claudes forslag (fra ✦-knappen): skjemaet fylles med det, og forslaget kobles til gjøremålet
    var suggestion: GjorelisteAPI.Suggestion? = nil
    @EnvironmentObject var tasks: TaskStore
    @EnvironmentObject var accounts: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = TaskDraft()
    @State private var hasDue = false
    @State private var due = Date()
    @State private var saving = false
    @State private var error: String?
    /// Claude lager forslaget nå (gk-brev-4-21: før endret skjemaet seg plutselig uten noe tegn)
    @State private var lagerForslag = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if lagerForslag {
                KIVenter(tekst: "Claude fyller inn gjøremålet")
                    .padding([.horizontal, .top], 20)
                    .transition(.opacity)
            }
            Form {
                TextField("Gjøremål", text: $draft.title)
                TextField("Beskrivelse", text: $draft.description, axis: .vertical).lineLimit(3...6)
                if !tasks.projects.isEmpty {
                    Picker("Prosjekt", selection: $draft.project) {
                        ForEach(tasks.projects) { Text($0.n).tag($0.k) }
                    }
                }
                Picker("Hvor", selection: $draft.context) {
                    Text("Ikke valgt").tag("")
                    ForEach(tasks.contexts, id: \.self) { Text($0).tag($0) }
                    if !draft.context.isEmpty, !tasks.contexts.contains(draft.context) {
                        Text(draft.context).tag(draft.context)
                    }
                }
                Toggle("Frist", isOn: $hasDue)
                if hasDue { DatePicker("Dato", selection: $due, displayedComponents: .date) }
                Toggle("Start senere", isOn: Binding(
                    get: { draft.start != nil },
                    set: { draft.start = $0 ? (draft.start ?? CalendarMath.add(.day, 1, to: Date())) : nil }))
                if let start = draft.start {
                    DatePicker("Start", selection: Binding(get: { start }, set: { draft.start = $0 }),
                               displayedComponents: .date)
                }
                Toggle("La morgenkjøringen sortere den", isOn: $draft.letMorningSort)
                if let error { Text(error).foregroundStyle(.orange) }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Avbryt", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Legg i gjørelista") { Task { await lagre() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty || saving)
            }
            .padding()
        }
        .frame(minWidth: 460, minHeight: 460)
        .task {
            await tasks.loadSetupIfNeeded()
            if let s = suggestion {
                draft = TaskDraft(title: s.forslag.t ?? item.subject, description: s.forslag.w ?? "",
                                  project: s.forslag.p ?? "inn", context: s.forslag.c ?? "",
                                  due: TaskStore.parseDay(s.forslag.d), suggestionID: s.id)
                if let d = draft.due { hasDue = true; due = d }
                return
            }
            draft.title = item.subject
            let før = draft
            let body = message?.textBody ?? ""
            withAnimation(.snappy) { lagerForslag = true }
            let forslag = await TaskDrafter.draft(subject: item.subject, body: body, sender: item.senderName,
                                                  received: item.date, projects: tasks.projects)
            withAnimation(.snappy) { lagerForslag = false }
            if let forslag {
                // Har du begynt å skrive i tittel eller beskrivelse, beholdes det du skrev (feiljakt b13-10)
                let endretTittel = draft.title != før.title
                let endretTekst = draft.description != før.description
                var ny = forslag
                // Det du valgte mens Claude laget forslaget, står
                if draft.context != før.context { ny.context = draft.context }
                if draft.start != før.start { ny.start = draft.start }
                ny.letMorningSort = draft.letMorningSort
                if endretTittel { ny.title = draft.title }
                if endretTekst { ny.description = draft.description }
                withAnimation(.snappy) { draft = ny }
                if let d = forslag.due, !hasDue { hasDue = true; due = d }
            }
        }
    }

    private func lagre() async {
        saving = true
        defer { saving = false }
        draft.due = hasDue ? due : nil
        do {
            try await tasks.create(draft, from: item, account: accounts.account(item.accountID))
            dismiss()
        } catch {
            self.error = MailStore.describe(error)
        }
    }
}

// MARK: - Hvor navnet kommer fra

/// Klikk på avsendernavnet: endre navnet og velg hvor det synkes (Tor 5.12.2026, som på iPhone)
struct MacSenderName: View {
    let item: MailItem
    @State private var viser = false
    @State private var oppdater = 0

    var body: some View {
        let _ = oppdater
        Button { viser = true } label: {
            Text(item.senderName).fontWeight(.semibold)
        }
        .buttonStyle(.plain)
        .help("Endre navn")
        .onReceive(NotificationCenter.default.publisher(for: .brevNavnEndret)) { _ in oppdater += 1 }
        .sheet(isPresented: $viser) {
            EndreNavnArk(adresse: item.senderAddress, navnNå: item.sender.flatMap(NameBook.headerName))
        }
    }
}

// MARK: - Skriv ut og lagre som PDF


/// Lager en PDF av e-posten (med Fra/Til/Dato øverst) i en usynlig nettleser (Tor 2.12.2026)
@MainActor
final class MacUtskrift: NSObject, WKNavigationDelegate {
    private var web: WKWebView?
    private var ferdig: CheckedContinuation<Void, Never>?
    /// Lastingen feilet eller tok for lang tid (feiljakt b13-09)
    private var feilet = false

    private func fullfør(feil: Bool) {
        guard let c = ferdig else { return }
        ferdig = nil
        if feil { feilet = true }
        c.resume()
    }

    static func pdf(_ item: MailItem, _ message: Message?) async -> Data? {
        let u = MacUtskrift()
        return await u.lag(Utskrift.html(item, message))
    }

    private func lag(_ html: String) async -> Data? {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        // A4-bredde i punkter, så sidebruddene blir riktige
        let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 595, height: 842), configuration: config)
        view.navigationDelegate = self
        web = view
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            ferdig = c
            view.loadHTMLString(html, baseURL: nil)
            // Gir opp etter 20 s, så Skriv ut / Lagre som PDF aldri bare står og venter
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(20))
                self?.fullfør(feil: true)
            }
        }
        guard !feilet else {
            web = nil
            return nil
        }
        let data = try? await view.pdf(configuration: WKPDFConfiguration())
        web = nil
        // WKWebView lager én lang side; del den i A4-sider
        guard let data, let doc = PDFDocument(data: data) else { return data }
        return Self.iSider(doc) ?? data
    }

    private static func iSider(_ doc: PDFDocument) -> Data? {
        guard let side = doc.page(at: 0) else { return nil }
        let full = side.bounds(for: .mediaBox)
        let høyde: CGFloat = 842
        guard full.height > høyde else { return nil }
        let ut = PDFDocument()
        var y = full.maxY
        var n = 0
        while y > full.minY {
            guard let kopi = side.copy() as? PDFPage else { break }
            let boks = CGRect(x: full.minX, y: max(full.minY, y - høyde), width: full.width, height: min(høyde, y - full.minY))
            kopi.setBounds(boks, for: .mediaBox)
            kopi.setBounds(boks, for: .cropBox)
            ut.insert(kopi, at: n)
            n += 1
            y -= høyde
        }
        return ut.dataRepresentation()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Litt tid til bildene
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            fullfør(feil: false)
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        fullfør(feil: true)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        fullfør(feil: true)
    }

    /// Melding når PDF-en ikke kunne lages (før skjedde det ingenting)
    /// Feilbanneret øverst i stedet for en boks som må trykkes bort (gk-brev-4-03)
    private static func visFeil() {
        NotificationCenter.default.post(name: .brevNedlastingFeilet,
                                        object: "Fikk ikke laget PDF av e-posten – den lot seg ikke laste. Prøv igjen.")
    }

    /// Skriv ut (utskriftsvinduet har også «Lagre som PDF»)
    static func skrivUt(_ item: MailItem, _ message: Message?) async {
        guard let data = await pdf(item, message), let doc = PDFDocument(data: data) else { visFeil(); return }
        let info = NSPrintInfo.shared
        info.jobDisposition = .spool
        doc.printOperation(for: info, scalingMode: .pageScaleToFit, autoRotate: true)?.run()
    }

    static func lagrePDF(_ item: MailItem, _ message: Message?) async {
        guard let data = await pdf(item, message) else { visFeil(); return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        let navn = item.subject.replacingOccurrences(of: "/", with: "-").prefix(80)
        panel.nameFieldStringValue = "\(navn).pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try data.write(to: url) } catch { MacLagring.feil("PDF-en", error) }
    }
}

// MARK: Mottakere som kan klikkes (Tor 2.12.2026)

/// «Til:»/«Kopi:» der hvert navn er en boble: klikk utvider den med adressen, kopier- og endre-ikon
/// (Tor 7.12.2026, skisse A, som på iPhone). Høyreklikk gir menyen: kopier, ny e-post, legg til i Kontakter.
struct MacMottakerLinje: View {
    let etikett: String
    let adresser: [EmailAddress]
    var nyEpost: (String) -> Void
    /// Når e-posten ble sendt – gir det eldre navnet på adresser som går på omgang (Tor 10.12.2026)
    var dato: Date? = nil

    @State private var utvidet: String?
    @State private var endrer: EmailAddress?

    var body: some View {
        FlytLayout(avstand: 4, linjeavstand: 2) {
            Text("\(etikett):").foregroundStyle(.secondary)
            ForEach(Array(adresser.enumerated()), id: \.offset) { _, a in
                NavneBoble(adresse: a, tekst: NameBook.display(a, dato: dato),
                           utvidet: $utvidet) { endrer = $0 }
                    .help(a.address)
                    .contextMenu { PersonMeny(adresse: a, nyEpost: nyEpost) }
            }
        }
        .font(.callout)
        .sheet(item: $endrer) { a in
            EndreNavnArk(adresse: a.address, navnNå: NameBook.headerName(a))
        }
    }
}

/// Enkel flyt-layout: legger elementene etter hverandre og bryter linja når det ikke er plass
struct FlytLayout: Layout {
    var avstand: CGFloat = 4
    var linjeavstand: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        plasser(bredde: proposal.width ?? .infinity, subviews: subviews).storrelse
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = plasser(bredde: bounds.width, subviews: subviews)
        for (i, p) in r.punkter.enumerated() {
            let hel = subviews[i][HelLinje.self]
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y),
                              proposal: hel ? ProposedViewSize(width: bounds.width, height: nil) : .unspecified)
        }
    }

    private func plasser(bredde: CGFloat, subviews: Subviews) -> (punkter: [CGPoint], storrelse: CGSize) {
        var punkter: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, linjehoyde: CGFloat = 0, maks: CGFloat = 0
        for s in subviews {
            // Utvidet navneboble: egen linje i full bredde (Tor 7.12.2026, skisse A)
            if s[HelLinje.self], bredde.isFinite {
                if x > 0 { x = 0; y += linjehoyde + linjeavstand; linjehoyde = 0 }
                let st = s.sizeThatFits(ProposedViewSize(width: bredde, height: nil))
                punkter.append(CGPoint(x: 0, y: y))
                y += st.height + linjeavstand
                maks = max(maks, bredde)
                continue
            }
            let st = s.sizeThatFits(.unspecified)
            if x > 0, x + st.width > bredde { x = 0; y += linjehoyde + linjeavstand; linjehoyde = 0 }
            punkter.append(CGPoint(x: x, y: y))
            x += st.width + avstand
            linjehoyde = max(linjehoyde, st.height)
            maks = max(maks, x - avstand)
        }
        return (punkter, CGSize(width: maks, height: linjehoyde == 0 && y > 0 ? y - linjeavstand : y + linjehoyde))
    }
}

// MARK: - Uka møtet er i (som Almanakk og iPhone, Tor 3.12.2026)

/// Hele uka møtet eller forslaget er i, med kalenderen din, og «Uka før og etter».
/// Det nye møtet er oransje med stiplet kant; står det alt i kalenderen, får den hendelsen en grønn hake.
struct MacUkeKalender: View {
    let tittel: String
    let start: Date
    let slutt: Date
    let heleDagen: Bool
    @EnvironmentObject var calendar: CalendarStore
    @State private var utvidet = false
    /// Dagen du har trykket på: alle hendelsene med hele titlene (titlene i rutene kuttes uten «…», Tor 9.12/11.12.2026)
    @State private var apenDag: Date?

    private static let tid: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "HH:mm"; return f
    }()
    private static let månedÅr: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "LLLL yyyy"; return f
    }()
    private static let ukedag: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "EEE"; return f
    }()
    private static let oransje = Color.orange

    private var cal: Calendar { CalendarMath.cal }

    /// Hendelsen i kalenderen som er det samme møtet
    private var finnes: CalEvent? {
        calendar.samme(som: EventSuggestion(title: tittel, start: start, end: slutt, allDay: heleDagen, location: ""))
    }

    var body: some View {
        let mandag = CalendarMath.monday(of: start)
        let uker = utvidet ? [-1, 0, 1] : [0]
        let alt = finnes
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(Self.månedÅr.string(from: start).capitalizedFirst).font(.headline)
                if let alt {
                    Label("Står alt i kalenderen: «\(alt.title)»", systemImage: "checkmark.circle.fill")
                        .font(.callout.weight(.semibold)).foregroundStyle(.green)
                }
                Spacer()
                Button {
                    withAnimation(.snappy) { utvidet.toggle() }
                } label: {
                    Label(utvidet ? "Bare denne uka" : "Uka før og etter", systemImage: utvidet ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.borderless)
            }
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(Self.ukedag.string(from: CalendarMath.add(.day, i, to: mandag)).capitalizedFirst)
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            VStack(spacing: 0) {
                ForEach(uker, id: \.self) { u in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { i in
                            dag(CalendarMath.add(.day, i, to: CalendarMath.add(.weekOfYear, u, to: mandag)), finnes: alt)
                        }
                    }
                    .frame(height: 118)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5))
        }
        .task(id: CalendarMath.startOfMonth(start)) { await calendar.oppdaterFersk(around: start) }
    }

    private func dag(_ d: Date, finnes alt: CalEvent?) -> some View {
        Button { apenDag = d } label: { dagRute(d, finnes: alt) }
            .buttonStyle(.plain)
            .popover(isPresented: Binding(get: { apenDag == d }, set: { if !$0 { apenDag = nil } }), arrowEdge: .bottom) {
                dagListe(d, finnes: alt)
            }
    }

    /// Hele dagen med hele titlene – åpnes ved trykk på ruta
    private func dagListe(_ d: Date, finnes alt: CalEvent?) -> some View {
        let møtedag = cal.isDate(d, inSameDayAs: start)
        let liste = calendar.events(on: d).filter { calendar.isOwn($0.calendarKey) }.sorted { $0.start < $1.start }
        return VStack(alignment: .leading, spacing: 6) {
            Text(d, format: .dateTime.weekday(.wide).day().month(.wide)).font(.headline)
            if møtedag && alt == nil {
                Label((heleDagen ? "Hele dagen" : Self.tid.string(from: start)) + " " + tittel, systemImage: "calendar.badge.plus")
                    .foregroundStyle(Self.oransje)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if liste.isEmpty && !(møtedag && alt == nil) {
                Text("Ingenting i kalenderen").foregroundStyle(.secondary)
            }
            ForEach(liste) { e in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(e.allDay ? "Hele dagen" : Self.tid.string(from: e.start))
                        .monospacedDigit().foregroundStyle(.secondary)
                    Text(e.title)
                        .fontWeight(e.id == alt?.id ? .semibold : .regular)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.callout)
        .padding(12)
        .frame(width: 280, alignment: .leading)
    }

    private func dagRute(_ d: Date, finnes alt: CalEvent?) -> some View {
        let iDag = cal.isDateInToday(d)
        let møtedag = cal.isDate(d, inSameDayAs: start)
        let liste = calendar.events(on: d).filter { calendar.isOwn($0.calendarKey) }.sorted { $0.start < $1.start }
        let vis = (møtedag && alt == nil) ? 3 : 4
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Spacer()
                Text("\(cal.component(.day, from: d))")
                    .font(.callout.weight(iDag || møtedag ? .bold : .regular))
                    .foregroundStyle(iDag ? .white : (møtedag ? Self.oransje : .primary))
                    .frame(width: 22, height: 22)
                    .background(iDag ? Theme.accent : .clear, in: Circle())
            }
            if møtedag && alt == nil {
                // Det nye møtet: oransje med stiplet kant, som i Almanakk og på iPhone
                // Kuttes i kanten uten «…» som i Kalender-appen; trykk på ruta viser hele tittelen
                Text(heleDagen ? tittel : "\(Self.tid.string(from: start)) \(tittel)")
                    .font(.caption.weight(.semibold))
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    .clipped()
                    .background(Self.oransje.opacity(0.25), in: RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Self.oransje, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
            }
            ForEach(liste.prefix(vis)) { e in
                HStack(spacing: 4) {
                    if e.id == alt?.id {
                        Image(systemName: "checkmark.circle.fill").font(.caption2).foregroundStyle(.green)
                    } else {
                        RoundedRectangle(cornerRadius: 1.5).fill(calendar.calendar(e.calendarKey)?.color ?? .gray).frame(width: 3)
                    }
                    Text(e.allDay ? e.title : "\(Self.tid.string(from: e.start)) \(e.title)")
                        .font(.caption)
                        .fontWeight(e.id == alt?.id ? .semibold : .regular)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 14, maxHeight: 14, alignment: .leading)
                .clipped()
            }
            if liste.count > vis {
                Text("+\(liste.count - vis) til").font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(møtedag ? Self.oransje.opacity(0.06) : Color.clear)
        .overlay(Rectangle().stroke(Color.secondary.opacity(0.15), lineWidth: 0.5))
        .contentShape(Rectangle())
        .help(liste.map { ($0.allDay ? "Hele dagen" : Self.tid.string(from: $0.start)) + " " + $0.title }.joined(separator: "\n"))
    }
}

// MARK: - Poengene i sidemenyen (Tor 3.12.2026)

/// Nederst i sidemenyen: ringen med dagsmålet «mer ut enn inn», poengene i dag og tom-innboks-rekken.
struct MacPoengKort: View {
    @ObservedObject private var poeng = PoengStore.shared

    var body: some View {
        HStack(spacing: 10) {
            PoengRing(storrelse: 40)
            VStack(alignment: .leading, spacing: 1) {
                if let s = poeng.status {
                    Text("\(s.poeng) poeng i dag").font(.callout.weight(.semibold)).monospacedDigit()
                        .contentTransition(.numericText())
                    Text(s.lukket >= s.dagsmal ? "Dagsmålet er nådd" : "\(s.dagsmal - s.lukket) til dagsmålet")
                        .font(.caption).foregroundStyle(.secondary)
                    if s.tom_rekke > 0 {
                        Label("Tom innboks \(s.tom_rekke) d", systemImage: "checkmark.seal.fill")
                            .font(.caption).foregroundStyle(.green)
                    }
                } else {
                    Text("Poeng").font(.callout.weight(.semibold))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
        .task { await poeng.oppdater(tving: true) }
        .help("Gjort og strøket i dag mot dagsmålet (det som kom inn i dag pluss 5). Samme poeng som i Gjøreliste.")
    }
}


/// Gjøremålet til e-posten, fra den oransje knappen i verktøylinja (Tor 3.12.2026)
struct MacGjoremalPopover: View {
    let task: GjorelisteAPI.LinkedTask
    let kanArkivere: Bool
    /// Arkiver hele samtalen. true = behold gjøremålet (ikke huk av)
    let arkiver: (_ behold: Bool) -> Void
    @EnvironmentObject var tasks: TaskStore
    /// Tittelen redigeres rett i feltet, som på iPhone (Tor 4.12.2026)
    @State private var tittel = ""
    @FocusState private var redigerer: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Bekreftelsen øverst, som på iPhone (ønskeliste 18.12.2026, skisse A)
            Label(task.done == true ? "Gjort i Gjøreliste" : (task.dropped == true ? "Strøket i Gjøreliste" : "Ligger i Gjøreliste"),
                  systemImage: "checkmark.circle.fill")
                .font(.callout.weight(.semibold))
                .foregroundStyle(Color.green)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(Color.green.opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text("Slik ser det ut i Gjøreliste").font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: task.done == true ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(task.isOpen ? Color.secondary : Color.green)
                VStack(alignment: .leading, spacing: 3) {
                    TextField("Tittel", text: $tittel, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.headline)
                        .focused($redigerer)
                        .onSubmit { lagre() }
                        .onChange(of: redigerer) { _, fokus in if !fokus { lagre() } }
                        .onAppear { if tittel.isEmpty { tittel = task.t } }
                        .onDisappear { lagre() }
                    if let feil = tasks.error { Text(feil).font(.callout).foregroundStyle(.orange) }
                    if let note = task.note, !note.isEmpty {
                        Text(note).font(.callout).foregroundStyle(.secondary)
                    }
                    if task.isOpen, let d = TaskStore.parseDay(task.d) {
                        Text("Frist " + d.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "nb_NO"))))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                if let p = task.pts {
                    Text(task.isOpen ? "+\(p)" : "✓ \(p)").font(.title2.weight(.heavy)).monospacedDigit()
                        .foregroundStyle(task.isOpen ? Color.orange : Color.green)
                }
            }
            if task.isOpen {
                Text("Arkiverer du e-posten, er gjøremålet gjort og du får poengene.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if kanArkivere {
                Button { arkiver(false) } label: {
                    KnappEtikett(tekst: "Huk av og arkiver", symbol: "checkmark.circle", hoyde: 16, fyll: true)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .keyboardShortcut(.defaultAction)
                Button { arkiver(true) } label: {
                    Label("Arkiver, behold gjøremålet", systemImage: "archivebox").frame(maxWidth: .infinity)
                }
                .help("Arkiverer e-posten, og gjøremålet står igjen i Gjøreliste")
            }
            Button { NesteGjoremalStore.apne(gjoremal: task.id) } label: {
                Label("Åpne i Gjøreliste", systemImage: "arrow.up.forward.app").frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .frame(width: 360)
    }

    private func lagre() {
        let ny = tittel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ny.isEmpty else { tittel = task.t; return }
        guard ny != task.t else { return }
        tasks.error = nil
        Task { await tasks.rename(task, to: ny) }
    }
}

/// Claudes forslag til gjøremål, fra den blå ✦-knappen i verktøylinja (ønskeliste 18.12.2026, som på iPhone)
struct MacGjoremalForslagPopover: View {
    let item: MailItem
    let forslag: GjorelisteAPI.Suggestion
    let leggTil: () -> Void
    @EnvironmentObject var tasks: TaskStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Forslag fra Claude").font(.caption).foregroundStyle(.secondary)
            Text(forslag.forslag.t ?? item.subject).font(.headline).fixedSize(horizontal: false, vertical: true)
            Button(action: leggTil) {
                KnappEtikett(tekst: "Legg til i Gjøreliste", symbol: "plus.circle", hoyde: 16, fyll: true)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            Button(role: .destructive) {
                Task { await tasks.reject(forslag) }
            } label: {
                Label("Avvis", systemImage: "xmark.circle").frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .frame(width: 320)
    }
}
