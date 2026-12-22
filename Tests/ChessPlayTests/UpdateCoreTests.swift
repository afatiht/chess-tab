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
        try UpdateCore.newerRelease(status: status, data: data, than: current)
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
}
