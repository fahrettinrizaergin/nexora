import XCTest
@testable import Nexora

final class ParserTests: XCTestCase {
    func testTopOutputParsingUsesLastTable() {
        let text = """
        Processes: 2 total, 1 running, 1 sleeping
        2026/12/17 10:23:44
        Load Avg: 3.47, 5.35, 7.33
        CPU usage: 24.59% user, 25.96% sys, 49.43% idle

        PID    %CPU MEM
        1      0.0  9664K
        140    5.0  82M

        Processes: 2 total, 1 running, 1 sleeping

        PID    %CPU MEM
        1      1.5  9664K+
        140    12.5 82M-
        """
        let stats = TopOutputParser.parse(text)
        XCTAssertEqual(stats.count, 2)
        XCTAssertEqual(stats[1]?.cpuUsage, 1.5)
        XCTAssertEqual(stats[1]?.memoryBytes, 9664 * 1024)
        XCTAssertEqual(stats[140]?.cpuUsage, 12.5)
        XCTAssertEqual(stats[140]?.memoryBytes, 82 * 1024 * 1024)
    }

    func testTopMemoryParsing() {
        XCTAssertEqual(TopOutputParser.parseMemory("6560K"), 6560 * 1024)
        XCTAssertEqual(TopOutputParser.parseMemory("1236M+"), 1236 * 1024 * 1024)
        XCTAssertEqual(TopOutputParser.parseMemory("2G-"), 2 * 1024 * 1024 * 1024)
        XCTAssertEqual(TopOutputParser.parseMemory("0"), 0)
        XCTAssertEqual(TopOutputParser.parseMemory("?"), 0)
    }

    func testTCPStateMapping() {
        XCTAssertEqual(ConnectionState.tcp(1), .listen)
        XCTAssertEqual(ConnectionState.tcp(4), .established)
        XCTAssertEqual(ConnectionState.tcp(10), .timeWait)
        XCTAssertEqual(ConnectionState.tcp(99), .unknown)
    }

    func testUDPStateMapping() {
        XCTAssertEqual(ConnectionState.udp(0x102), .connected)
        XCTAssertEqual(ConnectionState.udp(0x100), .unbound)
    }

    func testPOSIXErrorText() {
        XCTAssertFalse(POSIXErrorText.message(for: EPERM).isEmpty)
    }
}
