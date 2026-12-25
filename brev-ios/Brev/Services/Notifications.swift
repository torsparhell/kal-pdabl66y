import Foundation
#if os(iOS)
import UIKit
#endif
import UserNotifications
import SwiftMail
#if os(iOS)
import BackgroundTasks
#endif

/// Varsler: ny e-post (sjekkes i bakgrunnen når iOS tillater det) og kalenderhendelser.
@MainActor
final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()
    static let refreshTaskID = "no.sparhell.brev.refresh"

    /// E-posten som skal åpnes etter trykk på et varsel (MailItem.id)
    @Published var openItemID: String?
    /// Message-ID for e-posten i varselet, så den finnes selv om UID-en ikke stemmer lenger
    var openMessageID: String?
    /// Trykk på «E-post ikke sendt»: Utboks skal åpnes (gk-brev-40, 13.12.2026)
    @Published var openOutbox = false
    @Published private(set) var authorized = false

    private let center = UNUserNotificationCenter.current()
    static let mailCategory = "brev.mail"

    /// Settes av appen ved oppstart, så handlingene i varselet (arkiver/svar) kan utføres i bakgrunnen
    private weak var accounts: AccountStore?
    private weak var mail: MailStore?

    override init() {
        super.init()
        center.delegate = self
        registerCategories()
    }

    func syncScheduled() async { await mail?.syncScheduled() }

    /// Stille push: e-post er arkivert eller slettet et annet sted, så innboksen hentes på nytt (Tor 17.12.2026)
    func innboksEndret() async { await mail?.hentInnboks() }

    /// Fra push i bakgrunnen: hent e-posten (og bildene) før du åpner den
    func prefetch(accountID: UUID, uid: UInt32) async {
        // Hver ny e-post vekker Brev: send det som er planlagt og har passert tidspunktet
        await mail?.flushOutbox()
        await mail?.prefetchFromPush(accountID: accountID, uid: uid)
    }

    func configure(accounts: AccountStore, mail: MailStore) {
        self.accounts = accounts
        self.mail = mail
    }

    /// Mac: varsle om ny e-post som innboksen nettopp hentet (Mac-en har ikke ekte push, Tor 8.12.2026)
    func varsleNye(_ nye: [MailItem], accounts: AccountStore, settings: SettingsStore) async {
        for item in nye.sorted(by: { $0.date < $1.date }).suffix(5) {
            guard let account = accounts.active.first(where: { $0.id == item.accountID }) else { continue }
            var prefs = settings.notify(for: account.id)
            // Forslag: VIP varsles alltid, dempede samtaler aldri
            if VipDemp.shared.erDempet(item) { continue }
            if VipDemp.shared.erVip(item) { prefs.enabled = true }
            guard prefs.enabled else { continue }
            var message: Message?
            if prefs.showPreview {
                let service = MailService(account: account)
                message = try? await service.fetchMessage(item)
                await service.disconnect()
            }
            await notify(item, message: message, account: account, prefs: prefs)
        }
    }

    /// Hold inne et e-postvarsel: bare Arkiver (Tor 1.12.2026: hurtigsvar fjernet).
    /// Ingen egen varselutvidelse: varselet har teksten fra start, så det endrer ikke størrelse og
    /// knappene står stille når du trykker.
    private func registerCategories() {
        let archive = UNNotificationAction(identifier: "archive", title: "Arkiver", options: [],
                                           icon: UNNotificationActionIcon(systemImageName: "archivebox"))
        let mailCategory = UNNotificationCategory(identifier: Self.mailCategory, actions: [archive],
                                                  intentIdentifiers: [], options: [])
        center.setNotificationCategories([mailCategory])
    }

    func refreshStatus() async {
        let status = await center.notificationSettings().authorizationStatus
        authorized = status == .authorized || status == .provisional
    }

    @discardableResult
    func requestPermission() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        authorized = granted
        return granted
    }

    // MARK: Bakgrunnssjekk

    func scheduleBackgroundRefresh() {
        #if os(iOS)
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
        #endif
    }

    /// Kjøres i bakgrunnen: sjekker innboksene og varsler om ny, ulest e-post
    func checkForNewMail(accounts: AccountStore, settings: SettingsStore) async {
        scheduleBackgroundRefresh()
        // Send det som ligger i utboksen først
        await mail?.flushOutbox()
        // Uleste telles én gang per e-post (Message-ID), som i appen: samme e-post i flere kontoer, kopien til
        // deg selv og det reglene ryddet bort ga for høyt tall på ikonet etter bakgrunnssjekk (gk-brev-40)
        var uleste = Set<String>()
        for account in accounts.active {
            let prefs = settings.notify(for: account.id)
            // Én forbindelse per konto, som kobles fra også når vi hopper over kontoen (feiljakt b08-07)
            let service = MailService(account: account)
            guard let mails = try? await service.fetchInbox(limit: 25) else {
                await service.disconnect()
                continue
            }
            let lastSeen = Self.lastSeenUID(account.id)
            let kopier = EgenKopi.ids   // kopien til deg selv av det du sender fra sparhell, varsles ikke
            let fresh = mails.filter { $0.uid > lastSeen && !$0.isSeen && !kopier.contains($0.info.messageId?.description ?? "") }
                .sorted { $0.date < $1.date }
            // Høyeste UID lagres først når varslene er vist: går bakgrunnstiden ut midt i, varsles de neste gang (gk-brev-1-18)
            let maxUID = mails.map(\.uid).max()
            // Reglene kjøres også når appen ikke er åpen, og det de rydder bort (spam o.l.) varsles ikke (fra 0.24)
            let quiet = await self.mail?.applyRulesInBackground(fresh) ?? []
            for m in mails where !m.isSeen && !quiet.contains(m.id) {
                let mid = m.info.messageId?.description
                if let mid, kopier.contains(mid) { continue }
                uleste.insert(mid ?? m.id)
            }
            // Med ekte push varsler serveren (brev-push), så Brev ikke varsler to ganger
            // VIP varsles også fra en konto med varsler av, dempede samtaler aldri (som brev-push)
            let varsles = fresh.filter { !quiet.contains($0.id) && !VipDemp.shared.erDempet($0)
                && (prefs.enabled || VipDemp.shared.erVip($0)) }
            guard !varsles.isEmpty, lastSeen > 0, !PushAPI.aktiv else {
                if let maxUID { Self.setLastSeenUID(maxUID, for: account.id) }
                await service.disconnect()
                continue
            }
            for mail in varsles.suffix(5) {
                // Hent teksten før varselet vises (som Spark): da står forhåndsvisningen der fra start
                var message: Message?
                if prefs.showPreview { message = try? await service.fetchMessage(mail) }
                await notify(mail, message: message, account: account, prefs: prefs)
                Self.setLastSeenUID(mail.uid, for: account.id)
            }
            if let maxUID { Self.setLastSeenUID(maxUID, for: account.id) }
            await service.disconnect()
        }
        await mail?.ryddEgenKopi()
        if settings.badgeUnread { try? await center.setBadgeCount(uleste.count) }
    }

    private func notify(_ mail: MailItem, message: Message?, account: Account, prefs: AccountNotify) async {
        let content = UNMutableNotificationContent()
        content.title = mail.senderName
        if prefs.showPreview {
            content.subtitle = mail.subject
            // Omtrent fire linjer, som Spark. Kort nok til at varselet ikke vokser når du holder inne.
            let text = message.map(MailStore.preview(of:)) ?? mail.preview ?? ""
            content.body = String(Self.cleanPreview(text).prefix(170))
        } else {
            content.body = "Ny e-post til \(account.label)"
        }
        if prefs.sound { content.sound = .default }
        content.threadIdentifier = "brev"   // alle Brev-varsler i én stabel (Tor 2.12.2026)
        content.categoryIdentifier = Self.mailCategory
        var info: [String: Any] = [
            "itemID": mail.id,
            "accountID": account.id.uuidString,
            "uid": Int(mail.uid),
            "folder": mail.folder,
            "replyTo": mail.svarTil.first?.address ?? mail.senderAddress,
            "senderName": mail.senderName,
            "subject": mail.subject,
            "date": mail.date.timeIntervalSince1970,
        ]
        if let id = mail.info.messageId?.description { info["messageID"] = id }
        info["references"] = ((mail.info.references ?? []) + [mail.info.messageId].compactMap { $0 }).map(\.description)
        content.userInfo = info
        let request = UNNotificationRequest(identifier: "mail-" + mail.id, content: content, trigger: nil)
        try? await center.add(request)
    }

    /// Fjerner vanlig nyhetsbrev-støy øverst («Har du problemer med å se denne e-posten? …»)
    static func cleanPreview(_ text: String) -> String {
        var t = text
        let noise = [
            "(?i)^har du problemer med å se (denne )?e-?posten\\??\\s*(vis (denne e-?posten )?i (nettleseren|nettleser)( din)?\\.?)?\\s*",
            "(?i)^(se|vis|åpne) (denne )?e-?posten i (nettleseren|nettleser)( din)?\\.?\\s*",
            "(?i)^(having trouble viewing this (e-?mail|message)\\??|view (this e-?mail )?in (your )?browser\\.?)\\s*",
        ]
        for _ in 0..<2 {
            for pattern in noise { t = t.replacingOccurrences(of: pattern, with: "", options: .regularExpression) }
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Fjerne varsler for e-post som er tatt hånd om

    /// Er varselet for en av disse e-postene? Sammenligner Brevs ID og Message-ID (samme e-post i en annen konto).
    private nonisolated static func gjelder(_ n: UNNotification, ids: Set<String>, mids: Set<String>) -> Bool {
        let info = n.request.content.userInfo
        if let id = info["itemID"] as? String, ids.contains(id) { return true }
        if let mid = info["messageID"] as? String, mids.contains(mid) { return true }
        return false
    }

    /// E-posten er åpnet, lest, arkivert, slettet eller flyttet: varselet på låseskjermen fjernes
    /// (Tor 7.12.2026: varselet ble liggende etter at e-posten var lest og arkivert).
    func fjernVarsler(for items: [MailItem]) {
        let ids = Set(items.map(\.id))
        let mids = Set(items.compactMap { $0.info.messageId?.description })
        guard !ids.isEmpty else { return }
        let center = self.center
        Task {
            let levert = await center.deliveredNotifications()
            let fjern = levert.filter { Self.gjelder($0, ids: ids, mids: mids) }.map(\.request.identifier)
            if !fjern.isEmpty { center.removeDeliveredNotifications(withIdentifiers: fjern) }
        }
    }

    /// Varsler for disse e-postene (ID-en serveren bruker, «KONTO-UID») fjernes – fra stille push når e-posten er
    /// arkivert eller lest på en annen enhet (Tor 17.12.2026)
    func fjernVarsler(ider: [String]) async {
        let sett = Set(ider.map { $0.uppercased() })
        let levert = await center.deliveredNotifications()
        let fjern = levert.filter { n in
            let id = n.request.identifier
            if id.hasPrefix("mail-"), sett.contains(String(id.dropFirst(5)).uppercased()) { return true }
            if let item = n.request.content.userInfo["itemID"] as? String, sett.contains(item.uppercased()) { return true }
            return false
        }.map(\.request.identifier)
        if !fjern.isEmpty { center.removeDeliveredNotifications(withIdentifiers: fjern) }
    }

    /// Etter at innboksen er hentet: varsler for e-post som ikke lenger ligger ulest i innboksen
    /// (lest eller arkivert på Mac, i Gmail eller i en annen app) fjernes også.
    /// Bare for kontoer som ble hentet nå, bare varsler som kom før hentingen startet, og bare
    /// e-post innenfor det som ble hentet (eldre uleste e-poster lenger ned i innboksen røres ikke).
    func ryddVarsler(innboks: [MailItem], hentet: [MailItem], kontoer: Set<UUID>, startet: Date) {
        let uleste = innboks.filter { !$0.isSeen && $0.folder == "INBOX" }
        let ids = Set(uleste.map(\.id))
        let mids = Set(uleste.compactMap { $0.info.messageId?.description })
        let lavesteUID: [String: Int] = Dictionary(grouping: hentet, by: \.accountID).reduce(into: [:]) { r, par in
            if let min = par.value.map(\.uid).min() { r[par.key.uuidString.uppercased()] = Int(min) }
        }
        let hentedeKontoer = Set(kontoer.map { $0.uuidString.uppercased() })
        let center = self.center
        Task {
            let levert = await center.deliveredNotifications()
            let fjern = levert.filter { n in
                guard n.request.identifier.hasPrefix("mail-"), n.date < startet else { return false }
                let info = n.request.content.userInfo
                guard let konto = (info["accountID"] as? String)?.uppercased(), hentedeKontoer.contains(konto),
                      let uid = info["uid"] as? Int, let laveste = lavesteUID[konto], uid >= laveste else { return false }
                return !Self.gjelder(n, ids: ids, mids: mids)
            }.map(\.request.identifier)
            if !fjern.isEmpty { center.removeDeliveredNotifications(withIdentifiers: fjern) }
        }
    }

    // MARK: Handlinger fra varselet

    private func handleMailAction(_ response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let accountText = info["accountID"] as? String, let accountID = UUID(uuidString: accountText),
              let uid = info["uid"] as? Int, let account = accounts?.account(accountID) else { return }
        let folder = info["folder"] as? String ?? "INBOX"
        let itemID = info["itemID"] as? String

        switch response.actionIdentifier {
        case "archive":
            if let itemID, let mail, let item = mail.item(itemID) {
                await mail.archive(item, quiet: true)
            } else {
                // E-posten er ikke lastet (Brev ble vekket av varselet): arkiver rett på serveren, prøv én gang til,
                // og si fra hvis det ikke gikk – før forsvant feilen stille og e-posten ble liggende (gk-brev-40)
                var feil: Error?
                for forsøk in 0..<2 {
                    if forsøk > 0 { try? await Task.sleep(for: .seconds(2)) }
                    let service = MailService(account: account)
                    do {
                        try await service.archive(UInt32(uid), in: folder)
                        feil = nil
                    } catch {
                        feil = error
                    }
                    await service.disconnect()
                    if feil == nil { break }
                }
                if let feil {
                    let content = UNMutableNotificationContent()
                    content.title = "Fikk ikke arkivert"
                    let emne = (info["subject"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "(uten emne)"
                    var grunn = MailStore.describe(feil).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !grunn.hasSuffix(".") { grunn += "." }
                    content.body = "«\(emne)»: \(grunn) Åpne Brev og arkiver den der."
                    content.threadIdentifier = "brev"
                    content.userInfo = info   // trykk åpner e-posten
                    try? await center.add(UNNotificationRequest(identifier: "arkivfeil-" + (itemID ?? UUID().uuidString),
                                                                content: content, trigger: nil))
                }
            }
        default:
            break
        }
    }

    // Høyeste UID vi har sett per konto (så bare nye e-poster varsles)
    static func lastSeenUID(_ id: UUID) -> UInt32 {
        UInt32(UserDefaults.standard.integer(forKey: "brev.lastUID." + id.uuidString))
    }

    static func setLastSeenUID(_ uid: UInt32, for id: UUID) {
        if uid > lastSeenUID(id) { UserDefaults.standard.set(Int(uid), forKey: "brev.lastUID." + id.uuidString) }
    }

    func updateBadge(unread: Int, enabled: Bool) {
        Task { try? await center.setBadgeCount(enabled ? unread : 0) }
    }

    // MARK: Utsatt e-post

    /// Varsel når en utsatt e-post kommer tilbake i innboksen
    func scheduleSnoozeReturn(_ item: MailItem, at date: Date) {
        Task {
            if !authorized { await requestPermission() }
            let content = UNMutableNotificationContent()
            content.title = item.senderName
            content.subtitle = item.subject
            content.body = "Tilbake i innboksen"
            content.sound = .default
            content.threadIdentifier = "brev"   // samme stabel som de andre Brev-varslene (Tor 14.12.2026)
            content.userInfo = ["itemID": item.id]
            let comps = CalendarMath.cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let request = UNNotificationRequest(identifier: "snooze-" + item.id, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
            try? await center.add(request)
        }
    }

    func cancelSnoozeReturn(_ item: MailItem) {
        center.removePendingNotificationRequests(withIdentifiers: ["snooze-" + item.id])
    }

    // MARK: Kalendervarsler

    /// Planlegger varsler for hendelser de neste sju dagene (iOS tillater maks 64 ventende varsler)
    // MARK: Utboks

    /// Varsel om e-posten fortsatt ikke er sendt etter 15 minutter. Fjernes når den blir sendt.
    /// Varselet sier alltid hvorfor e-posten ikke er sendt, når Brev vet det (Tor 2.12.2026).
    /// Kalles på nytt etter hvert mislykket forsøk, så teksten har siste grunn.
    func scheduleOutboxReminder(_ entry: OutboxEntry, reason: String? = nil) async {
        let content = UNMutableNotificationContent()
        content.title = "E-post ikke sendt"
        let subject = entry.subject.isEmpty ? "(uten emne)" : entry.subject
        let til = entry.recipients.first?.address ?? "mottakeren"
        if let reason, !reason.isEmpty {
            content.body = "«\(subject)» til \(til): \(reason). Brev prøver igjen – åpne Utboks for å rette eller sende nå."
        } else {
            content.body = "«\(subject)» til \(til) er ikke sendt ennå. Åpne Brev for å prøve igjen."
        }
        content.sound = .default
        content.threadIdentifier = "brev"
        content.userInfo = ["outbox": entry.id.uuidString]
        // Planlagt (Send senere): påminnelsen kommer 15 minutter etter tidspunktet, hvis den ikke er sendt
        // (Ved et nytt forsøk beholdes tidspunktet: 15 minutter etter at du trykket Send, eller etter planlagt tid)
        let start = entry.scheduled == true ? (entry.sendAfter ?? entry.created) : entry.created
        let frist = max(5, start.addingTimeInterval(15 * 60).timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: frist, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: "outbox-" + entry.id.uuidString,
                                                    content: content, trigger: trigger))
    }

    /// Feil som ikke går over av seg selv: varsel med en gang, med grunnen og hva du kan gjøre
    func notifyOutboxStopped(_ entry: OutboxEntry, reason: String) async {
        center.removePendingNotificationRequests(withIdentifiers: ["outbox-" + entry.id.uuidString])
        let content = UNMutableNotificationContent()
        content.title = "E-post ikke sendt"
        let subject = entry.subject.isEmpty ? "(uten emne)" : entry.subject
        content.body = "«\(subject)»: \(reason) Den ligger i Utboks – trykk for å rette den."
        content.sound = .default
        content.threadIdentifier = "brev"
        content.userInfo = ["outbox": entry.id.uuidString]
        try? await center.add(UNNotificationRequest(identifier: "outbox-" + entry.id.uuidString, content: content, trigger: nil))
    }

    func cancelOutboxReminder(_ id: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: ["outbox-" + id.uuidString])
        center.removeDeliveredNotifications(withIdentifiers: ["outbox-" + id.uuidString])
    }

    func scheduleEventAlerts(_ events: [CalEvent], minutesBefore: Int, enabled: Bool) async {
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("event-") })
        guard enabled, authorized else { return }
        let now = Date()
        let limit = now.addingTimeInterval(7 * 86400)
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "HH:mm"
        var count = 0
        // Heldagshendelser i dag har start kl. 00:00 – de skal likevel varsles kl. 09 (feiljakt b08-04)
        // Grensen på sju dager gjelder når varselet kommer, ikke når hendelsen starter: et varsel en uke eller mer før
        // ble ellers aldri planlagt (kontroll 22.12.2026, som i Almanakk)
        var planlagt: [(event: CalEvent, fire: Date)] = []
        for event in events where (event.allDay ? event.end > now : event.start > now) {
            // Varselet på hendelsen går foran standarden, som i Almanakk: «Ingen» ga før varsel fra Brev likevel (kontroll 22.12.2026)
            if event.alertMinutes == -1 { continue }
            let fire: Date = event.allDay && event.alertMinutes == nil
                ? (CalendarMath.cal.date(bySettingHour: 9, minute: 0, second: 0, of: event.start) ?? event.start)
                : event.start.addingTimeInterval(Double(-(event.alertMinutes ?? minutesBefore) * 60))
            if fire > now, fire < limit { planlagt.append((event, fire)) }
        }
        for (event, fire) in planlagt.sorted(by: { ($0.fire, $0.event.id) < ($1.fire, $1.event.id) }) {
            let content = UNMutableNotificationContent()
            content.title = event.title
            let dagerTil = CalendarMath.cal.dateComponents([.day], from: CalendarMath.cal.startOfDay(for: fire),
                                                           to: CalendarMath.cal.startOfDay(for: event.start)).day ?? 0
            let heldags = dagerTil <= 0 ? "I dag" : dagerTil == 1 ? "I morgen"
                : KalFmt.nb("EEEE d. MMMM").string(from: event.start).capitalizedFirst
            content.body = event.allDay ? heldags : "\(f.string(from: event.start))–\(f.string(from: event.end))"
                + ((event.location?.isEmpty == false) ? " · \(event.location!)" : "")
            content.sound = .default
            content.threadIdentifier = "brev"
            let comps = CalendarMath.cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let request = UNNotificationRequest(identifier: "event-" + event.id, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
            try? await center.add(request)
            count += 1
            if count >= 50 { break }
        }
    }

    // MARK: Delegat

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        // E-postvarsler vises ikke mens appen er åpen (du ser e-posten i lista); kalendervarsler vises
        let id = notification.request.identifier
        // Push om ny e-post mens Brev er åpent: legg den i lista med en gang, så den også dukker opp
        // i samtalen som står åpen (Tor 8.12.2026). iOS vekker ikke alltid bakgrunnshentingen i forgrunnen.
        let info = notification.request.content.userInfo
        if let konto = (info["accountID"] as? String).flatMap(UUID.init(uuidString:)),
           let uid = (info["uid"] as? NSNumber)?.uint32Value {
            Task { await self.prefetch(accountID: konto, uid: uid) }
        }
        return id.hasPrefix("event-") || id.hasPrefix("snooze-") ? [.banner, .sound] : []
    }

    /// Med ferdig-svar i stedet for `async`: async-utgaven svarte iOS fra en bakgrunnstråd, og UIKit kan da stoppe appen
    /// (krasj i Gjøreliste 21.12.2026). Svaret gis alltid på hovedtråden (kontroll 22.12.2026).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { @MainActor in
            await self.varselTrykket(response)
            completionHandler()
        }
    }

    private func varselTrykket(_ response: UNNotificationResponse) async {
        let action = response.actionIdentifier
        if action == "archive" {
            await handleMailAction(response)
            return
        }
        let info = response.notification.request.content.userInfo
        // «E-post ikke sendt – trykk for å rette»: åpne Utboks (gk-brev-40)
        if info["outbox"] != nil {
            openOutbox = true
            return
        }
        let id = info["itemID"] as? String
        let messageID = info["messageID"] as? String
        openMessageID = messageID
        openItemID = id
    }
}
