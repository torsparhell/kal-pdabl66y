import Foundation

/// Venter på en jobb, men aldri lenger enn fristen (feiljakt 25.12.2026). Jobben avbrytes ikke: den går videre i bakgrunnen, og
/// den som venter, går videre med det som finnes. En `withTaskGroup` gjør ikke dette – den venter alltid på alle barna sine,
/// så et tregt nettkall holdt «Ring meg» igjen til iOS stoppet appen.
public enum Frist {
    /// true = jobben ble ferdig i tide
    @MainActor
    @discardableResult
    public static func vent(sekunder: Double, _ jobb: @escaping @MainActor () async -> Void) async -> Bool {
        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            let svar = Svar(c)
            Task { @MainActor in await jobb(); svar.gi(true) }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(sekunder))
                svar.gi(false)
            }
        }
    }

    /// Den første av de to som er ferdig, svarer. Den andre gjør ingenting.
    @MainActor
    private final class Svar {
        private var venter: CheckedContinuation<Bool, Never>?
        init(_ c: CheckedContinuation<Bool, Never>) { venter = c }
        func gi(_ v: Bool) {
            venter?.resume(returning: v)
            venter = nil
        }
    }
}
