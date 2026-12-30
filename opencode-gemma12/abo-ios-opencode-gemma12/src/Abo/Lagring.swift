import Foundation

struct Lagring {
    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func skriv(abos: [Abo]) -> String {
        return abos.map { abo in
            let escapedNavn = abo.navn
                .replacingOccurrences(of: ";", with: "\\;")
                .replacingOccurrences(of: "\n", with: "\\n")
            let stoppDatoStr = abo.stoppdato != nil ? dateFormatter.string(from: abo.stoppdato!) : "nil"
            return "\(abo.id);\(escapedNavn);\(abo.pris);\(abo.hverMaaned);\(abo.delesMed);\(dateFormatter.string(from: abo.startdato));\(stoppDatoStr)"
        }.joined(separator: "\n")
    }

    static func les(tekst: String) -> [Abo] {
        var abos = [Abo]()
        let lines = tekst.components(separatedBy: .newlines)
        
        for line in lines {
            if line.isEmpty { continue }
            
            let parts = split(line: line)
            
            if parts.count == 4 {
                // Legacy format
                if let pris = Double(parts[2].replacingOccurrences(of: ",", with: ".")),
                   let startDato = dateFormatter.date(from: parts[3]) {
                    abos.append(Abo(id: parts[0], navn: parts[1], pris: pris, hverMaaned: 1, delesMed: 1, startdato: startDato, stoppdato: nil))
                    continue
                }
            }
            
            if parts.count >= 7 {
                let id = parts[0]
                var navn = parts[1]
                // Unescape navn
                navn = navn.replacingOccurrences(of: "\\;", with: ";")
                navn = navn.replacingOccurrences(of: "\\n", with: "\n")
                
                if let pris = Double(parts[2].replacingOccurrences(of: ",", with: ".")),
                   let hverMaaned = Int(parts[3]),
                   let delesMed = Int(parts[4]),
                   let startDato = dateFormatter.date(from: parts[5]) {
                    
                    let stoppDatoStr = parts[6]
                    let stoppDato = stoppDatoStr == "nil" ? nil : dateFormatter.date(from: stoppDatoStr)
                    
                    abos.append(Abo(id: id, navn: navn, pris: pris, hverMaaned: hverMaaned, delesMed: delesMed, startdato: startDato, stoppdato: stoppDato))
                }
            }
        }
        return abos
    }

    private static func split(line: String) -> [String] {
        var parts = [String]()
        var currentPart = ""
        var isEscaped = false
        for char in line {
            if isEscaped {
                currentPart.append(char)
                isEscaped = false
            } else if char == "\\" {
                currentPart.append(char)
                isEscaped = true
            } else if char == ";" {
                parts.append(currentPart)
                currentPart = ""
            } else {
                currentPart.append(char)
            }
        }
        parts.append(currentPart)
        return parts
    }
}
