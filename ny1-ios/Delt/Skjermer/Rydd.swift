import SwiftUI

/// Den lave linja over skrivefeltet når samtalen er nesten full
struct RyddLinje: View {
    let ramme: Ramme
    private var motor: Motor { ramme.motor }

    var body: some View {
        if let s = motor.apen {
            if motor.rydder.contains(s.id) {
                linje {
                    Ring().frame(width: 16, height: 16)
                    Text("Rydder")
                    Liten("Avbryt") { motor.stopp(s.id) }
                }
            } else if s.nestenFull, !motor.svarer(s.id), motor.koblet {
                linje {
                    Text("Nesten full").foregroundStyle(.secondary)
                    Liten("Rydd og fortsett", "arrow.triangle.2.circlepath") { rydd() }
                }
            }
        }
    }
    private func linje<K: View>(@ViewBuilder _ innhold: () -> K) -> some View {
        HStack(spacing: 10) { innhold() }
            .font(.footnote.weight(.medium)).frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.top, 4)
    }
    private func rydd() {
        let startet = motor.rydd { [weak ramme] angre in ramme?.boble = Boble(tekst: "Ryddet", angre: angre) }
        if !startet { ramme.boble = Boble(tekst: "Ingen modell er klar") }
    }
}
