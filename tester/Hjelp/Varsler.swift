// Varslene i testene: Apples varselsenter krasjer uten en app rundt, og testene skal ikke lage varsler på maskinen.
// Samme navn som Apples type, i samme modul som appkoden – så det er denne appkoden bruker.
import Foundation
import UserNotifications

final class UNUserNotificationCenter: @unchecked Sendable {
    nonisolated(unsafe) private static let felles = UNUserNotificationCenter()
    static func current() -> UNUserNotificationCenter { felles }
    var planlagt: [UNNotificationRequest] = []
    weak var delegate: AnyObject?
    struct Tilgang { let authorizationStatus: UNAuthorizationStatus }

    func pendingNotificationRequests() async -> [UNNotificationRequest] { planlagt }
    func getPendingNotificationRequests(completionHandler: @escaping ([UNNotificationRequest]) -> Void) { completionHandler(planlagt) }
    func removePendingNotificationRequests(withIdentifiers ider: [String]) { planlagt.removeAll { ider.contains($0.identifier) } }
    func removeDeliveredNotifications(withIdentifiers: [String]) {}
    func removeAllPendingNotificationRequests() { planlagt = [] }
    func add(_ r: UNNotificationRequest) async throws { planlagt.removeAll { $0.identifier == r.identifier }; planlagt.append(r) }
    func add(_ r: UNNotificationRequest, withCompletionHandler: ((Error?) -> Void)? = nil) {
        planlagt.removeAll { $0.identifier == r.identifier }; planlagt.append(r); withCompletionHandler?(nil)
    }
    func requestAuthorization(options: UNAuthorizationOptions = []) async throws -> Bool { true }
    func requestAuthorization(options: UNAuthorizationOptions = [], completionHandler: @escaping (Bool, Error?) -> Void) { completionHandler(true, nil) }
    func setNotificationCategories(_: Set<UNNotificationCategory>) {}
    func notificationSettings() async -> Tilgang { Tilgang(authorizationStatus: .authorized) }
    func deliveredNotifications() async -> [UNNotification] { [] }
    func setBadgeCount(_: Int) async throws {}
}
