import XCTest
@testable import Nexora

final class FormatTests: XCTestCase {
    func testByteFormattingProducesUnits() {
        XCTAssertFalse(Format.bytes(0).isEmpty)
        XCTAssertTrue(Format.bytes(2_000_000_000).uppercased().contains("GB"))
        XCTAssertTrue(Format.memory(512 * 1024 * 1024).uppercased().contains("MB"))
    }

    func testRateFormattingIncludesPerSecond() {
        XCTAssertTrue(Format.rate(1_500_000).hasSuffix("/sn"))
    }

    func testPercentFormatting() {
        XCTAssertEqual(Format.percent(0.5), "%50")
        XCTAssertEqual(Format.percentValue(12.34, fractionDigits: 1), "%12,3")
    }

    func testRelativeTime() {
        let now = Date()
        XCTAssertEqual(Format.relativeTime(since: now.addingTimeInterval(-1), now: now), "az önce")
        XCTAssertEqual(Format.relativeTime(since: now.addingTimeInterval(-30), now: now), "30 sn önce")
        XCTAssertEqual(Format.relativeTime(since: now.addingTimeInterval(-120), now: now), "2 dk önce")
        XCTAssertEqual(Format.relativeTime(since: now.addingTimeInterval(-7200), now: now), "2 sa önce")
    }
}
