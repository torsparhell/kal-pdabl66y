import Foundation

/// Et sted appen vil vite om: ringen rundt det, og om den skal si fra når Tor kommer eller drar.
/// Egen fil uten telefonens rammeverk, så regelen under kan prøves (tester/Tester/Gjoreliste).
struct Ringsted: Equatable {
    var id: String
    var lat: Double
    var lon: Double
    var radius: Double = 200
    var vedAnkomst: Bool

    /// iOS er upålitelig under 100 meter
    var brukbarRadius: Double { max(radius, 100) }

    /// Er ringen iOS alt passer på, den samme? Endres avstanden (config «gjoreliste_hjem»), må stedet legges inn på nytt –
    /// før ble bare posisjonen sammenlignet, så telefonen brukte den gamle avstanden (kontroll 26.12.2026).
    func erSammeRing(lat gammelLat: Double, lon gammelLon: Double, radius gammelRadius: Double) -> Bool {
        gammelLat == lat && gammelLon == lon && abs(gammelRadius - brukbarRadius) < 1
    }
}
