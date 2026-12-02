import XCTest
@testable import LandfallCore

/// Ask Landfall without the network: what's listed, how Claude's answer is checked, and applying a plan.
final class AskTests: XCTestCase {
    var s: Sandbox!

    override func setUpWithError() throws {
        s = try Sandbox()
        s.config.mode = .shadow
    }

    func testInventoryListsLooseItemsButNotPrivateOrNeverTouch() throws {
        try s.write(s.desktop, "Report.pdf", "%PDF report")
        try s.write(s.downloads, "notes.txt", "notes")
        try s.write(s.downloads, "Keep/inside.pdf", "%PDF kept")
        try s.write(s.library, "loose.pdf", "%PDF loose")
        try s.write(s.library, "Clients/filed.pdf", "%PDF filed")
        try s.write(s.downloads, "aws-backup-codes.txt", "1234-5678")
        s.config.neverTouch = [s.downloads.appendingPathComponent("Keep").path]
        let e = try s.engine()
        e.scanNow()
        let names = Ask.inventory(e).items.map(\.name)
        XCTAssertTrue(names.contains("Report.pdf"))
        XCTAssertTrue(names.contains("notes.txt"))
        XCTAssertTrue(names.contains("loose.pdf"), "loose files at the top of the library")
        XCTAssertFalse(names.contains("Clients"), "the library's folders stay put")
        XCTAssertFalse(names.contains("Keep"), "Never Touch")
        XCTAssertFalse(names.contains("aws-backup-codes.txt"), "credentials are never listed")
    }

    private func items() throws -> (Engine, [Ask.Item]) {
        try s.write(s.desktop, "a.pdf", "%PDF a")
        try s.write(s.desktop, "b.pdf", "%PDF b")
        try s.write(s.desktop, "photo.jpg", "jpeg")
        let e = try s.engine()
        return (e, Ask.inventory(e).items)
    }

    private func id(_ items: [Ask.Item], _ name: String) -> Int { items.first { $0.name == name }!.id }

    func testValidationKeepsGoodStepsAndDropsTheRest() throws {
        let (e, items) = try items()
        s.config.neverTouch = [s.lib("Vault")]
        let lib = s.library.lastPathComponent
        let answer: [String: Any] = ["summary": "PDFs into Documents/PDFs", "steps": [
            ["item": id(items, "a.pdf"), "action": "move", "destination": "\(lib)/PDFs", "rename": "", "why": "pdf"],
            ["item": id(items, "a.pdf"), "action": "move", "destination": "\(lib)/Other", "rename": "", "why": "dup"],
            ["item": id(items, "b.pdf"), "action": "move", "destination": "\(lib)/PDFs", "rename": "Bravo", "why": "pdf"],
            ["item": 999, "action": "move", "destination": "\(lib)/PDFs", "rename": "", "why": "made up"],
            ["item": id(items, "photo.jpg"), "action": "move", "destination": "/etc", "rename": "", "why": "escape"],
            ["item": id(items, "photo.jpg"), "action": "move", "destination": "\(lib)/../..", "rename": "", "why": "escape"],
        ]]
        let plan = Ask.validated(answer, request: "pdfs to docs", items: items, truncated: false, config: s.config)
        XCTAssertEqual(plan.steps.map(\.item.name), ["a.pdf", "b.pdf"], "first step per item wins; bad ones dropped")
        XCTAssertEqual(plan.steps[0].destination, normalize(s.lib("PDFs")))
        XCTAssertEqual(plan.steps[1].newName, "Bravo.pdf", "the extension is kept")
        XCTAssertEqual(plan.dropped.count, 3)
        _ = e
    }

    func testValidationRefusesSensitiveDevAndNeverTouch() throws {
        let (_, items) = try items()
        s.config.neverTouch = [s.lib("Vault")]
        let lib = s.library.lastPathComponent
        let steps: [[String: Any]] = ["_Sensitive", "Dev/x", "Vault/2026"].map {
            ["item": id(items, "a.pdf"), "action": "move", "destination": "\(lib)/\($0)", "rename": "", "why": "x"]
        }
        let plan = Ask.validated(["summary": "", "steps": steps], request: "r", items: items, truncated: false, config: s.config)
        XCTAssertTrue(plan.steps.isEmpty)
        XCTAssertEqual(plan.dropped.count, 3)
    }

    func testApplyingAPlanIsRecordedAndUndoable() throws {
        let (e, items) = try items()
        let lib = s.library.lastPathComponent
        let answer: [String: Any] = ["summary": "", "steps": [
            ["item": id(items, "a.pdf"), "action": "move", "destination": "\(lib)/PDFs", "rename": "", "why": "pdf"],
            ["item": id(items, "photo.jpg"), "action": "trash", "destination": "", "rename": "", "why": "asked"],
        ]]
        let plan = Ask.validated(answer, request: "pdfs to docs, bin the photo", items: items, truncated: false, config: s.config)
        let moved = try e.applyAsk(plan.steps[0], request: plan.request)
        XCTAssertEqual(moved.status, "filed")
        XCTAssertEqual(moved.path, normalize(s.lib("PDFs/a.pdf")))
        XCTAssertEqual(moved.decision?.rule, "ask")
        XCTAssertTrue(moved.decision?.reason.contains("pdfs to docs") == true)
        let trashed = try e.applyAsk(plan.steps[1], request: plan.request)
        XCTAssertEqual(trashed.status, "trashed")

        _ = try e.undo(moved.id)
        _ = try e.undo(trashed.id)
        XCTAssertTrue(fileExists(s.desktop.appendingPathComponent("a.pdf").path))
        XCTAssertTrue(fileExists(s.desktop.appendingPathComponent("photo.jpg").path))
    }

    func testPromptHasTheListButNoContents() throws {
        try s.write(s.desktop, "secret-plan.txt", "the actual words inside")
        let e = try s.engine()
        let p = Ask.prompt("tidy up", items: Ask.inventory(e).items, config: s.config)
        XCTAssertTrue(p.contains("secret-plan.txt"))
        XCTAssertFalse(p.contains("the actual words inside"), "names, never contents")
    }
}

extension AskTests {
    func testDestinationsReadAsPlaces() throws {
        XCTAssertEqual(Ask.label(for: normalize(s.lib("Receipts/2026")), config: s.config), s.library.lastPathComponent + "/Receipts/2026")
        XCTAssertEqual(Ask.label(for: s.desktop.path, config: s.config), "Desktop")
    }
}

extension AskTests {
    func testToastDestinationsReadFromTheLibraryWhereverItIs() {
        let d = Decision(action: .move, destination: s.lib("Clients/Acme"), confidence: 1, rule: "t", reason: "t")
        XCTAssertEqual(ActionPlanner.label(forDestination: d, config: s.config), s.library.lastPathComponent + " › Clients › Acme")
    }
}

extension AskTests {
    func testFullAndTildePathsInsideAPlaceAreAccepted() throws {
        let (_, items) = try items()
        let steps: [[String: Any]] = [
            ["item": id(items, "a.pdf"), "action": "move", "destination": s.lib("Papers"), "rename": "", "why": "x"],
            ["item": id(items, "b.pdf"), "action": "move", "destination": "/etc/Papers", "rename": "", "why": "x"],
        ]
        let plan = Ask.validated(["summary": "", "steps": steps], request: "r", items: items, truncated: false, config: s.config)
        XCTAssertEqual(plan.steps.map(\.item.name), ["a.pdf"])
        XCTAssertEqual(plan.steps.first?.destination, normalize(s.lib("Papers")))
        XCTAssertEqual(plan.dropped.count, 1, "a full path outside every place is still refused")
    }
}
