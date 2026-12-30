import CHost
@_spi(ExperimentalCustomExecutors) @_spi(ExperimentalScheduling) import _Concurrency

/// Swift görevlerini tarayıcının olay döngüsünde yürütür. Tek iş parçacığı vardır; hepsi ana aktördedir.
final class Loop: MainExecutor, TaskExecutor, SchedulingExecutor, @unchecked Sendable {
    static let shared = Loop()
    private var ready: [UnownedJob] = []
    private var isAwake = false

    private enum Factory: ExecutorFactory {
        static var mainExecutor: any MainExecutor { Loop.shared }
        static var defaultExecutor: any TaskExecutor { Loop.shared }
    }

    /// Herhangi bir görev başlamadan önce bir kez çağrılır.
    static func install() { _createExecutors(factory: Factory.self) }

    func enqueue(_ job: consuming ExecutorJob) {
        ready.append(UnownedJob(job))
        guard !isAwake else { return }
        isAwake = true
        host_wake()
    }

    func enqueue<C: Clock>(_ job: consuming ExecutorJob, after delay: C.Duration, tolerance: C.Duration?, clock: C) {
        let wait = (delay as? Duration ?? .zero).components
        host_timer(unsafeBitCast(UnownedJob(job), to: UnsafeRawPointer.self),
                   max(0, Double(wait.seconds) * 1e3 + Double(wait.attoseconds) / 1e15))
    }

    func enqueue<C: Clock>(_ job: consuming ExecutorJob, at instant: C.Instant, tolerance: C.Duration?, clock: C) {
        enqueue(job, after: clock.now.duration(to: instant), tolerance: tolerance, clock: clock)
    }

    /// Sıradaki işleri bitirir; bu sırada doğanlar da aynı turda yürür.
    func run() {
        while !ready.isEmpty {
            let jobs = ready
            ready = []
            for job in jobs { job.runSynchronously(on: asUnownedSerialExecutor()) }
        }
        isAwake = false
    }

    func fire(_ job: UnsafeRawPointer) {
        ready.append(unsafeBitCast(job, to: UnownedJob.self))
        run()
    }

    func stop() {}
    func checkIsolated() {}
    func isIsolatingCurrentContext() -> Bool? { true }
}
