import SwiftUI

// MARK: - Grunnlag i fakturautkastet (Tor 15.12.2026, skissene «Grunnlag» og «Prisen underveis» godkjent)
// For utkast som videreselger varer (profilproduktene): hvor mange kunden bestilte (skjemasvaret), hva varen kostet
// (leverandørfakturaene ÷ antall kjøpt) og prisene som ble oppgitt underveis. Data: rpc regnskap_grunnlag
// (regnskap-ios/supabase/sql/grunnlag.sql). «Prisen underveis» vises bare når det finnes en tidligere pris – ellers
// forsvinner feltet (Tor 15.12.2026).

/// Én vare i grunnlaget for kunden, slik regnskap_grunnlag gir den
struct GrunnlagVare: Identifiable {
    let j: J
    var id: String { j["id"].s ?? "" }
    var navn: String { j["navn"].s ?? j["linjetekst"].s ?? "" }
    var linjetekst: String { j["linjetekst"].s ?? "" }
    var bestilt: Double? { j["bestilt"]["antall"].d }
    var perStk: Double? { j["per_stk"].d }
    var kjop: [J] { j["kjop"].a }
    var oppgitt: [J] { j["oppgitt"].a.filter { $0["pris"].d != nil } }
    var merknad: String? { j["merknad"].s.flatMap { $0.isEmpty ? nil : $0 } }
    var varsel: Bool { j["merknad_varsel"].b }

    /// Antallet på linja er det kunden bestilte
    func antallStemmer(_ antall: Double?) -> Bool {
        guard let a = antall, let b = bestilt else { return false }
        return abs(a - b) < 0.001
    }
    /// Prisen på linja er fakturaene ÷ antall kjøpt (på øret)
    func prisStemmer(_ pris: Double?) -> Bool {
        guard let p = pris, let u = perStk else { return false }
        return abs(p - u) < 0.005
    }

    static func last(kundeId: Int) async -> [GrunnlagVare] {
        guard let d = try? await API.rpc("regnskap_grunnlag", ["p_kunde_id": kundeId]) else { return [] }
        return J(try? JSONSerialization.jsonObject(with: d)).a.map(GrunnlagVare.init)
    }

    /// Varen som hører til en fakturalinje (samme tekst som i utkastet)
    static func til(_ tekst: String, i varer: [GrunnlagVare]) -> GrunnlagVare? {
        let t = tekst.trimmingCharacters(in: .whitespaces).lowercased()
        return varer.first { $0.linjetekst.lowercased() == t }
    }
}

/// Delen «Grunnlag» nederst i fakturautkastet. Vises bare når utkastet har varer med grunnlag.
struct GrunnlagSeksjon: View {
    let kundeNavn: String
    let linjer: [LinjeUtkast]
    let varer: [GrunnlagVare]

    private var treff: [(LinjeUtkast, GrunnlagVare)] {
        linjer.compactMap { l in GrunnlagVare.til(l.tekst, i: varer).map { (l, $0) } }
    }

    var body: some View {
        let t = treff
        if !t.isEmpty {
            let antallOk = t.filter { $0.1.antallStemmer(tolkBelop($0.0.antall)) }.count
            let prisOk = t.filter { $0.1.prisStemmer(tolkBelop($0.0.pris)) }.count
            let skjemaDato = t.compactMap { $0.1.j["bestilt"]["dato"].s }.first
            Section {
                statusRad(ok: antallOk == t.count, tittel: "Antall",
                          tekst: antallOk == t.count
                            ? "Som i skjemaet" + (skjemaDato.map { " \(tallDato($0))" } ?? "")
                            : "\(antallOk) av \(t.count) som i skjemaet")
                statusRad(ok: prisOk == t.count, tittel: "Priser",
                          tekst: "Faktura ÷ stk, \(prisOk) av \(t.count)")
                // Fakturalinjas egen id, så raden ikke hopper når Tor legger til eller sletter linjer (gjennomgang 21.12.2026)
                ForEach(Array(t.enumerated()), id: \.element.0.id) { i, par in
                    NavigationLink {
                        GrunnlagLinjeSide(kundeNavn: kundeNavn, nr: i + 1, av: t.count, linje: par.0, vare: par.1)
                    } label: {
                        linjeRad(par.0, par.1)
                    }
                }
            } header: {
                Text("Grunnlag")
            } footer: {
                Text("Trykk på en linje for utregningen og kildene.")
            }
        }
    }

    private func statusRad(ok: Bool, tittel: String, tekst: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: ok ? "checkmark.circle" : "exclamationmark.circle")
                .foregroundStyle(ok ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(tittel)
                Text(tekst).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    /// «Krus» · «20 × 86,44» · «oppgitt 86,00 → 86,44» når det finnes en tidligere pris
    private func linjeRad(_ l: LinjeUtkast, _ v: GrunnlagVare) -> some View {
        let ok = v.antallStemmer(tolkBelop(l.antall)) && v.prisStemmer(tolkBelop(l.pris))
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle" : "exclamationmark.circle")
                .foregroundStyle(ok ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(v.navn)
                Text("\(l.antall) × \(l.pris)").font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                if let forrige = v.oppgitt.last?["pris"].d, let n = v.perStk {
                    Text("oppgitt \(belopTekst(forrige)) → \(belopTekst(n))")
                        .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Spacer(minLength: 8)
            Text(kr(l.sum)).monospacedDigit().fixedSize()
        }
    }
}

/// Linjesiden: hvor antallet kommer fra, prisen underveis, kjøpene og utregningen – samme oppsett som
/// «Hvorfor <forening>» på kjøpssiden.
struct GrunnlagLinjeSide: View {
    let kundeNavn: String
    let nr: Int
    let av: Int
    let linje: LinjeUtkast
    let vare: GrunnlagVare

    private var antall: Double? { tolkBelop(linje.antall) }
    private var pris: Double? { tolkBelop(linje.pris) }
    private var kunde: String { Fakturautkastene.kortNavn(kundeNavn) }

    var body: some View {
        Form {
            Section {
                Text("\(kunde) · \(nr) av \(av)").font(.footnote).foregroundStyle(.secondary)
            }
            bestiltSeksjon
            if !vare.oppgitt.isEmpty || vare.merknad != nil { prisSeksjon }
            kjoptSeksjon
            utregningSeksjon
        }
        .navigationTitle("\(vare.navn) til \(kunde)")
        .tittelInline()
    }

    // MARK: Bestilt
    @ViewBuilder private var bestiltSeksjon: some View {
        let b = vare.j["bestilt"]
        Section("Bestilt av \(kunde)") {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "list.bullet.clipboard").foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text([b["kilde"].s ?? "Skjemasvar", b["dato"].s.map { tallDato($0) }].compactMap { $0 }.joined(separator: " "))
                    if let n = b["navn"].s { Text(n).font(.footnote).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 8)
                Text(vare.bestilt.map { "\(tallTekst($0)) stk" } ?? "–").monospacedDigit().fixedSize()
            }
            if let id = b["ark_id"].s, let url = URL(string: "https:/" + "/docs.google.com/spreadsheets/d/\(id)") {
                Link(destination: url) { Label("Åpne svarene", systemImage: "tablecells") }
            }
        }
    }

    // MARK: Prisen underveis – bare når det finnes noe å sammenligne med
    @ViewBuilder private var prisSeksjon: some View {
        Section("Prisen underveis") {
            ForEach(Array(vare.oppgitt.enumerated()), id: \.offset) { _, o in
                kildeRad(tittel: [o["kilde"].s ?? "Oppgitt", o["kilde"].s == "Oppgitt" ? o["dato"].s.map { tallDato($0) } : nil]
                            .compactMap { $0 }.joined(separator: " "),
                         under: o["trad"].s != nil ? "E-post" : nil,
                         trad: o["trad"].s,
                         belop: belopTekst(o["pris"].d), gammel: true)
            }
            HStack(spacing: 10) {
                Image(systemName: "circle.fill").font(.caption2).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fakturert").fontWeight(.semibold)
                    Text(vare.kjop.isEmpty ? "Ingen faktura ennå" : fakturaerTekst).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(vare.perStk.map(belopTekst) ?? "–").fontWeight(.semibold).monospacedDigit().fixedSize()
            }
            if let m = vare.merknad {
                Label(m, systemImage: vare.varsel ? "exclamationmark.circle" : "info.circle")
                    .font(.footnote).foregroundStyle(vare.varsel ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var fakturaerTekst: String {
        let lev = Set(vare.kjop.compactMap { $0["leverandor"].s })
        let n = vare.kjop.count
        return (n == 1 ? "Faktura " : "\(n) fakturaer ") + lev.sorted().joined(separator: ", ")
    }

    @ViewBuilder private func kildeRad(tittel: String, under: String?, trad: String?, belop: String, gammel: Bool) -> some View {
        let innhold = HStack(spacing: 10) {
            Image(systemName: "circle").font(.caption2).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(tittel).foregroundStyle(gammel ? .secondary : .primary)
                if let under { Text(under).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            Text(belop).foregroundStyle(.secondary).monospacedDigit().fixedSize()
        }
        if let t = trad, let url = UtleggDetaljView.gmailLenke(trad: t) {
            Link(destination: url) { innhold }.buttonStyle(.plain)
        } else {
            innhold
        }
    }

    // MARK: Kjøpt inn
    @ViewBuilder private var kjoptSeksjon: some View {
        Section("Kjøpt inn") {
            if vare.kjop.isEmpty {
                Label("Ingen faktura i Fiken for \(vare.navn.lowercased())", systemImage: "exclamationmark.circle")
                    .foregroundStyle(.orange)
            }
            ForEach(Array(vare.kjop.enumerated()), id: \.offset) { _, k in
                let navn = bilagNavn(k)
                if let fil = k["fil"].s {
                    NavigationLink { FikenBilagVisning(sti: fil, navn: navn) } label: { kjopRad(k) }
                } else {
                    kjopRad(k)
                }
            }
            if let a = vare.j["avtale"].v as? [String: Any], let trad = a["trad"] as? String,
               let url = UtleggDetaljView.gmailLenke(trad: trad) {
                Link(destination: url) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "envelope").foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(a["tekst"] as? String ?? "Avtalt") \(tallDato(a["dato"] as? String))").foregroundStyle(.primary)
                            Text("E-post").font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text("\(tallTekst(vare.j["antall_kjopt"].d)) stk").foregroundStyle(.primary).monospacedDigit().fixedSize()
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func kjopRad(_ k: J) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "doc.text").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(k["leverandor"].s ?? "Leverandør") \(tallDato(k["dato"].s))")
                Text(["faktura", k["nummer"].s, k["linje"].s.map { "linja «\($0)»" }].compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(kr(k["belop"].d)).monospacedDigit().fixedSize()
        }
    }

    /// Logisk navn på bilaget: «Faktura LO Media 47158», aldri filnavnet
    private func bilagNavn(_ k: J) -> String {
        let lev = (k["leverandor"].s ?? "").replacingOccurrences(of: "Stiftelsen ", with: "")
        return ["Faktura", lev, k["nummer"].s].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    // MARK: Utregning
    @ViewBuilder private var utregningSeksjon: some View {
        Section("Utregning") {
            if let u = vare.perStk {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Per stk")
                        Text("\(belopTekst(vare.j["sum_kjop"].d)) ÷ \(tallTekst(vare.j["antall_kjopt"].d))")
                            .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                    }
                    Spacer(minLength: 8)
                    Text(belopTekst(u)).monospacedDigit().fixedSize()
                }
            }
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Linja").fontWeight(.semibold)
                    Text("\(linje.antall) × \(linje.pris)").font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer(minLength: 8)
                Text(kr(linje.sum)).fontWeight(.semibold).monospacedDigit().fixedSize()
            }
            sjekk(ok: vare.antallStemmer(antall),
                  ja: "Antallet er det \(kunde) bestilte",
                  nei: "Skjemaet sier \(vare.bestilt.map { tallTekst($0) } ?? "–") stk, linja har \(linje.antall)")
            if let u = vare.perStk {
                sjekk(ok: vare.prisStemmer(pris),
                      ja: "Prisen er fakturaene ÷ antall kjøpt",
                      nei: "Utregningen gir \(belopTekst(u)), linja har \(linje.pris)")
            }
            if let s = vare.j["antall_skjema"].d, let k = vare.j["antall_kjopt"].d {
                Label(abs(s - k) < 0.001 ? "\(tallTekst(k)) kjøpt = \(tallTekst(s)) i skjemaet"
                                         : "\(tallTekst(k)) kjøpt · \(tallTekst(s)) i skjemaet",
                      systemImage: "info.circle")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func sjekk(ok: Bool, ja: String, nei: String) -> some View {
        Label(ok ? ja : nei, systemImage: ok ? "checkmark.circle" : "exclamationmark.circle")
            .font(.footnote).foregroundStyle(ok ? AnyShapeStyle(.green) : AnyShapeStyle(.orange))
            .fixedSize(horizontal: false, vertical: true)
    }
}
