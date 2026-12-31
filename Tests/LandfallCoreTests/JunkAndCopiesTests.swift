import AppKit
import XCTest
@testable import LandfallCore

final class JunkAndCopiesTests: XCTestCase {
    var s: Sandbox!

    override func setUpWithError() throws {
        s = try Sandbox()
        s.config.mode = .auto
    }

    private func shot(_ text: String?, name: String = "Screenshot 2026-12-01 at 09.00.00.png", hoursOld: Double = 48,
                      blank: Bool = false, size: CGSize? = nil) -> ItemFacts {
        var f = ItemFacts(url: s.desktop.appendingPathComponent(name))
        f.size = 5000
        f.added = Date().addingTimeInterval(-hoursOld * 3600)
        f.ocrText = text
        f.isBlankImage = blank
        f.pixelSize = size
        return f
    }

    private func judge(_ f: ItemFacts) -> Decision {
        Classifier(config: s.config).classify(f, root: s.config.root(named: "downloads")!)
    }

    // MARK: Screenshots

    func testPassingScreenshotsAreSuggestedForTrashButAlwaysAsk() throws {
        let e = try s.engine()
        for text in ["Verify your identity\nEnter your 6-digit authenticator code",
                     "Your verification code is 000000", "Use this one-time passcode",
                     "Reset Password\nIf an account exists, we’ve sent a password reset link.\nBack to Login",
                     "Check your email", "This site can’t be reached\nERR_CONNECTION_REFUSED"] {
            let d = judge(shot(text))
            XCTAssertEqual(d.rule, "junk-screenshot", text)
            XCTAssertEqual(d.action, .trash)
            XCTAssertTrue(d.flags.contains(Decision.askFirst))
            XCTAssertFalse(e.shouldExecute(d), "never on its own, even in auto")
        }
        XCTAssertEqual(judge(shot(nil, blank: true)).rule, "junk-screenshot")
        XCTAssertEqual(judge(shot(nil, size: CGSize(width: 600, height: 9))).rule, "junk-screenshot")
    }

    func testOtherScreenshotsAreFiledAsUsual() {
        let long = "Release notes. " + String(repeating: "Lots of detail about the new sign-in code flow. ", count: 12)
        for text in [nil, "Set Up a Recovery Key. Save this verification code replacement.", "Your backup codes for two-factor login codes",
                     "Security code 000 Expiration date 01/30", "Promo code SAVE10. Check your email", "Total $42.00 Order confirmed", long] {
            XCTAssertEqual(judge(shot(text)).rule, "screenshot", text ?? "no text")
        }
        // Still in use a few minutes after it's taken.
        XCTAssertEqual(judge(shot("Your verification code is 000000", hoursOld: 0.2)).rule, "screenshot")
        // Not a screenshot: someone's image that happens to say this.
        XCTAssertNotEqual(judge(shot("Check your email", name: "poster.png")).rule, "junk-screenshot")
    }

    func testABlankScreenshotWaitsForYouInAutoMode() throws {
        func png(_ name: String, _ draw: () -> Void) throws -> URL {
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 200, pixelsHigh: 200, bitsPerSample: 8, samplesPerPixel: 4,
                                       hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            NSColor.white.setFill()
            NSRect(x: 0, y: 0, width: 200, height: 200).fill()
            draw()
            NSGraphicsContext.restoreGraphicsState()
            let u = s.downloads.appendingPathComponent(name)
            try rep.representation(using: .png, properties: [:])!.write(to: u)
            return u
        }
        let blank = try png("Screenshot 2026-12-01 at 09.00.00.png") {}
        _ = try png("Screenshot 2026-12-01 at 09.00.01.png") { NSColor.red.setFill(); NSRect(x: 40, y: 40, width: 90, height: 60).fill() }
        let e = try s.engine()
        e.clock = { Date().addingTimeInterval(7200) }
        e.scanNow()
        let it = try XCTUnwrap(e.ledger.items(statuses: ["proposed"]).first)
        XCTAssertEqual(it.name, blank.lastPathComponent)
        XCTAssertTrue(fileExists(blank.path))
        XCTAssertEqual(e.ledger.items(statuses: ["filed"]).count, 1, "a picture without text is filed as usual")
    }

    /// End to end: real text recognition, then the Organizer.
    func testOrganizerShowsAThrowawayScreenshotButNeverChoosesIt() throws {
        let i = s.config.roots.firstIndex { $0.name == "desktop" }!
        s.config.roots[i].filing = Filing(mode: .inPlace, layout: "{yyyy-mm-dd}")
        let image = NSImage(size: NSSize(width: 640, height: 240), flipped: false) { r in
            NSColor.white.setFill()
            r.fill()
            ("Enter your 6-digit verification code" as NSString)
                .draw(at: NSPoint(x: 30, y: 100), withAttributes: [.font: NSFont.systemFont(ofSize: 28), .foregroundColor: NSColor.black])
            return true
        }
        let png = NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        try png.write(to: s.desktop.appendingPathComponent("Screenshot 2026-12-01 at 09.00.00.png"))
        let e = try s.engine()
        e.clock = { Date().addingTimeInterval(7200) }
        let entry = try XCTUnwrap(e.organizerEntries(loose: true).first)
        XCTAssertEqual(entry.rule, "junk-screenshot")
        XCTAssertEqual(entry.suggestion, .trash)
        XCTAssertTrue(entry.asks)
    }

    // MARK: Logos

    func testLogoNamesAreWholeWords() {
        for n in ["Acme logo", "acme-logo@2x", "acmelogo", "AppIcon", "companyLogoDark", "favicon", "wordmark_v2", "Brand sheet", "icons"] {
            XCTAssertTrue(Classifier.namesLogo(n), n)
        }
        for n in ["benchmark", "bookmarks", "silicon valley", "Denmark trip", "catalog", "rebranded", "Mark at the beach", "marketing", "iconic view"] {
            XCTAssertFalse(Classifier.namesLogo(n), n)
        }
        XCTAssertTrue(Classifier.namesLogo("acme-mark", svg: true))
        XCTAssertFalse(Classifier.namesLogo("benchmark", svg: true))
    }

    // MARK: Copies in Dev

    private var dev: URL { s.library.appendingPathComponent("Dev") }

    func testFindsAFileThatIsAlsoInAProject() throws {
        let a = try s.write(s.desktop, "hero.txt", "same bytes")
        let b = try s.write(s.desktop, "other.txt", "diff bytes")  // same size, different content
        try s.write(dev, "site/public/hero-final.txt", "same bytes")
        XCTAssertEqual(DevCopies.find([a, b], in: dev), [normalize(a.path): normalize(dev.path) + "/site/public/hero-final.txt"])
    }

    func testIgnoresBuildOutputNeverTouchAndEmptyFiles() throws {
        let a = try s.write(s.desktop, "a.txt", "same bytes")
        let empty = try s.write(s.desktop, "empty.txt", "")
        try s.write(dev, "site/node_modules/a.txt", "same bytes")
        try s.write(dev, "site/dist/a.txt", "same bytes")
        try s.write(dev, "private/a.txt", "same bytes")
        try s.write(dev, "site/empty.txt", "")
        XCTAssertEqual(DevCopies.find([a, empty], in: dev, neverTouch: [dev.appendingPathComponent("private").path]), [:])
        XCTAssertEqual(DevCopies.find([a], in: dev).count, 1)
    }

    func testAFolderCountsOnlyWhenEverythingInItIsThere() throws {
        let folder = s.desktop.appendingPathComponent("handoff")
        try s.write(folder, "docs/spec.md", "a longer specification")
        try s.write(folder, "notes.md", "notes")
        try s.write(dev, "app/design/docs/spec.md", "a longer specification")
        XCTAssertEqual(DevCopies.find([folder], in: dev), [:], "notes.md isn't in Dev")
        try s.write(dev, "app/design/notes.md", "NOTES")
        XCTAssertEqual(DevCopies.find([folder], in: dev), [:], "notes.md is different in Dev")
        try s.write(dev, "app/design/notes.md", "notes")
        XCTAssertEqual(DevCopies.find([folder], in: dev), [normalize(folder.path): normalize(dev.path) + "/app/design"])
        // A repository's history may exist only here.
        try s.write(folder, ".git/HEAD", "ref: refs/heads/main")
        XCTAssertEqual(DevCopies.find([folder], in: dev), [:])
    }

    func testOrganizerPointsOutCopiesWithoutChangingAnything() throws {
        let i = s.config.roots.firstIndex { $0.name == "desktop" }!
        s.config.roots[i].filing = Filing(mode: .inPlace, layout: "{yyyy-mm-dd}")
        try s.write(s.desktop, "Acme brief.md", "the brief")
        let there = try s.write(dev, "acme/brief.md", "the brief")
        let before = try FileManager.default.attributesOfItem(atPath: there.path)[.modificationDate] as? Date
        let e = try s.engine()
        let entries = e.organizerEntries(loose: true)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(e.devCopies(of: entries)(), [entries[0].path: normalize(there.path)])
        XCTAssertNotEqual(entries[0].suggestion, .trash)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: there.path)[.modificationDate] as? Date, before)
        XCTAssertNil(e.ledger.activeItem(atPath: there.path))
    }
}
