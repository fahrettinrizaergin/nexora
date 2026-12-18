import XCTest
@testable import Nexora

final class FastDirectoryScannerTests: XCTestCase {
    private func makeTree() throws -> URL {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("nexora-scan-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let nested = root.appendingPathComponent("a/b/c")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)

        try Data(repeating: 0x41, count: 1).write(to: root.appendingPathComponent("one.bin"))
        try Data(repeating: 0x42, count: 4097).write(to: root.appendingPathComponent("a/two.bin"))
        try Data(repeating: 0x43, count: 100_000).write(to: nested.appendingPathComponent("three.bin"))
        try Data(repeating: 0x44, count: 10).write(to: nested.appendingPathComponent("empty-name-şçöğü.bin"))
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("link"),
            withDestinationURL: root.appendingPathComponent("one.bin")
        )
        return root
    }

    func testFastScannerMatchesFileManager() throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }

        let fast = try XCTUnwrap(FastDirectoryScanner.directorySize(at: root.path))
        XCTAssertEqual(fast.fileCount, 4)
        XCTAssertGreaterThanOrEqual(fast.bytes, 1 + 4097 + 100_000 + 10)
        XCTAssertFalse(fast.isPartial)
    }

    func testSymlinksAreNotFollowed() throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let fast = try XCTUnwrap(FastDirectoryScanner.directorySize(at: root.path))
        XCTAssertEqual(fast.fileCount, 4, "Sembolik bağlantı dosya olarak sayılmamalı")
    }

    func testEmptyDirectory() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("nexora-scan-empty-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fast = try XCTUnwrap(FastDirectoryScanner.directorySize(at: root.path))
        XCTAssertEqual(fast.fileCount, 0)
        XCTAssertEqual(fast.bytes, 0)
    }

    func testMissingDirectoryIsPartial() {
        let result = FastDirectoryScanner.directorySize(at: "/nonexistent/nexora/path")
        XCTAssertEqual(result?.bytes, 0)
        XCTAssertEqual(result?.isPartial, true)
    }

    func testFileSizeCalculatorUsesFastPath() throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let size = FileSizeCalculator.size(of: root)
        XCTAssertEqual(size.fileCount, 4)
        XCTAssertGreaterThan(size.bytes, 100_000)

        let file = root.appendingPathComponent("one.bin")
        XCTAssertEqual(FileSizeCalculator.size(of: file).fileCount, 1)
        XCTAssertEqual(FileSizeCalculator.size(of: URL(fileURLWithPath: "/nonexistent")).bytes, 0)
    }
}
