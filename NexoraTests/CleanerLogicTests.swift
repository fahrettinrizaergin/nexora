import XCTest
@testable import Nexora

final class CleanerLogicTests: XCTestCase {
    func testBundleIdentifierCandidate() {
        XCTAssertEqual(SystemCleanerService.bundleIdentifierCandidate(from: "com.example.Foo.plist", stripsKnownSuffix: true), "com.example.Foo")
        XCTAssertEqual(SystemCleanerService.bundleIdentifierCandidate(from: "com.example.Foo.savedstate", stripsKnownSuffix: true), "com.example.Foo")
        XCTAssertEqual(SystemCleanerService.bundleIdentifierCandidate(from: "group.com.example.Foo", stripsKnownSuffix: true), "com.example.Foo")
        XCTAssertNil(SystemCleanerService.bundleIdentifierCandidate(from: "Google", stripsKnownSuffix: false))
        XCTAssertNil(SystemCleanerService.bundleIdentifierCandidate(from: "com.foo", stripsKnownSuffix: false))
        XCTAssertNil(SystemCleanerService.bundleIdentifierCandidate(from: "com..foo", stripsKnownSuffix: false))
        XCTAssertNil(SystemCleanerService.bundleIdentifierCandidate(from: "1com.example.foo", stripsKnownSuffix: false))
    }

    func testOpenFileAncestors() {
        var set = Set<String>()
        OpenFileRegistry.add(path: "/Users/tester/Library/Caches/com.example.Foo/data.bin", to: &set)
        XCTAssertTrue(set.contains("/Users/tester/Library/Caches/com.example.Foo/data.bin"))
        XCTAssertTrue(set.contains("/Users/tester/Library/Caches/com.example.Foo"))
        XCTAssertTrue(set.contains("/Users/tester/Library/Caches"))
        XCTAssertTrue(set.contains("/Users"))
        XCTAssertTrue(set.contains("/"))
    }

    func testPathNormalization() {
        XCTAssertEqual(OpenFileRegistry.normalize("/var/folders/x/T/file"), "/private/var/folders/x/T/file")
        XCTAssertEqual(OpenFileRegistry.normalize("/Users/tester/file"), "/Users/tester/file")
    }

    func testCleanRejectsProtectedAndInUseItems() async {
        let service = SystemCleanerService()
        let protected = CleanableItem(
            url: URL(fileURLWithPath: "/System/Library/Caches/com.apple.test"),
            name: "test",
            size: 10,
            fileCount: 1,
            lastModified: nil,
            category: .userCache,
            isDirectory: true,
            isInUse: false,
            isSystemRelated: true,
            note: nil
        )
        let inUse = CleanableItem(
            url: URL(fileURLWithPath: NSTemporaryDirectory() + "in-use-item"),
            name: "in-use-item",
            size: 10,
            fileCount: 1,
            lastModified: nil,
            category: .tempFiles,
            isDirectory: false,
            isInUse: true,
            isSystemRelated: false,
            note: nil
        )
        let results = await service.clean(items: [protected, inUse])
        XCTAssertEqual(results.count, 2)
        XCTAssertFalse(results[0].outcome.isSuccess)
        XCTAssertFalse(results[1].outcome.isSuccess)
        XCTAssertTrue(FileManager.default.fileExists(atPath: "/System/Library/Caches"))
    }

    func testCleanMovesTemporaryItemToTrash() async throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("nexora-clean-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("payload.bin")
        try Data(repeating: 0x41, count: 4096).write(to: file)
        defer { try? FileManager.default.removeItem(at: directory) }

        let item = CleanableItem(
            url: directory,
            name: directory.lastPathComponent,
            size: 4096,
            fileCount: 1,
            lastModified: Date(),
            category: .tempFiles,
            isDirectory: true,
            isInUse: false,
            isSystemRelated: false,
            note: nil
        )
        let results = await SystemCleanerService().clean(items: [item])
        XCTAssertEqual(results.count, 1)
        XCTAssertTrue(results[0].outcome.isSuccess, results[0].outcome.message)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))

        // Testin Çöp'te iz bırakmaması için taşınan öğeyi kaldır.
        let trashed = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".Trash")
            .appendingPathComponent(directory.lastPathComponent)
        try? FileManager.default.removeItem(at: trashed)
    }
}
