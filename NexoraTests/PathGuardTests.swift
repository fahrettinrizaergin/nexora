import XCTest
@testable import Nexora

final class PathGuardTests: XCTestCase {
    private let home = URL(fileURLWithPath: "/Users/tester")
    private let roots = [URL(fileURLWithPath: "/Users/tester/Library")]

    private func validate(_ path: String, roots: [URL]? = nil) -> Result<Void, NexoraError> {
        PathGuard.validateForDeletion(
            URL(fileURLWithPath: path),
            allowedRoots: roots ?? self.roots,
            ownBundlePath: "/Applications/Nexora.app",
            ownBundleIdentifier: "com.nexora.Nexora",
            home: home
        )
    }

    func testRejectsSystemPaths() {
        for path in ["/System/Library/Fonts", "/usr/bin/ls", "/bin/sh", "/Library/Apple/System", "/private/var/db/thing"] {
            if case .success = validate(path) {
                XCTFail("Korunan yol kabul edildi: \(path)")
            }
        }
    }

    func testRejectsRootAndContainers() {
        XCTAssertFalse(isSuccess(validate("/")))
        XCTAssertFalse(isSuccess(validate("/Users/tester/Library")))
        XCTAssertFalse(isSuccess(validate("/Users/tester/Library/Caches")))
        XCTAssertFalse(isSuccess(validate("/Users/tester/Library/Preferences")))
    }

    func testRejectsPathsOutsideAllowedRoots() {
        XCTAssertFalse(isSuccess(validate("/Users/tester/Documents/file.txt")))
        XCTAssertFalse(isSuccess(validate("/Library/Preferences/com.foo.plist")))
    }

    func testAcceptsChildOfAllowedRoot() {
        XCTAssertTrue(isSuccess(validate("/Users/tester/Library/Caches/com.example.Foo")))
        XCTAssertTrue(isSuccess(validate("/Users/tester/Library/Containers/com.example.Foo/Data/Library/Caches")))
    }

    func testRejectsOwnBundleAndOwnData() {
        XCTAssertFalse(isSuccess(validate("/Applications/Nexora.app", roots: [URL(fileURLWithPath: "/Applications")])))
        XCTAssertFalse(isSuccess(validate("/Applications/Nexora.app/Contents/MacOS/Nexora", roots: [URL(fileURLWithPath: "/Applications")])))
        XCTAssertFalse(isSuccess(validate("/Users/tester/Library/Caches/com.nexora.Nexora")))
    }

    func testRejectsRelativePaths() {
        XCTAssertFalse(isSuccess(validate("relative/path")))
    }

    private func isSuccess(_ result: Result<Void, NexoraError>) -> Bool {
        if case .success = result { return true }
        return false
    }
}
