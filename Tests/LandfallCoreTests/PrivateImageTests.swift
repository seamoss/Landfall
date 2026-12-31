import AppKit
import XCTest
@testable import LandfallCore

/// Every number and key here is made up.
final class PrivateImageTests: XCTestCase {
    /// A card number that passes the check digit but belongs to no one.
    private let card = "4539 1488 0343 6467"

    func testRecognizesPrivateThings() {
        for (text, what) in [
            ("Your card's details\nCard number:\n\(card)\nExpiration date: 01/30\nCVV: 000", "a payment card's details"),
            ("PAT OWNER \(card) VALID THRU 01/30", "a payment card's details"),
            ("OREGON DRIVER LICENSE 4d NO A000000 3 DOB 01/01/1990 4a ISS 01/01/2020 9 CLASS C SAMPLE PAT", "an ID"),
            ("PASSPORT Surname SAMPLE Given names PAT Nationality UTOPIAN Date of birth 01 JAN 1990", "an ID"),
            ("P<UTOSAMPLE<<PAT<<<<<<<<<<<<<<<<<<<<<<<<<<<<", "an ID"),
            ("Social Security number 123-45-6789", "a Social Security number"),
            ("Set Up a Recovery Key\nAB12-CD34-EF56-GH78-JK90-LM12-NP34", "a recovery key or backup codes"),
            ("Save your backup codes\n1234 5678\n2345 6789\n3456 7890\n4567 8901\n5678 9012", "a recovery key or backup codes"),
            ("Your recovery phrase 1 apple 2 river 3 stone 4 cloud 5 maple 6 ocean 7 tiger 8 piano 9 lemon 10 chair 11 green 12 house", "a recovery key or backup codes"),
            ("export KEY=sk-ant-" + String(repeating: "a1", count: 15), "a key or access token"),
        ] { XCTAssertEqual(PrivateImage.find(text), what, text) }
    }

    func testLeavesOrdinaryScreenshotsAlone() {
        for text in [
            "Card number 1234 5678 9012 3456 Expiration date MM/YY CVV",       // fails the check digit
            "Card number 4242 4242 4242 4242 Expiration date 01/30 CVC 123",   // a documentation test card
            "Order \(card) shipped",                                           // no card words
            "Card ending in 6467, expires 01/30",
            "How to renew your driver license: book by 01/02/2027. Class C needs a test.",
            "Passport renewal takes 6 weeks. Apply by 01/02/2027",
            "Set Up a Recovery Key. You'll need it to reset your password.",
            "Recovery key id 123e4567-e89b-12d3-a456-426614174000",
            "Download your backup codes and keep them safe. Order 12345678",
            "Social Security office, call 503-555-0100",
            "Lunch menu for Thursday",
        ] { XCTAssertNil(PrivateImage.find(text), text) }
    }

    /// End to end: real text recognition, auto mode.
    func testACardScreenshotGoesToSensitiveAndStaysOutOfSearchAndSmartFiling() throws {
        let s = try Sandbox()
        s.config.mode = .auto
        let image = NSImage(size: NSSize(width: 760, height: 320), flipped: false) { r in
            NSColor.white.setFill()
            r.fill()
            for (i, line) in ["Card number: \(self.card)", "Expiration date: 01/30", "CVV: 000"].enumerated() {
                (line as NSString).draw(at: NSPoint(x: 30, y: 220 - 70 * CGFloat(i)),
                                        withAttributes: [.font: NSFont.systemFont(ofSize: 32), .foregroundColor: NSColor.black])
            }
            return true
        }
        let png = NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        let shot = s.downloads.appendingPathComponent("Screenshot 2026-12-01 at 09.00.00.png")
        try png.write(to: shot)

        var f = try XCTUnwrap(Inspector.full(shot))
        let e = try s.engine()
        e.enrich(&f)
        XCTAssertNotNil(AIAdvisor.blockReason(f, decision: nil), "never sent to Claude, even before it's judged")

        e.scanNow()
        let it = try XCTUnwrap(e.ledger.items(statuses: ["filed"]).first)
        XCTAssertEqual((it.path as NSString).deletingLastPathComponent, s.lib("_Sensitive"))
        XCTAssertEqual(it.decision?.rule, "private-image")
        XCTAssertEqual(it.decision?.flags, ["alert", "sensitive", "noAI"])
        XCTAssertFalse(it.decision!.reason.contains("4539"), "the reason never repeats what it saw")
        XCTAssertTrue(e.ledger.searchContent("Expiration").isEmpty)
        _ = try e.undo(it.id)
        XCTAssertTrue(fileExists(shot.path))
    }
}
