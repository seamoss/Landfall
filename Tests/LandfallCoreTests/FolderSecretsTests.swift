import XCTest
@testable import LandfallCore

final class FolderSecretsTests: XCTestCase {
    var s: Sandbox!
    let key = "-----BEGIN OPENSSH PRIVATE KEY-----\nnot a real key\n-----END OPENSSH PRIVATE KEY-----\n"

    override func setUpWithError() throws { s = try Sandbox() }

    private func folder(_ name: String, _ files: [String: String], in root: URL? = nil) throws -> URL {
        let dir = (root ?? s.desktop).appendingPathComponent(name)
        for (n, text) in files { try s.write(dir, n, text) }
        return dir
    }

    // MARK: Folders of keys

    func testFolderOfKeysGoesToSensitive() throws {
        s.config.roots[1].filing = Filing(mode: .inPlace)
        let u = try folder("kek", ["id_ed25519": key, "id_ed25519.pub": "ssh-ed25519 AAAA pat", "server": key,
                                   "old.pem": key, "config": "Host *\n"])
        let d = s.classify(u, root: "desktop")
        XCTAssertEqual(d.rule, "credential-folder")
        XCTAssertEqual(d.action, .move)
        XCTAssertEqual(d.destination, s.lib("_Sensitive"), "not a dated folder on the Desktop")
        XCTAssertGreaterThanOrEqual(d.confidence, s.config.autoThreshold)
        for flag in ["alert", "sensitive", "noAI"] { XCTAssertTrue(d.flags.contains(flag), flag) }
    }

    func testAutoModeMovesTheFolderWholeAndUndoRestoresIt() throws {
        s.config.mode = .auto
        let e = try s.engine()
        let u = try folder("kek", ["id_rsa": key, "config": "Host *\n"])
        e.scanNow()
        XCTAssertFalse(fileExists(u.path))
        XCTAssertTrue(fileExists(s.lib("_Sensitive/kek/id_rsa")))
        XCTAssertTrue(fileExists(s.lib("_Sensitive/kek/config")))
        _ = try e.undo(e.ledger.search("kek").first!.id)
        XCTAssertTrue(fileExists(u.appendingPathComponent("id_rsa").path))
    }

    func testMixedFolderStaysPutAndNamesTheFiles() throws {
        s.config.mode = .auto
        let e = try s.engine()
        let u = try folder("Handover", ["Notes.docx": "x", "Plan.pdf": "x", "access/deploy.pem": key])
        let d = s.classify(u, root: "desktop")
        XCTAssertEqual(d.rule, "credential-folder")
        XCTAssertEqual(d.action, .hold)
        XCTAssertTrue(d.reason.contains("deploy.pem"), d.reason)
        XCTAssertTrue(d.flags.contains("alert"))
        e.scanNow()
        XCTAssertTrue(fileExists(u.appendingPathComponent("Plan.pdf").path))
        XCTAssertEqual(e.ledger.search("Handover").first?.status, "held")
    }

    func testKeptFolderIsProposedWhenAskedToLookAgain() throws {
        s.config.mode = .auto
        let e = try s.engine()
        let u = try folder("kek", ["id_rsa": key])
        e.catalog()
        let id = e.ledger.search("kek").first!.id
        try e.keep(id)
        e.scanNow()
        XCTAssertTrue(fileExists(u.path), "kept means kept")
        XCTAssertEqual(e.reviewKept().map(\.status), ["proposed"])
        XCTAssertTrue(fileExists(u.path))
    }

    func testEnvFileAndTokensCount() throws {
        XCTAssertEqual(s.classify(try folder("a", [".env": "API_KEY=abcdefgh12345\n", "x.pdf": "x"])).rule, "credential-folder")
        XCTAssertEqual(s.classify(try folder("b", ["aws.txt": "AKIAABCDEFGHIJKLMNOP", "x.pdf": "x"])).rule, "credential-folder")
    }

    func testToastWarnsAndNeverFilesOnCountdown() throws {
        let f = Inspector.full(try folder("kek", ["id_rsa": key]))!
        let d = Classifier(config: s.config).classify(f, root: s.config.root(named: "downloads")!)
        let kind = FileKind.detect(f, decision: d)
        let trust = Trust.assess(f, kind: kind)
        XCTAssertEqual(trust.level, .danger)
        XCTAssertFalse(ActionPlanner.mayAutoFile(d, kind: kind, trust: trust, config: s.config))
        let actions = ActionPlanner.plan(f, kind: kind, trust: trust, decision: d, config: s.config, editor: nil).map(\.kind)
        XCTAssertFalse(actions.contains(.importTo1Password), "1Password takes files, not folders")
        XCTAssertTrue(actions.contains(.fileNow))
        XCTAssertNotNil(AIAdvisor.blockReason(f, decision: d))
    }

    // MARK: Things that aren't secrets

    func testOrdinaryFoldersAreNotFlagged() throws {
        let u = try folder("Site", [
            "cacert.pem": "-----BEGIN CERTIFICATE-----\nabc\n-----END CERTIFICATE-----\n",
            "Deck.key": "PK\u{3}\u{4} keynote",
            "password-reset.html": "<p>Reset your password</p>",
            ".env.example": "API_KEY=your-key-goes-here\n",
            "notes.txt": "PASSWORD=ask-the-office\n",
            "id_ed25519.pub": "ssh-ed25519 AAAA pat",
        ])
        XCTAssertEqual(Inspector.full(u)!.secretFiles, [])
        XCTAssertEqual(s.classify(u).rule, "fallback")
    }

    func testCodeProjectsAreLeftToTheCodeRule() throws {
        let u = try folder("app", ["package.json": "{}", ".env": "API_KEY=abcdefgh12345\n", "test/key.pem": key])
        XCTAssertEqual(s.classify(u).rule, "code")
    }

    func testProjectsInsideAFolderAreSkippedButTheirNeighborsAreNot() throws {
        let u = try folder("Work", ["one/Cargo.toml": "", "one/tests/fixtures/key.pem": key,
                                    "two/.git/HEAD": "ref", "two/sub/id_rsa": key,
                                    "three/id_rsa": key])
        XCTAssertEqual(Inspector.full(u)!.secretFiles, ["three/id_rsa"])
    }

    func testPipesAndLinksAreNotRead() throws {
        let u = try folder("odd", ["a.pdf": "x"])
        XCTAssertEqual(mkfifo(u.appendingPathComponent("pipe").path, 0o600), 0)
        let outside = try s.write(s.base, "outside", key)
        try FileManager.default.createSymbolicLink(at: u.appendingPathComponent("link"), withDestinationURL: outside)
        XCTAssertEqual(Inspector.full(u)!.secretFiles, [])
    }

    // MARK: Where a file came from

    func testEmbeddedDocumentsAreNotOrigins() {
        let page = "https://example.com/portal"
        XCTAssertEqual(Inspector.usableOrigins(["data:application/pdf;base64,JVBERi0", page, ""]), [page])
        XCTAssertEqual(Inspector.usableOrigins(["https://example.com/" + String(repeating: "a", count: 3000)]), [])
        let mail = ["Pat <pat@example.com>", "blob:https://example.com/1"]
        XCTAssertEqual(Inspector.usableOrigins(mail), mail, "your rules can match on these")
    }

    func testEmbeddedDocumentsAreErasedFromTheLedger() throws {
        let path = s.base.appendingPathComponent("old.sqlite")
        let marker = "SECRETDOCUMENT"
        var bad: Int64 = 0, good: Int64 = 0
        try autoreleasepool {
            let l = try Ledger(path: path)
            bad = l.insertItem(name: "a.pdf", kind: "file", root: "desktop", path: "/a.pdf", inode: 1, size: 1, firstSeen: Date(), bookmark: nil)
            good = l.insertItem(name: "b.pdf", kind: "file", root: "desktop", path: "/b.pdf", inode: 2, size: 1, firstSeen: Date(), bookmark: nil)
            l.update(bad, ["origin": "data:application/pdf;base64," + String(repeating: marker, count: 1000)])
            l.update(good, ["origin": "https://example.com/b.pdf"])
        }
        XCTAssertNotNil(try Data(contentsOf: path).range(of: Data(marker.utf8)), "the test needs it on disk first")

        let l = try Ledger(path: path)
        XCTAssertNil(l.item(bad)?.origin)
        XCTAssertEqual(l.item(good)?.origin, "https://example.com/b.pdf")
        for suffix in ["", "-wal"] {
            let data = (try? Data(contentsOf: URL(fileURLWithPath: path.path + suffix))) ?? Data()
            XCTAssertNil(data.range(of: Data(marker.utf8)), "still in old.sqlite\(suffix)")
        }
    }
}
