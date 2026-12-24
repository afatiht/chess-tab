import AppKit
import ChessPlay
import CryptoKit
import Foundation
import Observation

/// GitHub Releases üzerinden güncelleme: denetler, kullanıcı isterse indirir, doğrular, yerine koyar ve yeniden başlatır.
@MainActor @Observable final class Updater {
    enum State: Equatable {
        case idle, checking, upToDate
        case available(UpdateRelease)
        case downloading(Double)
        case installing
        case failed(String)
    }

    private(set) var state: State = .idle
    /// Bulunan sürüm; indirme ve kurulum hatasında da korunur.
    private(set) var release: UpdateRelease?
    private(set) var isBannerHidden = false
    /// Son açılıştaki güncelleme geri alındıysa kullanıcıya bir kez söylenecek söz
    private(set) var notice: String?
    /// "Yeniden dene" önce sürüm bilgisini tazeliyor; şerit bu sırada yerinde kalır.
    private(set) var isRefreshing = false
    /// Günde bir kez kendiliğinden denetle
    var autoCheck: Bool {
        didSet {
            defaults.set(autoCheck, forKey: Keys.autoCheck)
            if autoCheck && !oldValue && hasStarted { start() }
        }
    }

    /// Paket dışında (swift run) nil; o zaman güncelleme kapalıdır.
    let currentVersion: AppVersion?
    var isEnabled: Bool { currentVersion != nil }

    /// Yeniden başlatmadan hemen önce çağrılır (oyunu kaydetmek için).
    @ObservationIgnored var willRelaunch: (() -> Void)?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let bundleURL: URL
    @ObservationIgnored private let bundleID: String
    @ObservationIgnored private var schedule: Task<Void, Never>?
    @ObservationIgnored private var installation: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false
    /// İndirilen dosya bilinen özete uymadı; sürüm sonradan değişmiş olabilir.
    @ObservationIgnored private var isReleaseStale = false
    @ObservationIgnored private var hasConfirmed = false

    private enum Keys {
        static let autoCheck = "updateAutoCheck"
        static let lastCheck = "updateLastCheck"
        static let skipped = "updateSkippedVersion"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let bundle = Bundle.main
        bundleURL = bundle.bundleURL.resolvingSymlinksInPath()
        bundleID = bundle.bundleIdentifier ?? ""
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        currentVersion = bundleURL.pathExtension == "app" && !bundleID.isEmpty ? version.flatMap { AppVersion($0) } : nil
        autoCheck = defaults.object(forKey: Keys.autoCheck) == nil ? true : defaults.bool(forKey: Keys.autoCheck)
    }

    // MARK: Denetim

    /// Açılışta bir kez çağrılır. İlk denetim birkaç saniye sonra, sonra günde en çok bir kez.
    func start() {
        guard isEnabled else { return }
        if !hasStarted { greetAfterUpdate() }
        hasStarted = true
        schedule?.cancel()
        schedule = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            while !Task.isCancelled {
                guard let self, self.autoCheck else { return }
                if UpdateCore.isCheckDue(last: self.defaults.object(forKey: Keys.lastCheck) as? Date, now: Date()) {
                    await self.check(manually: false)
                }
                try? await Task.sleep(nanoseconds: 3_600_000_000_000)
            }
        }
    }

    func checkNow() {
        Task { await check(manually: true) }
    }

    private var isBusy: Bool {
        switch state {
        case .checking, .downloading, .installing: return true
        default: return false
        }
    }

    private func check(manually: Bool) async {
        guard let currentVersion, !isBusy else { return }
        let previous = state
        state = .checking
        do {
            let (status, data) = try await UpdateNetwork.latestRelease()
            let found = try UpdateCore.newerRelease(status: status, data: data, than: currentVersion)
            // Yalnız işe yarar yanıt günlük denetimden sayılır; dosyası daha yüklenmemiş sürüme bir saat sonra yeniden bakılır.
            defaults.set(Date(), forKey: Keys.lastCheck)
            release = found
            isReleaseStale = false
            guard let found else { state = .upToDate; return }
            state = .available(found)
            isBannerHidden = !manually && defaults.string(forKey: Keys.skipped) == found.version.description
        } catch {
            state = manually ? .failed(Self.message(for: error)) : previous
            if manually, !isRefreshing { release = nil }
        }
    }

    // MARK: Kullanıcı kararları

    /// Şeridi bir sonraki denetime kadar gizler.
    func later() {
        notice = nil
        isBannerHidden = true
        restoreAvailable()
    }

    func skipVersion() {
        guard let release, !isBusy else { return }
        defaults.set(release.version.description, forKey: Keys.skipped)
        later()
    }

    /// Dosya doğrulanamadıysa aynı bilgiyle denemek hep aynı sonucu verir: önce sürüm bilgisi tazelenir.
    func retry() {
        guard isReleaseStale else { install(); return }
        guard !isBusy else { return }
        isRefreshing = true
        Task {
            await check(manually: true)
            isRefreshing = false
            if case .available = state { install() }
        }
    }

    func cancelDownload() {
        guard case .downloading = state else { return }
        installation?.cancel()
    }

    private func restoreAvailable() {
        if case .failed = state { state = release.map { .available($0) } ?? .idle }
    }

    // MARK: Kurulum

    func install() {
        guard let release, let currentVersion, !isBusy else { return }
        isBannerHidden = false
        if let problem = UpdateInstaller.locationProblem(for: bundleURL) {
            state = .failed(problem)
            return
        }
        state = .downloading(0)
        let installer = UpdateInstaller(release: release, currentVersion: currentVersion, bundleURL: bundleURL, bundleID: bundleID)
        installation = Task { [weak self] in
            do {
                try await installer.run(progress: { [weak self] value in
                    Task { @MainActor [weak self] in self?.report(value) }
                }, willInstall: { @MainActor [weak self] in
                    self?.state = .installing
                })
                self?.relaunch(to: release.version)
            } catch {
                self?.installationFailed(error)
            }
        }
    }

    private func report(_ value: Double) {
        if case .downloading(let old) = state, value > old { state = .downloading(min(1, value)) }
    }

    private func installationFailed(_ error: Error) {
        let cancelled = error is CancellationError || (error as? URLError)?.code == .cancelled
        isReleaseStale = (error as? UpdateError)?.isMismatch == true
        if cancelled, let release { state = .available(release) } else { state = .failed(Self.message(for: error)) }
    }

    private func relaunch(to version: AppVersion) {
        willRelaunch?()
        do {
            defaults.removeObject(forKey: UpdateCore.confirmedKey)
            try UpdateInstaller.openAfterExit(bundleURL, bundleID: bundleID, version: version)
        } catch {
            state = .failed("Yeni sürüm kuruldu ama uygulama yeniden başlatılamadı. ChessTab’ı kapatıp aç.")
            return
        }
        NSApplication.shared.terminate(nil)
    }

    // MARK: Güncelleme sonrası

    /// Önceki güncelleme geri alındıysa söyler; bu sürüm birkaç saniye çalışınca onay verir.
    private func greetAfterUpdate() {
        if let version = defaults.string(forKey: UpdateCore.rolledBackKey) {
            defaults.removeObject(forKey: UpdateCore.rolledBackKey)
            // Aynı sürüm her gün yeniden önerilmesin; ayarlardan yine kurulabilir.
            defaults.set(version, forKey: Keys.skipped)
            notice = "Sürüm \(version) bu Mac’te açılamadı; önceki sürüme dönüldü. Oyunun yerinde duruyor."
        }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            self?.confirmLaunch()
            // Yedeği normalde yeniden başlatma yardımcısı siler; o kapandıysa iş buraya kalır.
            try? await Task.sleep(for: .seconds(60))
            guard let self, !self.isBusy else { return }
            UpdateInstaller.removeBackup(of: self.bundleURL)
        }
    }

    /// Yeniden başlatma yardımcısına bu sürümün çalıştığını bildirir. Kullanıcı uygulamayı hemen kapatırsa da çağrılır.
    func confirmLaunch() {
        guard let currentVersion, !hasConfirmed else { return }
        hasConfirmed = true
        defaults.set(currentVersion.description, forKey: UpdateCore.confirmedKey)
        defaults.synchronize()
    }

    private static func message(for error: Error) -> String {
        if let error = error as? UpdateError { return error.message }
        if let error = error as? URLError {
            switch error.code {
            case .notConnectedToInternet, .dataNotAllowed: return "İnternet bağlantısı yok."
            case .timedOut: return "Bağlantı zaman aşımına uğradı. Yeniden dene."
            default: return "GitHub’a ulaşılamadı. Bağlantını denetleyip yeniden dene."
            }
        }
        return "Güncelleme tamamlanamadı: \(error.localizedDescription)"
    }
}

// MARK: - Ağ

private enum UpdateNetwork {
    /// Çerez, önbellek ve kimlik bilgisi taşımayan oturum
    static func configuration(timeout: TimeInterval) -> URLSessionConfiguration {
        let c = URLSessionConfiguration.ephemeral
        c.httpAdditionalHeaders = ["User-Agent": "ChessTab"]
        c.httpShouldSetCookies = false
        c.urlCredentialStorage = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = timeout
        return c
    }

    static func latestRelease() async throws -> (Int, Data) {
        var request = URLRequest(url: UpdateCore.latestReleaseURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        return try await load(request)
    }

    static func load(_ request: URLRequest) async throws -> (Int, Data) {
        let session = URLSession(configuration: configuration(timeout: 60))
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    }
}

/// İlerlemeli tek dosya indirme. Durum yalnızca oturumun sıralı kuyruğunda değişir.
private final class UpdateDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let size: Int
    private let progress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<Void, Error>?
    private var failure: Error?
    private var reported = 0.0

    init(destination: URL, size: Int, progress: @escaping @Sendable (Double) -> Void) {
        self.destination = destination
        self.size = size
        self.progress = progress
    }

    func run(from url: URL) async throws {
        let session = URLSession(configuration: UpdateNetwork.configuration(timeout: 900), delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: url)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                continuation = c
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > Int64(size) {
            failure = UpdateError("İndirilen dosya beklenenden büyük; kurulmadı.", isMismatch: true)
            downloadTask.cancel()
            return
        }
        let value = Double(totalBytesWritten) / Double(size)
        if value - reported >= 0.01 {
            reported = value
            progress(value)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            failure = UpdateError("Dosya indirilemedi (kod \(status)). Biraz sonra yeniden dene.", isMismatch: status == 404)
            return
        }
        // Geçici dosya bu çağrı bitince silinir
        do { try FileManager.default.moveItem(at: location, to: destination) } catch { failure = error }
    }

    /// GitHub dosya sunucusuna yönlendirir; şifresiz adrese izin verilmez.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url?.scheme?.lowercased() == "https" ? request : nil)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let problem = failure ?? error { continuation?.resume(throwing: problem) } else { continuation?.resume() }
        continuation = nil
    }
}

// MARK: - Doğrulama ve yerine koyma

struct UpdateInstaller: Sendable {
    let release: UpdateRelease
    let currentVersion: AppVersion
    let bundleURL: URL
    let bundleID: String

    /// Uygulama bulunduğu yerde güncellenemiyorsa ne yapılacağını anlatır.
    static func locationProblem(for bundle: URL) -> String? {
        let path = bundle.path
        if path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/") && !FileManager.default.isWritableFile(atPath: path) {
            return "ChessTab geçici bir konumdan çalışıyor. Uygulamadan çık, ChessTab’ı Finder’da Uygulamalar klasörüne taşıyıp oradan aç; sonra yeniden dene."
        }
        let folder = bundle.deletingLastPathComponent().path
        guard FileManager.default.isWritableFile(atPath: folder), FileManager.default.isWritableFile(atPath: path) else {
            return folder == "/Applications"
                ? "Uygulamalar klasörüne yazma iznin yok. Yönetici hesabıyla güncelle ya da yeni sürümü GitHub’dan indir."
                : "ChessTab’ın bulunduğu klasöre yazılamıyor. Uygulamadan çıkıp ChessTab’ı Uygulamalar klasörüne taşı ve yeniden dene."
        }
        return nil
    }

    func run(progress: @escaping @Sendable (Double) -> Void, willInstall: @escaping @MainActor @Sendable () -> Void) async throws {
        let key = try UpdateCore.publicKey()
        let signature = try await downloadSignature()
        // Uygulamayla aynı diskte geçici klasör: yer değiştirme atomik olabilsin
        let folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: bundleURL, create: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let archive = folder.appendingPathComponent(UpdateCore.assetName)
        try await UpdateDownload(destination: archive, size: release.size, progress: progress).run(from: release.downloadURL)
        try Task.checkCancellation()
        await willInstall()
        try await Self.inBackground {
            try verifyArchive(archive, key: key, signature: signature)
            let app = try unpack(archive, in: folder)
            try verify(app)
            try replaceBundle(with: app, staging: folder)
        }
    }

    private func downloadSignature() async throws -> Data? {
        guard let url = release.signatureURL else { return nil }
        let (status, data) = try await UpdateNetwork.load(URLRequest(url: url))
        guard status == 200 else { throw UpdateError.missingSignature }
        return try UpdateCore.signature(from: data)
    }

    /// Özet, dosyanın bozulmadığını; imza, onu anahtarın sahibinin yayımladığını gösterir.
    private func verifyArchive(_ file: URL, key: Data?, signature: Data?) throws {
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard data.count == release.size, digest == release.sha256 else { throw UpdateError.corrupted }
        guard let key else { return }
        guard let signature, try Curve25519.Signing.PublicKey(rawRepresentation: key).isValidSignature(signature, for: data) else {
            throw UpdateError.badSignature
        }
    }

    private func unpack(_ archive: URL, in folder: URL) throws -> URL {
        let output = folder.appendingPathComponent("acilan", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        guard try Self.runTool("/usr/bin/ditto", ["-x", "-k", archive.path, output.path]) else {
            throw UpdateError("İndirilen arşiv açılamadı; kurulmadı.")
        }
        let apps = try FileManager.default.contentsOfDirectory(at: output, includingPropertiesForKeys: [.isSymbolicLinkKey])
            .filter { $0.pathExtension == "app" }
        guard apps.count == 1, try apps[0].resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else {
            throw UpdateError("Arşivde ChessTab uygulaması bulunamadı; kurulmadı.")
        }
        return apps[0]
    }

    private func verify(_ app: URL) throws {
        let plist = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        let info = try PropertyListSerialization.propertyList(from: plist, options: [], format: nil) as? [String: Any] ?? [:]
        let os = ProcessInfo.processInfo.operatingSystemVersion
        guard let system = AppVersion("\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)") else { throw UpdateError.unreadable }
        try UpdateCore.validate(info: info, bundleID: bundleID, release: release.version, current: currentVersion, system: system)
        #if arch(arm64)
        let architecture = NSBundleExecutableArchitectureARM64
        #else
        let architecture = NSBundleExecutableArchitectureX86_64
        #endif
        if let supported = Bundle(url: app)?.executableArchitectures, !supported.contains(NSNumber(value: architecture)) {
            throw UpdateError("Yeni sürüm bu Mac’in işlemcisini desteklemiyor; kurulmadı.")
        }
        try Self.verifySignature(app)
    }

    private static func verifySignature(_ app: URL) throws {
        guard try runTool("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]) else {
            throw UpdateError("Yeni sürümün imzası geçersiz; kurulmadı.")
        }
    }

    private static let backupName = ".ChessTab-onceki.app"
    private static func backup(of bundle: URL) -> URL { bundle.deletingLastPathComponent().appendingPathComponent(backupName) }

    static func removeBackup(of bundle: URL) {
        let backup = Self.backup(of: bundle)
        DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: backup) }
    }

    /// Eski sürüm yedekte kalır; yenisi açılıp çalıştığını bildirince silinir (`openAfterExit`).
    private func replaceBundle(with app: URL, staging: URL) throws {
        let files = FileManager.default
        let backup = Self.backup(of: bundleURL)
        // Yarım kalmış eski bir denemeden kalma olabilir; çalışan sürüm yerinde durduğu için gereksizdir
        if files.fileExists(atPath: backup.path) { try files.removeItem(at: backup) }
        do {
            _ = try files.replaceItemAt(bundleURL, withItemAt: app, backupItemName: Self.backupName,
                                        options: [.usingNewMetadataOnly, .withoutDeletingBackupItem])
            try Self.verifySignature(bundleURL)
        } catch {
            try restore(from: backup, after: error, staging: staging)
            throw Self.explained(error)
        }
    }

    /// Eski sürümü geri koyar. Başaramazsa yedeğe dokunmaz ve yerini söyler.
    private func restore(from backup: URL, after error: Error, staging: URL) throws {
        let files = FileManager.default
        var source = backup
        if !files.fileExists(atPath: backup.path) {
            if files.fileExists(atPath: bundleURL.path) { return }
            guard let original = (error as NSError).userInfo["NSFileOriginalItemLocationKey"] as? URL else { return }
            source = original
        }
        // Yarım kalan paket geçici klasöre alınır; geri koyma başarısızsa o da yerine döner
        let broken = staging.appendingPathComponent("bozuk.app")
        do {
            if files.fileExists(atPath: bundleURL.path) { try files.moveItem(at: bundleURL, to: broken) }
            try files.moveItem(at: source, to: bundleURL)
        } catch {
            if !files.fileExists(atPath: bundleURL.path) { try? files.moveItem(at: broken, to: bundleURL) }
            throw UpdateError("Güncelleme yarıda kaldı. Önceki sürüm burada duruyor: \(source.path)")
        }
    }

    private static func explained(_ error: Error) -> Error {
        let e = error as NSError
        guard e.domain == NSCocoaErrorDomain,
              e.code == CocoaError.Code.fileWriteNoPermission.rawValue || e.code == CocoaError.Code.fileReadNoPermission.rawValue
        else { return error }
        return UpdateError("macOS değişikliğe izin vermedi. Sistem Ayarları > Gizlilik ve Güvenlik > Uygulama Yönetimi bölümünde ChessTab’a izin verip yeniden dene.")
    }

    // MARK: Yeniden başlatma

    /// Bu süreç kapanınca uygulamayı açan küçük yardımcı. Yeni sürüm hiç çalışmıyorsa yedekteki eskisini geri koyar.
    /// Yol ve süreç numarası betiğe argüman olarak geçer.
    static func openAfterExit(_ app: URL, bundleID: String, version: AppVersion) throws {
        let name = Bundle.main.executableURL?.lastPathComponent ?? "ChessTab"
        let process = quietProcess("/bin/sh", ["-c", UpdateCore.relaunchScript, "chesstab-yeniden-ac",
                                               String(ProcessInfo.processInfo.processIdentifier), app.path, backup(of: app).path,
                                               name, bundleID, version.description])
        try process.run()
    }

    private static func quietProcess(_ tool: String, _ arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return process
    }

    /// Bitene kadar bekler; ana iş parçacığında çağrılmaz.
    private static func runTool(_ tool: String, _ arguments: [String]) throws -> Bool {
        let process = quietProcess(tool, arguments)
        try process.run()
        process.waitUntilExit()
        return process.terminationReason == .exit && process.terminationStatus == 0
    }

    private static func inBackground(_ work: @escaping @Sendable () throws -> Void) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async { c.resume(with: Result { try work() }) }
        }
    }
}
