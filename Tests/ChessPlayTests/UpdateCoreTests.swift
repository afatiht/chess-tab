import XCTest
@testable import ChessPlay

final class UpdateCoreTests: XCTestCase {
    private let current = AppVersion("1.0.0")!
    private let sha = String(repeating: "ab", count: 32)
    private let link = "https://github.com/afatiht/chess-tab/releases/download/v1.1.0/ChessTab.zip"

    private func json(tag: String = "v1.1.0", url: String? = nil, digest: String? = "", name: String = "ChessTab.zip",
                      size: Int = 4_200_000, extra: [String: Any] = [:]) -> Data {
        var asset: [String: Any] = ["name": name, "browser_download_url": url ?? link, "size": size, "state": "uploaded"]
        if let digest { asset["digest"] = digest.isEmpty ? "sha256:" + sha : digest } else { asset["digest"] = NSNull() }
        var root: [String: Any] = ["tag_name": tag, "body": "* Yeni tema by @biri in https://github.com/x/y/pull/1", "draft": false,
                                   "prerelease": false, "html_url": "https://github.com/afatiht/chess-tab/releases/tag/v1.1.0",
                                   "assets": [["name": "kaynak.txt", "browser_download_url": "https://github.com/a", "size": 1], asset]]
        root.merge(extra) { $1 }
        return try! JSONSerialization.data(withJSONObject: root)
    }

    private func evaluate(_ data: Data, status: Int = 200) throws -> UpdateRelease? {
        try UpdateCore.newerRelease(status: status, data: data, than: current, signed: false)
    }

    private func assertError(_ expected: UpdateError, _ data: Data, status: Int = 200, line: UInt = #line) {
        XCTAssertThrowsError(try evaluate(data, status: status), line: line) { XCTAssertEqual($0 as? UpdateError, expected, line: line) }
    }

    func testVersionParsing() {
        XCTAssertEqual(AppVersion("1.2"), AppVersion("v1.2.0"))
        XCTAssertEqual(AppVersion(" 1.0.0\n")?.description, "1.0.0")
        XCTAssertEqual(AppVersion("v2")?.description, "2.0.0")
        XCTAssertEqual(AppVersion("1.2.3+45"), AppVersion("1.2.3"))
        XCTAssertEqual(AppVersion("0.0")?.description, "0.0.0")
        for bad in ["", "v", "dev", "1..2", "1.x", "1.+2", "1.-2", "-1", "1.2-", "1.2.3.4.5", "1.٢", "99999999999"] {
            XCTAssertNil(AppVersion(bad), bad)
        }
    }

    func testVersionOrdering() {
        let ordered = ["0.9.9", "1.0.0-beta", "1", "1.0.1", "1.2", "1.10", "2.0"].map { AppVersion($0)! }
        for i in ordered.indices { for j in ordered.indices { XCTAssertEqual(ordered[i] < ordered[j], i < j) } }
    }

    func testOffersNewerRelease() throws {
        let r = try XCTUnwrap(evaluate(json()))
        XCTAssertEqual(r.version.description, "1.1.0")
        XCTAssertEqual(r.downloadURL.absoluteString, link)
        XCTAssertEqual(r.sha256, sha)
        XCTAssertEqual(r.size, 4_200_000)
        XCTAssertEqual(r.notes, "• Yeni tema")
        XCTAssertEqual(r.pageURL.lastPathComponent, "v1.1.0")
    }

    func testIgnoresOldDraftAndPrerelease() throws {
        XCTAssertNil(try evaluate(json(tag: "v1.0")))
        XCTAssertNil(try evaluate(json(tag: "v0.9.0")))
        XCTAssertNil(try evaluate(json(tag: "v1.1.0-beta.1")))
        XCTAssertNil(try evaluate(json(extra: ["draft": true])))
        XCTAssertNil(try evaluate(json(extra: ["prerelease": true])))
        // Yeni sürüm yoksa eksik dosya hata sayılmaz
        XCTAssertNil(try evaluate(json(tag: "v1.0.0", extra: ["assets": [Any]()])))
    }

    func testRejectsUnsafeOrIncompleteReleases() {
        assertError(.missingAsset, json(name: "chesstab.zip"))
        assertError(.missingAsset, json(size: 0))
        assertError(.missingAsset, json(size: UpdateCore.maximumSize + 1))
        assertError(.missingDigest, json(digest: nil))
        assertError(.missingDigest, json(digest: "sha512:" + sha))
        assertError(.missingDigest, json(digest: "sha256:abc"))
        for url in ["http://github.com/a/ChessTab.zip", "https://github.com.evil.example/a", "https://evil.example/github.com",
                    "https://github.com@evil.example/a", "https://a:b@github.com/x", "https://github.com:8443/x", "file:///tmp/a", ""] {
            assertError(.untrustedURL, json(url: url))
        }
    }

    func testHTTPFailures() {
        assertError(.noRelease, Data(), status: 404)
        assertError(.rateLimited, Data(), status: 403)
        assertError(.unreadable, Data("<html>".utf8))
        assertError(.unreadable, json(tag: "son-surum"))
        XCTAssertThrowsError(try evaluate(Data(), status: 500))
    }

    func testForeignPageLinkFallsBack() throws {
        XCTAssertEqual(try evaluate(json(extra: ["html_url": "https://evil.example"]))?.pageURL, UpdateCore.releasesPageURL)
        XCTAssertNil(try evaluate(json(extra: ["body": NSNull()]))?.notes)
    }

    func testCheckInterval() {
        let now = Date()
        XCTAssertTrue(UpdateCore.isCheckDue(last: nil, now: now))
        XCTAssertFalse(UpdateCore.isCheckDue(last: now.addingTimeInterval(-3600), now: now))
        XCTAssertTrue(UpdateCore.isCheckDue(last: now.addingTimeInterval(-86_400), now: now))
        XCTAssertTrue(UpdateCore.isCheckDue(last: now.addingTimeInterval(60), now: now))
    }

    func testPackageValidation() {
        func check(_ id: String, _ version: String, min: String = "14.0", release: String = "1.1.0") throws {
            try UpdateCore.validate(info: ["CFBundleIdentifier": id, "CFBundleShortVersionString": version, "LSMinimumSystemVersion": min],
                                    bundleID: "a.b", release: AppVersion(release)!, current: current, system: AppVersion("14.5.1")!)
        }
        XCTAssertNoThrow(try check("a.b", "1.1.0"))
        XCTAssertThrowsError(try check("a.c", "1.1.0"))
        XCTAssertThrowsError(try check("a.b", "1.2.0"))
        XCTAssertThrowsError(try check("a.b", "1.0.0", release: "1.0.0"))
        XCTAssertThrowsError(try check("a.b", "1.1.0", min: "15.0"))
        XCTAssertThrowsError(try UpdateCore.validate(info: [:], bundleID: "a.b", release: current, current: current, system: current))
    }

    func testShortNotes() {
        let body = """
        ## Kurulum
        Zip dosyasını açın.

        ## What's Changed
        <!-- gizli -->
        * **Ebru** teması by @biri in https://github.com/x/y/pull/3
        - [Rehber](https://ornek) ve `kısayol`

        ## New Contributors
        * @biri made their first contribution
        **Full Changelog**: https://github.com/x/y/compare/v1...v2
        """.replacingOccurrences(of: "\n", with: "\r\n")
        XCTAssertEqual(UpdateCore.shortNotes(body), "• Ebru teması\n• Rehber ve kısayol")
        XCTAssertNil(UpdateCore.shortNotes("**Full Changelog**: https://x"))
        XCTAssertEqual(UpdateCore.shortNotes("a\nb\nc\nd\ne"), "a\nb\nc\nd")
        let long = UpdateCore.shortNotes(String(repeating: "ş", count: 500))!
        XCTAssertEqual(long.count, 280)
        XCTAssertTrue(long.hasSuffix("…"))
    }

    func testShortNotesEndAtLineOrSentence() {
        let item = String(repeating: "kale ", count: 30) + "alır."
        // İkinci madde sığmıyorsa yarım bırakılmaz
        XCTAssertEqual(UpdateCore.shortNotes("Kısa özet.\n\n- \(item)\n- \(item)"), "Kısa özet.\n• \(item)")
        XCTAssertEqual(UpdateCore.shortNotes("- İlk cümle “d6.” diye biter. " + item + " " + item), "• İlk cümle “d6.” diye biter. " + item)
        let words = UpdateCore.shortNotes(String(repeating: "vezir ", count: 60))!
        XCTAssertTrue(words.hasSuffix("vezir…"), words)
        XCTAssertLessThanOrEqual(words.count, 280)
    }

    // MARK: Yayıncı imzası

    private func signed(_ assets: [[String: Any]]) -> Data {
        let zip: [String: Any] = ["name": "ChessTab.zip", "browser_download_url": link, "size": 10, "digest": "sha256:" + sha]
        return json(extra: ["assets": [zip] + assets])
    }

    func testSignatureIsMandatoryOnceKeyIsEmbedded() throws {
        XCTAssertNil(try XCTUnwrap(UpdateCore.newerRelease(status: 200, data: signed([]), than: current, signed: false)).signatureURL)
        XCTAssertThrowsError(try UpdateCore.newerRelease(status: 200, data: signed([]), than: current, signed: true)) {
            XCTAssertEqual($0 as? UpdateError, .missingSignature)
        }
        let release = try UpdateCore.newerRelease(
            status: 200, data: signed([["name": "ChessTab.zip.sig", "browser_download_url": link + ".sig", "size": 89]]), than: current, signed: true)
        XCTAssertEqual(release?.signatureURL?.absoluteString, link + ".sig")
        XCTAssertThrowsError(try UpdateCore.newerRelease(
            status: 200, data: signed([["name": "ChessTab.zip.sig", "browser_download_url": "https://evil.example/a", "size": 89]]),
            than: current, signed: true)) { XCTAssertEqual($0 as? UpdateError, .untrustedURL) }
    }

    func testKeyAndSignatureParsing() throws {
        // Gömülü anahtar ya boş ya geçerlidir
        XCTAssertEqual(try UpdateCore.publicKey() != nil, UpdateCore.requiresSignature)
        XCTAssertNil(try UpdateCore.publicKey(from: ""))
        XCTAssertEqual(try UpdateCore.publicKey(from: Data(repeating: 7, count: 32).base64EncodedString())?.count, 32)
        for bad in [" ", "abc", Data(repeating: 7, count: 31).base64EncodedString()] {
            XCTAssertThrowsError(try UpdateCore.publicKey(from: bad), bad)
        }
        let signature = Data(repeating: 9, count: 64)
        XCTAssertEqual(try UpdateCore.signature(from: Data((signature.base64EncodedString() + "\n").utf8)), signature)
        for bad in [Data(), signature, Data("Not Found".utf8), Data(repeating: 9, count: 63).base64EncodedData()] {
            XCTAssertThrowsError(try UpdateCore.signature(from: bad)) { XCTAssertEqual($0 as? UpdateError, .badSignature) }
        }
    }

    // MARK: Yeniden başlatma betiği

    /// Betiği sahte `open`, `pgrep` ve `defaults` ile çalıştırır. `open`, açılan uygulamanın ne yaptığını yazar.
    private func relaunch(opening: String) throws -> (app: String?, hasBackup: Bool, opened: Int, rolledBack: String?) {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("ChessTab-betik-\(UUID().uuidString)")
        defer { try? files.removeItem(at: folder) }
        let app = folder.appendingPathComponent("Chess Tab.app"), backup = folder.appendingPathComponent(".ChessTab-onceki.app")
        for (bundle, name) in [(app, "yeni"), (backup, "eski")] {
            try files.createDirectory(at: bundle, withIntermediateDirectories: true)
            try Data(name.utf8).write(to: bundle.appendingPathComponent("ad"))
        }
        func tool(_ name: String, _ body: String) throws {
            let url = folder.appendingPathComponent(name)
            try Data("#!/bin/sh\ncd '\(folder.path)'\n\(body)\n".utf8).write(to: url)
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        try tool("open", "echo x >> acilis\n[ \"$(cat \"$1/ad\")\" = eski ] && exit 0\n" + opening)
        try tool("pgrep", "[ -e calisiyor ]")
        try tool("defaults", "if [ \"$1\" = read ]; then cat \"$3\"; else printf %s \"$5\" > \"$3\"; fi")
        var script = UpdateCore.relaunchScript
        for name in ["open", "pgrep", "defaults"] {
            script = script.replacingOccurrences(of: "/usr/bin/\(name) ", with: "'\(folder.path)/\(name)' ")
        }
        script = script.replacingOccurrences(of: "/bin/sleep 0.5", with: "/bin/sleep 0.01")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "deneme", "99999999", app.path, backup.path, "ChessTab", "alan", "1.1.0"]
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        func read(_ path: String) -> String? { try? String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8) }
        XCTAssertFalse(files.fileExists(atPath: folder.appendingPathComponent(".ChessTab-acilmayan.app").path))
        return (read("Chess Tab.app/ad"), files.fileExists(atPath: backup.path),
                (read("acilis") ?? "").split(separator: "\n").count, read(UpdateCore.rolledBackKey))
    }

    func testRelaunchRemovesBackupAfterConfirmation() throws {
        // Açıldı ve onayladı; ikinci durumda kullanıcı hemen kapattı ama çıkarken onay yazıldı
        for opening in ["touch calisiyor; printf 1.1.0 > \(UpdateCore.confirmedKey)", "printf 1.1.0 > \(UpdateCore.confirmedKey)"] {
            let end = try relaunch(opening: opening)
            XCTAssertEqual(end.app, "yeni")
            XCTAssertFalse(end.hasBackup)
            XCTAssertEqual(end.opened, 1)
            XCTAssertNil(end.rolledBack)
        }
    }

    func testRelaunchKeepsRunningButUnconfirmedVersion() throws {
        let end = try relaunch(opening: "touch calisiyor; printf 1.0.0 > \(UpdateCore.confirmedKey)")
        XCTAssertEqual(end.app, "yeni")
        XCTAssertTrue(end.hasBackup)
        XCTAssertNil(end.rolledBack)
    }

    func testRelaunchRestoresOldVersionWhenNewOneNeverRuns() throws {
        // Açılır açılmaz çöküyor; ikinci durumda hiç açılamıyor
        for (opening, count) in [("exit 0", 3), ("exit 1", 11)] {
            let end = try relaunch(opening: opening)
            XCTAssertEqual(end.app, "eski")
            XCTAssertFalse(end.hasBackup)
            XCTAssertEqual(end.opened, count)
            XCTAssertEqual(end.rolledBack, "1.1.0")
        }
    }
}
