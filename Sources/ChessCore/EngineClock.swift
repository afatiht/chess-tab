#if !os(WASI)
import Dispatch
#endif

/// Aramanın süresini ölçen, geri gitmeyen saat.
enum EngineClock {
    #if os(WASI)
    private static let origin = ContinuousClock.now
    #endif

    static func nanoseconds() -> UInt64 {
        #if os(WASI)
        let passed = origin.duration(to: .now).components
        return UInt64(passed.seconds) &* 1_000_000_000 &+ UInt64(passed.attoseconds / 1_000_000_000)
        #else
        return DispatchTime.now().uptimeNanoseconds
        #endif
    }
}

#if os(WASI)
/// WebAssembly'de tek iş parçacığı vardır; kilit boştur.
final class NSLock: @unchecked Sendable {
    func lock() {}
    func unlock() {}
}
#endif
