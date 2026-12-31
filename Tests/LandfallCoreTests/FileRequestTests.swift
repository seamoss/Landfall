import XCTest
@testable import LandfallCore

/// "File with Landfall": filing something you picked, wherever it is.
final class FileRequestTests: XCTestCase {
    var s: Sandbox!
    var e: Engine!
    var loose: URL { s.base.appendingPathComponent("Loose") }

    override func setUpWithError() throws {
        s = try Sandbox()
        s.config.mode = .shadow  // a click works in any mode
        try FileManager.default.createDirectory(at: loose, withIntermediateDirectories: true)
        try restart()
    }

    private func restart() throws {
        e = try s.engine()
        e.home = s.base.path
    }

    @MainActor private func refusal(_ u: URL) async -> String? {
        if case .refused(let why) = await e.fileRequested(u) { return why }
        return nil
    }

    @MainActor func testFilesFromAFolderLandfallDoesNotWatchAndUndoes() async throws {
        let u = try s.write(loose, "Sync.txt", tactiqHeader)
        guard case .filed(let it) = await e.fileRequested(u) else { return XCTFail("not filed") }
        XCTAssertTrue(it.path.hasPrefix(s.lib("Meetings/Acme/2026-09")), it.path)
        XCTAssertFalse(fileExists(u.path))
        XCTAssertEqual(try e.undo(it.id), normalize(u.path))
        XCTAssertTrue(fileExists(u.path))
    }

    @MainActor func testDesktopItemsGoToTheLibraryNotADatedFolder() async throws {
        s.config.roots[1].filing = Filing(mode: .inPlace)
        try restart()
        let u = try s.write(s.desktop, "Sync.txt", tactiqHeader)
        e.observe(u)
        guard case .filed(let it) = await e.fileRequested(u) else { return XCTFail("not filed") }
        XCTAssertTrue(it.path.hasPrefix(s.library.path + "/"), it.path)
        XCTAssertEqual(e.pendingCount, 0)
        XCTAssertEqual(e.ledger.items(statuses: ["filed", "pending"]).count, 1, "one item, not a second record")
    }

    @MainActor func testNeverTrashesWithoutAnotherClick() async throws {
        let u = try s.write(loose, "empty.txt", "")
        guard case .suggestsTrash = await e.fileRequested(u) else { return XCTFail("expected a question") }
        XCTAssertTrue(fileExists(u.path))
        XCTAssertNil(e.ledger.activeItem(atPath: normalize(u.path)), "nothing recorded until something happens")
    }

    @MainActor func testNoHomeStaysPutUntilYouChooseAFolder() async throws {
        let u = try s.write(loose, "thoughts.xyz", "nothing to go on")
        guard case .noHome = await e.fileRequested(u) else { return XCTFail("expected no home") }
        XCTAssertTrue(fileExists(u.path))
        let it = try e.fileRequested(u, into: s.lib("Notes"))
        XCTAssertEqual(it.path, s.lib("Notes/thoughts.xyz"))
        XCTAssertEqual(it.status, "filed")
    }

    @MainActor func testAlreadyInTheRightPlaceOrSomewhereMoreSpecific() async throws {
        for rel in ["Meetings/Acme/2026-09", "Meetings/Acme/2026-09/Kickoff"] {
            let u = try s.write(s.library.appendingPathComponent(rel), "Sync.txt", tactiqHeader)
            guard case .alreadyThere = await e.fileRequested(u) else { return XCTFail(rel) }
            XCTAssertTrue(fileExists(u.path))
            try FileManager.default.removeItem(at: u)
        }
    }

    @MainActor func testRefusesWhatIsNotLooseFilesOfYours() async throws {
        let fm = FileManager.default
        let repo = loose.appendingPathComponent("app")
        try fm.createDirectory(at: repo.appendingPathComponent(".git"), withIntermediateDirectories: true)
        let off = loose.appendingPathComponent("Private")
        s.config.neverTouch = [off.path]
        try restart()
        let kept = try [
            s.write(repo, "src/Sync.txt", tactiqHeader),                       // part of a repository
            s.write(s.library.appendingPathComponent("Dev/x"), "Sync.txt", tactiqHeader),
            s.write(off, "Sync.txt", tactiqHeader),                           // Never Touch
            s.write(s.base.appendingPathComponent("Library/App"), "Sync.txt", tactiqHeader),
            s.write(s.base.appendingPathComponent(".config"), "Sync.txt", tactiqHeader),
            s.write(s.library.appendingPathComponent("Clients/Acme"), "Sync.txt", tactiqHeader).deletingLastPathComponent(),
        ] + [s.library, s.downloads, s.base, off, loose]                       // `loose` contains a Never Touch folder
        for u in kept {
            let why = await refusal(u)
            XCTAssertNotNil(why, u.path)
            XCTAssertThrowsError(try e.fileRequested(u, into: s.lib("Notes")), u.path)
            XCTAssertThrowsError(try e.trashRequested(u, reason: "test"), u.path)
            XCTAssertTrue(fileExists(u.path), u.path)
        }
        let system = await refusal(URL(fileURLWithPath: "/etc/hosts"))
        XCTAssertNotNil(system)
    }

    @MainActor func testALinkIsNotFollowed() async throws {
        let real = try s.write(loose, "Sync.txt", tactiqHeader)
        let link = loose.appendingPathComponent("link.txt")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let why = await refusal(link)
        XCTAssertNotNil(why)
        XCTAssertTrue(fileExists(real.path))
    }

    @MainActor func testSecretsGoToSensitiveAndStayOutOfSearch() async throws {
        let u = try s.write(loose, "server.pem", "-----BEGIN PRIVATE KEY-----\nplaceholder")
        guard case .filed(let it) = await e.fileRequested(u) else { return XCTFail("not filed") }
        XCTAssertTrue(it.path.hasPrefix(s.lib("_Sensitive")), it.path)
        XCTAssertTrue(e.ledger.searchContent("placeholder").isEmpty)
    }

    @MainActor func testTwoIdenticalPicksFileOnceAndAskAboutTheOther() async throws {
        let a = try s.write(loose, "Sync.txt", tactiqHeader)
        let b = try s.write(loose, "Other.txt", tactiqHeader)
        guard case .filed = await e.fileRequested(a) else { return XCTFail("first not filed") }
        guard case .suggestsTrash = await e.fileRequested(b) else { return XCTFail("copy should ask") }
        XCTAssertTrue(fileExists(b.path))
    }

    @MainActor func testAFolderCannotGoInsideItself() async throws {
        let dir = loose.appendingPathComponent("Trip")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        XCTAssertThrowsError(try e.fileRequested(dir, into: dir.path + "/Inner"))
        XCTAssertTrue(fileExists(dir.path))
    }
}
