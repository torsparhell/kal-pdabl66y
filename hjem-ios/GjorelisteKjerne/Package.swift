// swift-tools-version: 6.2
// Gjøreliste-koden som egen modul i Hjem (Tor 27.12.2026: «Lag B»). Filene er lenker til gjoreliste-ios og felles –
// rettes noe der, følger flisa med. Egen modul, så navn som API og Store ikke kolliderer med Hjem sine.
import PackageDescription

let package = Package(
    name: "GjorelisteKjerne",
    platforms: [.iOS("26.0")],
    products: [.library(name: "GjorelisteKjerne", targets: ["GjorelisteKjerne"])],
    dependencies: [.package(path: "../../felles")],
    targets: [
        .target(name: "GjorelisteKjerne", dependencies: [.product(name: "Felles", package: "felles")],
                swiftSettings: [.define("FLIS")])
    ],
    swiftLanguageModes: [.v5]
)
