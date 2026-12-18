import XCTest
@testable import Nexora

final class ProcessClassifierTests: XCTestCase {
    private let selfPID: Int32 = 4242

    func testSystemPathIsProtected() {
        let result = ProcessClassifier.classify(
            pid: 100,
            path: "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder",
            uid: 501,
            flags: 0,
            command: "Finder",
            runningApp: nil,
            selfPID: selfPID
        )
        XCTAssertTrue(result.isSystem)
        XCTAssertTrue(result.isProtected)
        XCTAssertEqual(result.kind, .application)
    }

    func testUserApplicationIsNotSystem() {
        let result = ProcessClassifier.classify(
            pid: 200,
            path: "/Applications/Foo.app/Contents/MacOS/Foo",
            uid: 501,
            flags: 0,
            command: "Foo",
            runningApp: RunningAppInfo(pid: 200, bundleIdentifier: "com.example.Foo", name: "Foo", bundlePath: "/Applications/Foo.app", isRegular: true),
            selfPID: selfPID
        )
        XCTAssertFalse(result.isSystem)
        XCTAssertFalse(result.isProtected)
        XCTAssertEqual(result.kind, .application)
    }

    func testHelperProcessInsideBundleIsApplicationKind() {
        let result = ProcessClassifier.classify(
            pid: 201,
            path: "/Applications/Foo.app/Contents/Frameworks/Foo Helper.app/Contents/MacOS/Foo Helper",
            uid: 501,
            flags: 0,
            command: "Foo Helper",
            runningApp: nil,
            selfPID: selfPID
        )
        XCTAssertFalse(result.isSystem)
        XCTAssertEqual(result.kind, .application)
    }

    func testStandaloneProcessIsProcessKind() {
        let result = ProcessClassifier.classify(
            pid: 202,
            path: "/opt/homebrew/bin/node",
            uid: 501,
            flags: 0,
            command: "node",
            runningApp: nil,
            selfPID: selfPID
        )
        XCTAssertFalse(result.isSystem)
        XCTAssertFalse(result.isProtected)
        XCTAssertEqual(result.kind, .process)
    }

    func testRootProcessWithoutPathIsSystem() {
        let result = ProcessClassifier.classify(
            pid: 300,
            path: nil,
            uid: 0,
            flags: 0,
            command: "mystery",
            runningApp: nil,
            selfPID: selfPID
        )
        XCTAssertTrue(result.isSystem)
        XCTAssertTrue(result.isProtected)
    }

    func testSystemFlagMarksProcessAsSystem() {
        let result = ProcessClassifier.classify(
            pid: 301,
            path: "/opt/vendor/agent",
            uid: 501,
            flags: ProcessClassifier.systemFlag,
            command: "agent",
            runningApp: nil,
            selfPID: selfPID
        )
        XCTAssertTrue(result.isSystem)
        XCTAssertTrue(result.isProtected)
    }

    func testOwnProcessIsProtected() {
        let result = ProcessClassifier.classify(
            pid: selfPID,
            path: "/Applications/Nexora.app/Contents/MacOS/Nexora",
            uid: 501,
            flags: 0,
            command: "Nexora",
            runningApp: nil,
            selfPID: selfPID
        )
        XCTAssertTrue(result.isProtected)
        XCTAssertEqual(result.protectionReason, "Nexora'nın kendi süreci")
    }

    func testCriticalNameIsProtected() {
        let result = ProcessClassifier.classify(
            pid: 400,
            path: "/opt/vendor/WindowServer",
            uid: 501,
            flags: 0,
            command: "WindowServer",
            runningApp: nil,
            selfPID: selfPID
        )
        XCTAssertTrue(result.isProtected)
    }

    func testBundlePathExtraction() {
        XCTAssertEqual(
            ProcessClassifier.bundlePath(fromPath: "/Applications/Foo.app/Contents/MacOS/Foo"),
            "/Applications/Foo.app"
        )
        XCTAssertNil(ProcessClassifier.bundlePath(fromPath: "/usr/bin/true"))
    }

    func testProcessStatusMapping() {
        XCTAssertEqual(ProcessStatus.from(pStat: 2), .running)
        XCTAssertEqual(ProcessStatus.from(pStat: 3), .sleeping)
        XCTAssertEqual(ProcessStatus.from(pStat: 5), .zombie)
        XCTAssertEqual(ProcessStatus.from(pStat: 99), .unknown)
    }
}
