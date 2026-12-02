import XCTest
@testable import LandfallCore

final class ActivityTests: XCTestCase {
    func testBeginEndAndCurrent() {
        let a = Activity()
        var changes = 0
        a.onChange = { changes += 1 }
        let first = a.begin("Measuring ~/Documents/Dev")
        let second = a.begin("Smart Filing report.pdf")
        XCTAssertEqual(a.current?.label, "Measuring ~/Documents/Dev", "the oldest running work is what shows")
        a.end(first)
        XCTAssertEqual(a.current?.label, "Smart Filing report.pdf")
        a.end(second)
        XCTAssertNil(a.current)
        XCTAssertEqual(changes, 4)
    }

    func testFilingAMoveSaysLanded() throws {
        let s = try Sandbox()
        s.config.mode = .auto
        let e = try s.engine()
        var landed = 0
        let before = Activity.shared.onLanded
        Activity.shared.onLanded = { landed += 1 }
        defer { Activity.shared.onLanded = before }
        try s.write(s.downloads, "Product Call.txt", tactiqHeader)
        e.scanNow()
        XCTAssertEqual(landed, 1)
    }
}
