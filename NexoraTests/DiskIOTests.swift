import XCTest
@testable import Nexora

final class DiskIOTests: XCTestCase {
    func testRateCalculation() {
        let previous = DiskIOCounters(bytesRead: 1_000, bytesWritten: 2_000, readOperations: 10, writeOperations: 20)
        let current = DiskIOCounters(bytesRead: 3_000, bytesWritten: 2_500, readOperations: 30, writeOperations: 25)
        let snapshot = DiskIORate.snapshot(previous: previous, current: current, interval: 2)

        XCTAssertEqual(snapshot.readRate, 1_000)
        XCTAssertEqual(snapshot.writeRate, 250)
        XCTAssertEqual(snapshot.totalRead, 3_000)
        XCTAssertEqual(snapshot.totalWritten, 2_500)
        XCTAssertEqual(snapshot.readOperations, 30)
        XCTAssertEqual(snapshot.writeOperations, 25)
    }

    func testCounterResetProducesZeroRate() {
        let previous = DiskIOCounters(bytesRead: 5_000, bytesWritten: 5_000, readOperations: 50, writeOperations: 50)
        let current = DiskIOCounters(bytesRead: 10, bytesWritten: 20, readOperations: 1, writeOperations: 1)
        let snapshot = DiskIORate.snapshot(previous: previous, current: current, interval: 1)

        XCTAssertEqual(snapshot.readRate, 0)
        XCTAssertEqual(snapshot.writeRate, 0)
        XCTAssertEqual(snapshot.totalRead, 10)
    }

    func testFirstSampleHasNoRates() {
        let current = DiskIOCounters(bytesRead: 3_000, bytesWritten: 2_500, readOperations: 30, writeOperations: 25)
        let snapshot = DiskIORate.snapshot(previous: nil, current: current, interval: 0)

        XCTAssertEqual(snapshot.readRate, 0)
        XCTAssertEqual(snapshot.writeRate, 0)
        XCTAssertEqual(snapshot.totalRead, 3_000)
    }

    func testLiveReaderReturnsCounters() {
        let counters = DiskIOReader.read()
        XCTAssertGreaterThan(counters.bytesRead, 0, "Okuma sayacı sıfırdan büyük olmalı")
        XCTAssertGreaterThanOrEqual(counters.readOperations, 0)
    }
}
