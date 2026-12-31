import XCTest
@testable import LandfallCore

/// Invoices and official letters, keys in zips, loose Desktop items, and learning from your own filing.
final class FileMoreTests: XCTestCase {
    var s: Sandbox!

    override func setUpWithError() throws { s = try Sandbox() }

    private func facts(_ name: String, _ text: String?) -> ItemFacts {
        var f = ItemFacts(url: s.downloads.appendingPathComponent(name))
        f.textHead = text
        f.size = 1000
        return f
    }

    private func decide(_ name: String, _ text: String?) -> Decision {
        Classifier(config: s.config).classify(facts(name, text), root: s.config.root(named: "downloads")!)
    }

    private func zip(_ name: String, _ files: [String: String]) throws -> URL {
        let src = s.base.appendingPathComponent("zip-\(name)")
        for (n, t) in files { try s.write(src, n, t) }
        let out = s.downloads.appendingPathComponent(name)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        p.currentDirectoryURL = src
        p.arguments = ["-qr", out.path, "."]
        try p.run(); p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0)
        return out
    }

    // MARK: Invoices

    let bill = "Example Tools Inc\nInvoice\nBill to\npat@example.com\nInvoice reference ... AB12\nSubtotal in USD $ 100.00\nTotal in USD $ 100.00"

    func testInvoicesGoToReceipts() {
        let d = decide("invoice-AB12-CD34.pdf", bill)
        XCTAssertEqual(d.rule, "invoice")
        XCTAssertEqual(d.destination, s.lib("Personal/Receipts"))
        XCTAssertGreaterThanOrEqual(d.confidence, s.config.autoThreshold)
        XCTAssertEqual(decide("State-SOS-Invoice-4.pdf", "Department of State\nInvoice: 2026-9755\nAmount\nPaid\n").destination,
                       s.lib("Personal/Receipts"))
    }

    func testUnsureInvoicesAreOnlySuggested() {
        for d in [decide("invoice.pdf", nil), decide("AB12.pdf", bill)] {
            XCTAssertEqual(d.rule, "invoice")
            XCTAssertLessThan(d.confidence, s.config.autoThreshold)
        }
    }

    func testThingsThatOnlyMentionInvoices() {
        XCTAssertNotEqual(decide("Billing spec.pdf", "The system sends an invoice. Bill to: the customer. Invoice number is required. Total due.").rule, "invoice")
        XCTAssertNotEqual(decide("invoicing-plan.pdf", bill.replacingOccurrences(of: "\nInvoice\n", with: "\n")).rule, "invoice")
        let client = decide("Invoice - Acme October.pdf", bill)
        XCTAssertEqual(client.destination, s.lib("Clients/Acme"), "a client's invoice stays with the client")
    }

    // MARK: Official letters

    func testOfficialLettersGoToTheProjectTheyName() {
        let ein = "IRS Notice CP575B\nDepartment Of the Treasury\nInternal Revenue Service\nGLOBEX LLC\nWe assigned you an employer identification number"
        let d = decide("CP_575_B.pdf", ein)
        XCTAssertEqual(d.rule, "official")
        XCTAssertEqual(d.destination, s.lib("Clients/Globex"))
        XCTAssertGreaterThanOrEqual(d.confidence, s.config.autoThreshold)

        let state = decide("FormFiling.pdf", "Department of State\nTre Example\nSecretary of State\nFiling Acknowledgment\nEntity Name:\nINITECH LLC")
        XCTAssertEqual(state.destination, s.lib("Personal/Filings"))
        XCTAssertLessThan(state.confidence, s.config.autoThreshold, "no project named: ask")
        let w2 = decide("W2-2026-Acme.pdf", "Form W-2 Wage and Tax Statement 2026\nAcme Inc")
        XCTAssertEqual(w2.destination, s.lib("Personal/Filings"), "your own tax form never goes in a client's folder")
    }

    func testContractsThatMentionTheIRSAreStillContracts() {
        let d = decide("Operating Agreement.pdf", "The Company shall file with the Internal Revenue Service and the Secretary of State.")
        XCTAssertEqual(d.rule, "contract")
    }

    func testOfficialLettersAreNotSentToClaudeByThemselves() {
        XCTAssertTrue(Engine.firmRules.contains("official"))
    }

    // MARK: Keys in zips

    func testZipOfKeys() throws {
        let d = s.classify(try zip("keys.zip", ["id_ed25519": "x", "id_ed25519.pub": "x", "config": "x"]))
        XCTAssertEqual(d.rule, "credential-folder")
        XCTAssertEqual(d.destination, s.lib("_Sensitive"))
        XCTAssertTrue(d.reason.hasPrefix("zip of keys"), d.reason)
    }

    func testZipWithAKeyAmongOtherThingsStaysPut() throws {
        let u = try zip("handover.zip", ["Plan.pdf": "x", "certs/dist.p12": "x"])
        let f = Inspector.full(u)!
        let d = s.classify(u)
        XCTAssertEqual(d.action, .hold)
        XCTAssertEqual(Trust.assess(f, kind: FileKind.detect(f, decision: d)).level, .danger)
    }

    func testZippedProjectsAndOrdinaryZips() throws {
        XCTAssertEqual(Inspector.full(try zip("app.zip", ["app/package.json": "{}", "app/test/id_rsa": "x"]))!.secretFiles, [])
        XCTAssertEqual(Inspector.full(try zip("docs.zip", ["a.pdf": "x", "cacert.pem": "x", "Deck.key": "x"]))!.secretFiles, [])
        XCTAssertEqual(FolderSecrets.find(inArchive: ["r/.git/HEAD", "r/id_rsa", "__MACOSX/id_rsa", "other/id_rsa"]), ["other/id_rsa"])
    }

    // MARK: Loose Desktop items

    private func inPlaceDesktop() throws -> Engine {
        s.config.mode = .auto
        s.config.recentShelf = s.desktop.appendingPathComponent("Recent Landings").path
        s.config.roots[1].filing = Filing(mode: .inPlace)
        return try s.engine()
    }

    func testLooseItemsAreListedWithASuggestion() throws {
        let e = try inPlaceDesktop()
        let u = try s.write(s.desktop, "Product Call.txt", tactiqHeader)
        e.catalog()
        try e.keep(e.ledger.search("Product Call").first!.id)
        try s.write(s.desktop, "Project/readme.md", "mine")
        try s.write(s.desktop, "Recent Landings/x", "x")
        try s.write(s.desktop, ".hidden", "x")
        try s.write(s.desktop, "Tagged.txt", "x")
        try (s.desktop.appendingPathComponent("Tagged.txt") as NSURL).setResourceValue(["Keep"], forKey: .tagNamesKey)

        XCTAssertEqual(e.organizerEntries().count, 0, "only when asked for")
        let list = e.organizerEntries(loose: true)
        XCTAssertEqual(list.map(\.name), ["Product Call.txt", "Project"])
        XCTAssertTrue(list.allSatisfy { $0.loose && $0.cabinet == "Loose on Desktop" })
        XCTAssertEqual(list[0].suggestion, .file(s.lib("Meetings/Acme/2026-09")), "the library, not a dated folder")

        let done = try XCTUnwrap(e.organize(list[0], list[0].suggestion))
        XCTAssertFalse(fileExists(u.path))
        _ = try e.undo(done.id)
        XCTAssertTrue(fileExists(u.path))
        XCTAssertTrue(e.cabinets().isEmpty, "undo doesn't mark the Desktop's own items as filing folders")
    }

    func testItemsInDatedFoldersAreNotLoose() throws {
        let e = try inPlaceDesktop()
        try s.write(s.desktop, "Product Call.txt", tactiqHeader)
        e.scanNow()
        let list = e.organizerEntries(loose: true)
        XCTAssertEqual(list.count, 1)
        XCTAssertFalse(list[0].loose)
    }

    // MARK: Learning from your own filing

    private func moveByHand(_ e: Engine, _ names: [String], to rel: String) throws {
        for n in names { try s.write(s.downloads, n, n) }
        e.catalog()
        let dir = s.library.appendingPathComponent(rel)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for n in names {
            let from = s.downloads.appendingPathComponent(n)
            try FileManager.default.moveItem(at: from, to: dir.appendingPathComponent(n))
            e.observe(from)
        }
    }

    func testFilingByHandTeachesARuleOnce() throws {
        s.config.mode = .shadow
        let e = try s.engine()
        var asked: [RuleLearner.Proposal] = []
        e.onRuleProposal = { asked.append($0) }
        try moveByHand(e, ["vulcan manual.xyz", "vulcan wiring.xyz", "vulcan parts.xyz"], to: "Personal/Vehicles")
        e.tick()
        XCTAssertEqual(asked.count, 0, "waits until the moving is done")
        e.tick()
        XCTAssertEqual(asked.map(\.rule.to), ["Personal/Vehicles"])
        XCTAssertEqual(asked.first?.count, 3)
        e.tick()
        XCTAssertEqual(asked.count, 1)
    }

    func testDevAndSensitiveTeachNothing() throws {
        s.config.mode = .shadow
        let e = try s.engine()
        var asked = 0
        e.onRuleProposal = { _ in asked += 1 }
        try moveByHand(e, ["vulcan one.xyz", "vulcan two.xyz"], to: "Dev/Bike")
        try moveByHand(e, ["ledger one.xyz", "ledger two.xyz"], to: "_Sensitive")
        for _ in 0..<3 { e.tick() }
        XCTAssertEqual(asked, 0)
        XCTAssertTrue(e.toLearn.isEmpty, "it did look")
    }

    func testNoRuleForWhatLandfallAlreadyDoes() throws {
        s.config.mode = .shadow
        let e = try s.engine()
        var asked = 0
        e.onRuleProposal = { _ in asked += 1 }
        try moveByHand(e, ["Acme roadmap.md", "Acme budget.md"], to: "Clients/Acme")
        for _ in 0..<3 { e.tick() }
        XCTAssertEqual(asked, 0)
        XCTAssertTrue(e.toLearn.isEmpty, "it did look")
    }
}
