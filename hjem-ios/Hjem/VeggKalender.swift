import SwiftUI

/// Kalenderen på veggen: hentet rett fra Google med samme kode som Almanakk (felles/Kalender).
/// Hjem ber bare om lesetilgang – veggen endrer aldri noe.
@MainActor
final class VeggKalender: ObservableObject {
    static let shared = VeggKalender()

    let kontoer: AccountStore
    let lager: CalendarStore
    @Published var feil: String?

    private init() {
        GoogleAuth.oppsett = GoogleOppsett(
            scopes: "https://www.googleapis.com/auth/calendar.readonly openid email",
            utgattTekst: "Google-innloggingen har gått ut. Trykk «Logg inn med Google».",
            refreshToken: { Keychain.password(for: $0) })
        let a = AccountStore()
        kontoer = a
        lager = CalendarStore(accounts: a, settings: SettingsStore())
    }

    func hent() async {
        guard !kontoer.accounts.isEmpty else { return }
        await lager.reload(around: Date())
        objectWillChange.send()
    }

    func loggInn() async {
        do {
            let r = try await GoogleAuth.signIn(hint: nil)
            var konto = kontoer.accounts.first { $0.email.lowercased() == r.email.lowercased() }
                ?? Account(displayName: "", label: r.email, email: r.email)
            konto.kind = .gmail
            guard Keychain.setPassword(r.refreshToken, for: konto.id) else {
                feil = "Innloggingen kunne ikke lagres. Prøv igjen."
                return
            }
            await GoogleAuth.shared.remember(r, for: konto.id)
            kontoer.upsert(konto)
            feil = nil
            await hent()
        } catch GoogleAuthError.cancelled {
        } catch {
            feil = ErrorText.describe(error)
            Feillogg.logg("vegg.google", feil ?? "")
        }
    }

    /// Bare Tors egne kalendere (ikke de andre har delt med ham)
    func hendelser(_ dag: Date) -> [CalEvent] {
        lager.events(on: dag)
            .filter { lager.calendar($0.calendarKey)?.eier == true && ($0.allDay || $0.end > Date()) }
            .sorted { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }
    }
}

struct VeggKalenderInnhold: View {
    @ObservedObject private var vegg = VeggKalender.shared
    @ObservedObject private var lager = VeggKalender.shared.lager

    var body: some View {
        if vegg.kontoer.accounts.isEmpty {
            Button { Task { await vegg.loggInn() } } label: { KnappEtikett(tekst: "Logg inn med Google", symbol: "person.crop.circle") }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        } else {
            let morgen = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
            dag("I dag", Date())
            dag("I morgen", morgen)
            if !lager.needsAccess.isEmpty || lager.error != nil {
                Button { Task { await vegg.loggInn() } } label: { KnappEtikett(tekst: "Logg inn på nytt", symbol: "arrow.clockwise") }
                    .buttonStyle(.bordered)
            }
        }
        if let f = vegg.feil ?? lager.error {
            Text(f).font(.callout).foregroundStyle(.orange)
        }
    }

    @ViewBuilder private func dag(_ navn: String, _ dato: Date) -> some View {
        let h = vegg.hendelser(dato)
        Text(navn).font(.title3.weight(.bold))
        if h.isEmpty {
            Text("Ingenting").font(.title3).foregroundStyle(.secondary)
        }
        ForEach(h.prefix(4)) { e in
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(lager.calendar(e.calendarKey)?.color ?? .red)
                    .frame(width: 5)
                VStack(alignment: .leading, spacing: 0) {
                    Text(e.title).font(.title2.weight(.medium))
                    if !e.allDay {
                        Text(e.start.formatted(date: .omitted, time: .shortened) + "–" + e.end.formatted(date: .omitted, time: .shortened))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        if h.count > 4 {
            Text("og \(h.count - 4) til").font(.callout).foregroundStyle(.secondary)
        }
    }
}
