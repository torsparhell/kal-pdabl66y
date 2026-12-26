// swift-tools-version: 6.2
// Testene av den delte koden og regnereglene i appene. Kjøres med tester/kjor.sh – se toppen av den.
// Hver app er en egen modul (<Navn>Kjerne) med den ekte koden fra appens mapper (lenker i Kilder/). Hele mapper er lenket
// der det går, så nye filer kommer med av seg selv.
import Foundation
import PackageDescription

/// Bare modulene som trengs bygges (miljøvariabelen TESTER_MODULER, satt av kjor.sh). Tomt = alle.
let valgt = Set((ProcessInfo.processInfo.environment["TESTER_MODULER"] ?? "").split(separator: " ").map(String.init))
let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]
let mail: Target.Dependency = .product(name: "SwiftMail", package: "SwiftMail")
var mal: [Target] = [.target(name: "Felles", path: "Kilder/Felles", swiftSettings: v5)]
var medMail = false

@MainActor func modul(_ navn: String, mail trengerMail: Bool = false, uten: [String] = [], valg: [SwiftSetting] = []) {
    guard valgt.isEmpty || valgt.contains(navn) else { return }
    if trengerMail { medMail = true }
    let bilder = ["Mote", "Regnskap", "RegnskapMac", "AlmanakkMac", "BrevMac"].flatMap { ["\($0)/Assets.xcassets", "\($0)/\($0).entitlements"] }
    let finnes = (uten + bilder).filter { FileManager.default.fileExists(atPath: Context.packageDirectory + "/Kilder/\(navn)/" + $0) }
    mal.append(.target(name: navn + "Kjerne", dependencies: ["Felles"] + (trengerMail ? [mail] : []), path: "Kilder/" + navn, exclude: finnes, swiftSettings: v5 + valg))
    mal.append(.testTarget(name: navn + "Tester", dependencies: ["Felles", .target(name: navn + "Kjerne")], path: "Tester/" + navn, swiftSettings: v5))
}

if valgt.isEmpty || valgt.contains("Felles") { mal.append(.testTarget(name: "FellesTester", dependencies: ["Felles"], path: "Tester/Felles", swiftSettings: v5)) }
modul("Kalender", uten: ["AlmanakkMac/AlmanakkMacApp.swift"])
modul("Gjoreliste")
modul("Budsjett")
modul("Mote", uten: ["Mote/MoteApp.swift"])
modul("Regnskap", mail: true, uten: ["Regnskap/RegnskapApp.swift"], valg: [.define("REGNSKAP")])
modul("Brev", mail: true, uten: ["BrevMac/BrevMacApp.swift"])
modul("Jobb")
modul("Hjem")
modul("LokalKI")

let package = Package(
    name: "Tester",
    platforms: [.macOS("26.0")],
    dependencies: medMail ? [.package(url: "https://github.com/Cocoanetics/SwiftMail", revision: "88c45cbd31b347b373f7c87e197be63eb95efbc2")] : [],
    targets: mal
)
