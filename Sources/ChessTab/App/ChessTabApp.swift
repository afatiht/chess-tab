import AppKit

@main enum ChessTabApp {
    @MainActor static func main() {
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--snapshot") {
            guard arguments.count > flag + 1 else {
                FileHandle.standardError.write(Data("Kullanım: ChessTab --snapshot <klasör>\n".utf8))
                exit(2)
            }
            exit(Snapshot.run(directory: URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)))
        }

        if arguments.contains("--contrast-check") { exit(Contrast.run()) }
        if arguments.contains("--sync-selftest") { exit(SyncSelfTest.run()) }
        if arguments.contains("--duel-selftest") { exit(DuelSelfTest.run()) }

        guard SingleInstance.claim() else { exit(0) }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

/// Oyunun, masaların ve senkron anahtarının durduğu klasör.
enum DataFolder {
    /// nil: olağan klasör. `swift run` ile çalışan kopya, kurulu uygulamanın kayıtlarına karışmasın diye ayrı klasör kullanır.
    static var current: URL? {
        guard Bundle.main.bundleIdentifier == nil else { return nil }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        return base.appendingPathComponent("ChessTab-gelistirme", isDirectory: true)
    }
}

/// Aynı kullanıcıda tek kopya çalışır; ikincisi ilkinin panelini açtırıp çıkar.
@MainActor enum SingleInstance {
    static var showRequest: Notification.Name? {
        Bundle.main.bundleIdentifier.map { Notification.Name($0 + ".showPanel") }
    }

    static func claim() -> Bool {
        guard let id = Bundle.main.bundleIdentifier, let showRequest else { return true }
        let own = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .map(\.processIdentifier)
            .filter { $0 > 0 && $0 < own }

        // Güncelleme sonrası yeniden başlatmada eski kopya kapanmak üzere olabilir: ona süre tanı.
        for _ in 0..<30 {
            if !others.contains(where: { kill($0, 0) == 0 }) { return true }
            usleep(100_000)
        }
        DistributedNotificationCenter.default()
            .postNotificationName(showRequest, object: nil, userInfo: nil, deliverImmediately: true)
        return false
    }
}
