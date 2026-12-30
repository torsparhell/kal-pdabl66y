import SwiftUI

/// Lille stolpe som viser hvor viel av intervallet som er gått. Skjules når oppgaven er på pause.
struct Maaler: View {
    let dagerIgjen: Int?
    let intervallDager: Int

    var body: some View {
        if let d = dagerIgjen {
            let andel = min(max(1 - Double(d) / Double(max(intervallDager, 1)), 0), 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.2))
                    .frame(width: 44, height: 6)
                Capsule()
                    .fill(d <= 0 ? Color.orange : Color.blue)
                    .frame(width: 44 * andel, height: 6)
            }
        }
    }
}