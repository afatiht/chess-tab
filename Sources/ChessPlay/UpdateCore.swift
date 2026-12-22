import Foundation

/// "v1.2.3" biçimli sürüm. Sondaki sıfırlar önemsizdir (1.2 == 1.2.0); "-beta" gibi ekler ön sürüm sayılır.
public struct AppVersion: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let components: [Int]
    public let isPrerelease: Bool

    public init?(_ text: String) {
        var s = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if let c = s.first, c == "v" || c == "V" { s = s.dropFirst() }
        if let plus = s.firstIndex(of: "+") { s = s[..<plus] }
        var prerelease = false
        if let dash = s.firstIndex(of: "-") {
            guard s.index(after: dash) < s.endIndex else { return nil }
            prerelease = true
            s = s[..<dash]
        }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(parts.count) else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard (1...9).contains(part.count), part.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(part) else { return nil }
            numbers.append(n)
        }
        while numbers.count > 1, numbers.last == 0 { numbers.removeLast() }
        components = numbers
        isPrerelease = prerelease
    }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        for i in 0..<max(a.components.count, b.components.count) {
            let x = i < a.components.count ? a.components[i] : 0, y = i < b.components.count ? b.components[i] : 0
            if x != y { return x < y }
        }
        return a.isPrerelease && !b.isPrerelease
    }

    /// En az üç haneli: "1.1.0"
    public var description: String {
        (components + Array(repeating: 0, count: max(0, 3 - components.count))).map(String.init).joined(separator: ".")
    }
}

/// Kurulabilir bir sürüm; alanları doğrulanmıştır.
public struct UpdateRelease: Equatable, Sendable {
    public let version: AppVersion
    /// Birkaç satırlık özet; not yoksa nil
    public let notes: String?
    public let pageURL: URL
    public let downloadURL: URL
    public let size: Int
    /// 64 haneli, küçük harfli
    public let sha256: String
}

/// `message` kullanıcıya olduğu gibi gösterilir.
public struct UpdateError: Error, Equatable, LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }

    public static let noRelease = UpdateError("Yayımlanmış bir sürüm bulunamadı. Henüz sürüm çıkmamış ya da GitHub deposu gizli olabilir.")
    public static let rateLimited = UpdateError("GitHub şu an çok fazla istek aldığını söylüyor. Biraz sonra yeniden dene.")
    public static let unreadable = UpdateError("GitHub’dan gelen sürüm bilgisi okunamadı.")
    public static let missingAsset = UpdateError("Yeni sürümde indirilebilir ChessTab.zip dosyası yok.")
    public static let untrustedURL = UpdateError("Yeni sürümün indirme adresi GitHub’a ait değil; güvenlik için durduruldu.")
    public static let missingDigest = UpdateError("Yeni sürümün SHA-256 özeti yok; dosya doğrulanamayacağı için kurulmaz.")
}

public enum UpdateCore {
    public static let latestReleaseURL = URL(string: "https://api.github.com/repos/afatiht/chess-tab/releases/latest")!
    public static let releasesPageURL = URL(string: "https://github.com/afatiht/chess-tab/releases")!
    public static let assetName = "ChessTab.zip"
    public static let maximumSize = 200_000_000
    public static let checkInterval: TimeInterval = 24 * 60 * 60

    private struct Payload: Decodable {
        struct Asset: Decodable {
            let name: String
            let browserDownloadURL: String
            let size: Int
            let digest: String?
            enum CodingKeys: String, CodingKey { case name, size, digest, browserDownloadURL = "browser_download_url" }
        }
        let tagName: String
        let body: String?
        let htmlURL: String?
        let draft, prerelease: Bool?
        let assets: [Asset]
        enum CodingKeys: String, CodingKey { case body, draft, prerelease, assets, tagName = "tag_name", htmlURL = "html_url" }
    }

    /// GitHub yanıtını değerlendirir. Kurulu sürümden yenisi yoksa nil; yenisi var ama güvenle kurulamıyorsa hata.
    public static func newerRelease(status: Int, data: Data, than current: AppVersion) throws -> UpdateRelease? {
        switch status {
        case 200: break
        case 404: throw UpdateError.noRelease
        case 403, 429: throw UpdateError.rateLimited
        default: throw UpdateError("GitHub yanıt vermedi (kod \(status)). Biraz sonra yeniden dene.")
        }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              let version = AppVersion(payload.tagName) else { throw UpdateError.unreadable }
        // Taslak ve ön sürümler önerilmez
        guard payload.draft != true, payload.prerelease != true, !version.isPrerelease, version > current else { return nil }
        guard let asset = payload.assets.first(where: { $0.name == assetName }),
              (1...maximumSize).contains(asset.size) else { throw UpdateError.missingAsset }
        guard let url = trustedURL(asset.browserDownloadURL) else { throw UpdateError.untrustedURL }
        guard let sha = sha256(fromDigest: asset.digest) else { throw UpdateError.missingDigest }
        return UpdateRelease(version: version, notes: shortNotes(payload.body ?? ""),
                             pageURL: payload.htmlURL.flatMap(trustedURL) ?? releasesPageURL,
                             downloadURL: url, size: asset.size, sha256: sha)
    }

    /// Yalnızca https://github.com/… adresleri
    static func trustedURL(_ text: String) -> URL? {
        guard let c = URLComponents(string: text), c.scheme?.lowercased() == "https", c.host?.lowercased() == "github.com",
              c.user == nil, c.password == nil, c.port == nil || c.port == 443 else { return nil }
        return c.url
    }

    static func sha256(fromDigest digest: String?) -> String? {
        guard let d = digest?.lowercased(), d.hasPrefix("sha256:") else { return nil }
        let hex = String(d.dropFirst(7))
        return hex.count == 64 && hex.allSatisfy({ $0.isASCII && $0.isHexDigit }) ? hex : nil
    }

    /// Otomatik denetim günde en çok bir kez. Saat geri alınmışsa beklemez.
    public static func isCheckDue(last: Date?, now: Date) -> Bool {
        guard let last else { return true }
        let elapsed = now.timeIntervalSince(last)
        return elapsed < 0 || elapsed >= checkInterval
    }

    /// İndirilen paketin Info.plist'i beklenenle uyuşmuyorsa hata verir.
    public static func validate(info: [String: Any], bundleID: String, release: AppVersion, current: AppVersion, system: AppVersion) throws {
        guard info["CFBundleIdentifier"] as? String == bundleID else {
            throw UpdateError("İndirilen paket ChessTab’a ait değil; kurulmadı.")
        }
        guard let version = (info["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init),
              version == release, version > current else {
            throw UpdateError("İndirilen paketin sürümü beklenenden farklı; kurulmadı.")
        }
        if let needed = (info["LSMinimumSystemVersion"] as? String).flatMap(AppVersion.init), needed > system {
            throw UpdateError("Bu sürüm macOS \(needed.components.map(String.init).joined(separator: ".")) ya da yenisini gerektiriyor.")
        }
    }

    // MARK: Sürüm notları

    /// Markdown gövdeden düz metin özet. Kurulum bölümü, başlıklar ve GitHub'ın eklediği bağlantılar atılır.
    static func shortNotes(_ body: String, maxLines: Int = 4, maxLength: Int = 280) -> String? {
        let text = body.replacingOccurrences(of: "\r\n", with: "\n")
            .replacing(#"(?s)<!--.*?-->"#, with: "")
        var lines: [String] = []
        var skipping = false
        for raw in text.components(separatedBy: "\n") {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#") {
                let title = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces).lowercased()
                skipping = title.hasPrefix("kurulum") || title.hasPrefix("new contributors")
                continue
            }
            if skipping || line.isEmpty || line.contains("Full Changelog") || line.hasPrefix("---") || line.hasPrefix("```") { continue }
            line = line.replacing(#"^[-*+]\s+"#, with: "• ")
                .replacing(#"\s+by @\S+ in https?://\S+$"#, with: "")
                .replacing(#"!\[[^\]]*\]\([^)]*\)"#, with: "")
                .replacing(#"\[([^\]]+)\]\([^)]*\)"#, with: "$1")
                .replacing(#"<[^>]+>"#, with: "")
                .replacing(#"\*\*|__|`"#, with: "")
                .trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line == "•" { continue }
            lines.append(line)
            if lines.count == maxLines { break }
        }
        let joined = lines.joined(separator: "\n")
        guard !joined.isEmpty else { return nil }
        return joined.count <= maxLength ? joined
            : joined.prefix(maxLength - 1).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }
}

private extension String {
    func replacing(_ pattern: String, with template: String) -> String {
        replacingOccurrences(of: pattern, with: template, options: .regularExpression)
    }
}
