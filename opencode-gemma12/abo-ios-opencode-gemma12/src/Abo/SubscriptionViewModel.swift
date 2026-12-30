import Foundation
import SwiftUI

class SubscriptionViewModel: ObservableObject {
    @Published var abos: [Abo] = []
    @Published var showAddForm: Bool = false
    @Published var lastStoppedAbo: Abo?
    @Published var undoMessage: String = ""
    
    private let userDefaults = UserDefaults.standard
    private let key = "abos_list"

    init() {
        load()
    }

    func load() {
        if let data = userDefaults.data(forKey: key),
           let content = String(data: data, encoding: .utf8) {
            self.abos = Lagring.les(tekst: content)
        }
    }

    func save() {
        let content = Lagring.skriv(abos: abos)
        userDefaults.set(content, forKey: key)
    }

    func addAbo(navn: String, prisString: String) {
        let pris = Double(prisString.replacingOccurrences(of: ",", with: ".")) ?? 0.0
        let newAbo = Abo(id: UUID().uuidString, navn: navn, pris: pris, hverMaaned: 1, delesMed: 1, startdato: Date(), stoppdato: nil)
        abos.append(newAbo)
        save()
        showAddForm = false
    }

    func stopAbo(id: String) {
        if let index = abos.firstIndex(where: { $0.id == id }) {
            let stopped = abos[index]
            abos[index].stoppdato = Date()
            lastStoppedAbo = stopped
            undoMessage = "Angre stoppet av \(stopped.navn)"
            save()
        }
    }

    func undoStop() {
        if let stopped = lastStoppedAbo {
            if let index = abos.firstIndex(where: { $0.id == stopped.id }) {
                abos[index].stoppdato = nil
            }
            lastStoppedAbo = nil
            undoMessage = ""
            save()
        }
    }

    var currentMonthTotal: Double {
        let date = Date()
        var total = 0.0
        for abo in abos {
            if let next = Regler.nesteTrekk(abo: abo, fra: date) {
                if Regler.calendar.component(.month, from: next) == Regler.calendar.component(.month, from: date) && Regler.calendar.component(.year, from: next) == Regler.calendar.component(.year, from: date) {
                    total += Regler.minAndel(abo: abo)
                }
            }
        }
        return total
    }
}
