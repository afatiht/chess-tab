import Observation

/// Kapanışı hemen çalıştırır; içinde okunan gözlemlenebilir değerler değiştikçe yineler.
@MainActor final class ObservationLoop {
    private let apply: @MainActor () -> Void

    init(_ apply: @escaping @MainActor () -> Void) {
        self.apply = apply
        run()
    }

    private func run() {
        withObservationTracking {
            apply()
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.run() }
        }
    }
}
