import XCTest
@testable import Nexora

final class CPUUsageTests: XCTestCase {
    func testUsageFromTickDeltas() {
        let previous = CPUTicks(user: 100, system: 100, idle: 700, nice: 100)
        let current = CPUTicks(user: 200, system: 150, idle: 800, nice: 150)
        let usage = HostCPUSampler.usage(previous: previous, current: current)

        // Toplam delta 300: kullanıcı 150, sistem 50, boşta 100.
        XCTAssertEqual(usage.user, 0.5, accuracy: 0.0001)
        XCTAssertEqual(usage.system, 50.0 / 300.0, accuracy: 0.0001)
        XCTAssertEqual(usage.total, 200.0 / 300.0, accuracy: 0.0001)
        XCTAssertEqual(usage.idle, 100.0 / 300.0, accuracy: 0.0001)
    }

    func testZeroDeltaReturnsZeroUsage() {
        let ticks = CPUTicks(user: 10, system: 10, idle: 10, nice: 10)
        let usage = HostCPUSampler.usage(previous: ticks, current: ticks)
        XCTAssertEqual(usage, .zero)
    }

    func testCounterResetIsHandled() {
        let previous = CPUTicks(user: 500, system: 500, idle: 500, nice: 500)
        let current = CPUTicks(user: 1, system: 1, idle: 1, nice: 1)
        let usage = HostCPUSampler.usage(previous: previous, current: current)
        XCTAssertEqual(usage, .zero)
    }

    func testLiveSamplerProducesSaneValues() throws {
        let first = try XCTUnwrap(HostCPUSampler.read())
        let second = try XCTUnwrap(HostCPUSampler.read())
        let usage = HostCPUSampler.usage(previous: first, current: second)
        XCTAssertGreaterThanOrEqual(usage.total, 0)
        XCTAssertLessThanOrEqual(usage.total, 1)
        XCTAssertLessThanOrEqual(usage.user + usage.system + usage.idle, 1.0001)
    }
}
