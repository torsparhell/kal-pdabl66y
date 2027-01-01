#if os(iOS)
import Felles
import SwiftUI
import UIKit

// MARK: - Handle på iPhone (skisse godkjent av Tor 31.12.2026)
//
// En del per butikk: det som skal handles, forslag, og det som er krysset av de siste to timene. iPad og Mac har
// lista som før (HandleListe.swift). Alt her er bare visning – endringene går gjennom HandleLager.

struct HandleTelefonDel: Identifiable {
    var id: String
    var navn: String?
    var butikk: String?
    var varer: [HandleVare] = []
    var forslag: [String] = []
    var handlet: [HandleVare] = []
    var tom: Bool { varer.isEmpty && forslag.isEmpty && handlet.isEmpty }
}

extension HandleLager {
    /// Delene i lista, i samme rekkefølge som butikkene. Det uten butikk står øverst.
    var telefonDeler: [HandleTelefonDel] {
        let grense = Date().addingTimeInterval(-2 * 3600)
        let paa = Set(varer.map { $0.tekst.lowercased() })
        var sett = Set<String>()
        let ferdige = handlet.filter { v in
            (Self.dato(v.done_at).map { $0 > grense } ?? false) && !paa.contains(v.tekst.lowercased())
                && sett.insert(v.tekst.lowercased()).inserted
        }
        let forslag = HandleEkstra.felles.kjopsforslag
        var deler = [HandleTelefonDel(id: "uten")]
        deler += butikker.sorted { $0.rekkefolge < $1.rekkefolge }.map { HandleTelefonDel(id: $0.id, navn: $0.navn, butikk: $0.id) }
        let kjente = Set(butikker.map(\.id))
        func plass(_ butikk: String?) -> Int { deler.firstIndex { $0.butikk == butikk && butikk != nil } ?? 0 }
        for s in seksjoner {
            let i = kjente.contains(s.id) ? plass(s.id) : 0
            deler[i].varer = s.varer
        }
        for v in ferdige { deler[plass(v.butikk)].handlet.append(v) }
        for f in forslag { deler[plass(butikkFor(f))].forslag.append(f) }
        return deler.filter { !$0.tom }
    }

    /// Butikken en vare hører til: det han har lært appen, ellers der den sist ble handlet, ellers dagligvare.
    func butikkFor(_ tekst: String) -> String? {
        let n = tekst.lowercased()
        let id = laertButikk(tekst) ?? handlet.first { $0.tekst.lowercased() == n && $0.butikk != nil }?.butikk
        if let id, butikk(id) != nil { return id }
        return butikker.filter(\.dagligvare).min { $0.rekkefolge < $1.rekkefolge }?.id
    }

    /// Han har dratt varer til en annen butikk. Flyttingen huskes til neste gang varen legges inn.
    func dra(_ ids: [String], til butikk: String?) {
        for v in varer where ids.contains(v.id) && v.butikk != butikk {
            velgButikk(v, butikk)
            laer(v.tekst, butikk)
        }
    }
}

/// «Bananer x6» → «Bananer» og «×6», «Kjøttdeig 400 g» → «Kjøttdeig» og «400 g».
enum HandleAntall {
    static func del(_ tekst: String) -> (navn: String, antall: String?) {
        guard let r = tekst.range(of: #"\s+([x×]\s?\d+|\d+\s?[x×]|\d+([.,]\d+)?\s?(g|kg|l|dl|stk|pk))$"#,
                                  options: [.regularExpression, .caseInsensitive]) else { return (tekst, nil) }
        let navn = String(tekst[..<r.lowerBound])
        var antall = String(tekst[r]).trimmingCharacters(in: .whitespaces)
        if antall.lowercased().contains("x") || antall.contains("×") { antall = "×" + antall.filter(\.isNumber) }
        return (navn, antall)
    }
}

/// «Senere» og «Aldri»: tekst eller ikoner, valgt i innstillingene.
struct HandleForslagStil: Identifiable {
    var id: Int
    var senere: String?
    var aldri: String?
    static let nokkel = "handle.forslagsstil"
    static let alle = [
        HandleForslagStil(id: 0, senere: "clock", aldri: "nosign"),
        HandleForslagStil(id: 1, senere: "zzz", aldri: "xmark"),
        HandleForslagStil(id: 2, senere: "forward.end", aldri: "hand.thumbsdown"),
        HandleForslagStil(id: 3, senere: "hourglass", aldri: "trash.slash"),
        HandleForslagStil(id: 4),
    ]
    static func valgt(_ id: Int) -> HandleForslagStil { alle.first { $0.id == id } ?? alle[0] }
}

struct HandleStilValg: View {
    @AppStorage(HandleForslagStil.nokkel) private var valgt = 0

    var body: some View {
        Section("«Senere» og «Aldri» vises som") {
            ForEach(HandleForslagStil.alle) { s in
                Button { valgt = s.id } label: {
                    HStack(spacing: 18) {
                        if let a = s.senere, let b = s.aldri {
                            Image(systemName: a).frame(width: 28)
                            Image(systemName: b).frame(width: 28)
                        } else {
                            Text("Senere · Aldri")
                        }
                        Spacer()
                        if valgt == s.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                    }
                    .foregroundStyle(Color.primary)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(valgt == s.id ? .isSelected : [])
            }
        }
    }
}

/// Øverst i lista: navnet, «Middager» i butikken, og middagsflisene hjemme.
struct HandleTopp: View {
    let velg: (HandleRett) -> Void
    @ObservedObject private var ekstra = HandleEkstra.felles
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.scenePhase) private var fase
    @State private var iButikken = false
    @State private var apen = false

    var body: some View {
        Section {
            HStack {
                Text("Handle").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                if iButikken, !ekstra.middager.isEmpty {
                    Button { withAnimation(.snappy) { apen.toggle() } } label: {
                                    KnappEtikett(tekst: "Middager", symbol: "fork.knife")
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 0))
            .listRowSeparator(.hidden)
            if !ekstra.middager.isEmpty, !iButikken || apen {
                HandleMiddagFliser(retter: ekstra.middager, velg: velg)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .onAppear { iButikken = ekstra.iButikken() }
        .onChange(of: fase) { _, ny in if ny == .active { iButikken = ekstra.iButikken(); apen = false } }
        .onChange(of: lager.handlet.first?.id) { _, _ in iButikken = ekstra.iButikken() }
    }
}

struct HandleTelefonDelView: View {
    let del: HandleTelefonDel
    let flytt: (HandleVare) -> Void
    @ObservedObject private var lager = HandleLager.felles

    var body: some View {
        Section {
            ForEach(del.varer) { v in
                HandleTelefonRad(vare: v)
                    // Også til butikker som ikke vises fordi de er tomme
                    .contextMenu {
                        if !lager.butikker.isEmpty {
                            Button { flytt(v) } label: { Label("Flytt", systemImage: "arrow.right.square") }
                        }
                    }
                    .draggable(v.id) { Text(HandleLenke.kortnavn(v.tekst)).padding(12) }
                    .listRowBackground(lager.nye.contains(v.id) ? Color.accentColor.opacity(0.16) : nil)
                    .listRowInsets(.vertical, 0)
            }
            .dropDestination(for: String.self) { ids, _ in lager.dra(ids, til: del.butikk) }
            ForEach(del.forslag, id: \.self) { t in
                HandleForslagRad(tekst: t, butikk: del.butikk).listRowInsets(.vertical, 0)
            }
            ForEach(del.handlet) { v in
                HandleFerdigRad(vare: v).listRowInsets(.vertical, 0)
            }
        } header: {
            if let navn = del.navn {
                Text(navn)
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                    .textCase(nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .dropDestination(for: String.self) { ids, _ in lager.dra(ids, til: del.butikk); return true }
            }
        }
    }
}

struct HandleTelefonRad: View {
    let vare: HandleVare
    @ObservedObject private var lager = HandleLager.felles
    @ObservedObject private var ekstra = HandleEkstra.felles
    @ObservedObject private var lenker = HandleLenker.felles
    @Environment(\.accessibilityReduceMotion) private var rolig
    @Environment(\.openURL) private var aapne

    var body: some View {
        HStack(spacing: 10) {
            Button { ekstra.kryss(vare, rolig: rolig) } label: {
                HandleHake(paa: ekstra.krysses.contains(vare.id)).frame(minWidth: 32, minHeight: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Kryss av \(HandleLenke.kortnavn(vare.tekst))")
            navn.frame(maxWidth: .infinity, alignment: .leading)
            if let av = vare.laget_av, !av.isEmpty, av != lager.hvem {
                Text(av.prefix(1))
                    .font(.caption.weight(.semibold))
                    .frame(minWidth: 22, minHeight: 22)
                    .background(Color(.systemFill), in: .circle)
                    .accessibilityLabel("Lagt inn av \(av)")
            }
            Button { lager.slett(vare) } label: { Image(systemName: "trash").frame(minWidth: 28, minHeight: 40) }
                .buttonStyle(.borderless)
                .foregroundStyle(.tertiary)
                .accessibilityLabel("Slett \(HandleLenke.kortnavn(vare.tekst))")
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { lager.slett(vare) } label: { Label("Slett", systemImage: "trash") }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: ekstra.krysses.contains(vare.id)) { _, ny in ny }
    }

    @ViewBuilder private var navn: some View {
        if let lenke = HandleLenke(vare.tekst), let url = lenke.adresser.first {
            Button { aapne(url) } label: {
                HStack(spacing: 5) {
                    Text(lenke.navn).multilineTextAlignment(.leading)
                    Image(systemName: "arrow.up.right.square").font(.footnote)
                }
                .foregroundStyle(Color(uiColor: .link))
                .frame(minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .task(id: vare.tekst) { if lenke.egenTekst.isEmpty { await lenker.hent(url) } }
        } else {
            let d = HandleAntall.del(vare.tekst)
            HStack(spacing: 8) {
                Text(d.navn)
                if let a = d.antall { Text(a).foregroundStyle(.secondary).fixedSize() }
            }
        }
    }
}

/// Et forslag: ringen betyr «enig, og kjøpt». Sveip mot høyre er «Senere», mot venstre «Aldri».
struct HandleForslagRad: View {
    let tekst: String
    let butikk: String?
    @ObservedObject private var lager = HandleLager.felles
    @ObservedObject private var ekstra = HandleEkstra.felles
    @AppStorage(HandleForslagStil.nokkel) private var stilNr = 0

    var body: some View {
        let stil = HandleForslagStil.valgt(stilNr)
        return HStack(spacing: 10) {
            Button { lager.leggTilHandlet(tekst, butikk: butikk) } label: {
                Image(systemName: "circle.dashed").font(.title2).foregroundStyle(.tint)
                    .frame(minWidth: 32, minHeight: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Kjøpt \(tekst)")
            Text(tekst)
            Image(systemName: "sparkles").font(.footnote).foregroundStyle(.tint).accessibilityLabel("Foreslått av Claude")
            Spacer(minLength: 0)
            knapp("Senere", stil.senere) { ekstra.avvis(tekst, aldri: false) }
            knapp("Aldri", stil.aldri) { ekstra.avvis(tekst, aldri: true) }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { ekstra.avvis(tekst, aldri: false) } label: { Label("Senere", systemImage: stil.senere ?? "clock") }.tint(.gray)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button { ekstra.avvis(tekst, aldri: true) } label: { Label("Aldri", systemImage: stil.aldri ?? "nosign") }.tint(.indigo)
        }
    }

    private func knapp(_ navn: String, _ symbol: String?, _ gjor: @escaping () -> Void) -> some View {
        Button(action: gjor) {
            if let symbol { Image(systemName: symbol).frame(minWidth: 24) } else { Text(navn).font(.subheadline).fixedSize() }
        }
        .buttonStyle(.bordered)
        .tint(.secondary)
        .accessibilityLabel("\(navn): \(tekst)")
    }
}

/// Krysset av de siste to timene: nederst i sin egen butikk. Et trykk tar den tilbake.
struct HandleFerdigRad: View {
    let vare: HandleVare
    @ObservedObject private var lager = HandleLager.felles

    var body: some View {
        Button { lager.taTilbake(vare) } label: {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill").font(.title2).frame(minWidth: 32)
                Text(HandleLenke.kortnavn(vare.tekst)).strikethrough()
                Spacer()
            }
            .foregroundStyle(.secondary)
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Legg \(HandleLenke.kortnavn(vare.tekst)) på lista igjen")
    }
}
#endif
