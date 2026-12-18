import XCTest
@testable import Nexora

final class RelatedFileMatcherTests: XCTestCase {
    private let app = AppIdentity(
        bundleIdentifier: "com.example.Foo",
        name: "Foo Studio",
        executableName: "FooStudio",
        bundleURL: URL(fileURLWithPath: "/Applications/Foo Studio.app")
    )

    private func location(_ kind: SearchLocationKind) -> SearchLocation {
        SearchLocation(url: URL(fileURLWithPath: "/tmp/\(kind.rawValue)"), kind: kind, isSystemScope: false)
    }

    func testExactBundleIdentifierIsCertain() {
        let decision = RelatedFileMatcher.match(
            entryName: "com.example.Foo",
            location: location(.applicationSupport),
            app: app,
            otherApps: []
        )
        XCTAssertEqual(decision?.confidence, .certain)
        XCTAssertEqual(decision?.isShared, false)
    }

    func testPreferencePlistIsCertain() {
        let decision = RelatedFileMatcher.match(
            entryName: "com.example.Foo.plist",
            location: location(.preferences),
            app: app,
            otherApps: []
        )
        XCTAssertEqual(decision?.confidence, .certain)
    }

    func testHelperPreferenceIsPossible() {
        let decision = RelatedFileMatcher.match(
            entryName: "com.example.Foo.helper.plist",
            location: location(.preferences),
            app: app,
            otherApps: []
        )
        XCTAssertEqual(decision?.confidence, .possible)
    }

    func testLockFileIsNotMatched() {
        XCTAssertNil(
            RelatedFileMatcher.match(
                entryName: "com.example.Foo.plist.lockfile",
                location: location(.preferences),
                app: app,
                otherApps: []
            )
        )
    }

    func testNameMatchIsPossible() {
        let decision = RelatedFileMatcher.match(
            entryName: "Foo Studio",
            location: location(.caches),
            app: app,
            otherApps: []
        )
        XCTAssertEqual(decision?.confidence, .possible)
    }

    func testAmbiguousNameIsIgnored() {
        let other = AppIdentity(
            bundleIdentifier: "com.other.FooStudio",
            name: "Foo Studio",
            executableName: "FooStudio",
            bundleURL: URL(fileURLWithPath: "/Applications/Other.app")
        )
        XCTAssertNil(
            RelatedFileMatcher.match(
                entryName: "Foo Studio",
                location: location(.caches),
                app: app,
                otherApps: [other]
            )
        )
    }

    func testGenericNameIsIgnored() {
        let generic = AppIdentity(
            bundleIdentifier: "com.example.Helper",
            name: "Helper",
            executableName: "Helper",
            bundleURL: URL(fileURLWithPath: "/Applications/Helper.app")
        )
        XCTAssertNil(
            RelatedFileMatcher.match(
                entryName: "Helper",
                location: location(.applicationSupport),
                app: generic,
                otherApps: []
            )
        )
    }

    func testGroupContainerExactMatchIsCertain() {
        let decision = RelatedFileMatcher.match(
            entryName: "group.com.example.Foo",
            location: location(.groupContainers),
            app: app,
            otherApps: []
        )
        XCTAssertEqual(decision?.confidence, .certain)
        XCTAssertEqual(decision?.isShared, false)
    }

    func testVendorGroupContainerIsSharedAndPossible() {
        let decision = RelatedFileMatcher.match(
            entryName: "group.com.example.other",
            location: location(.groupContainers),
            app: app,
            otherApps: []
        )
        XCTAssertEqual(decision?.confidence, .possible)
        XCTAssertEqual(decision?.isShared, true)
    }

    func testUnrelatedEntryIsNotMatched() {
        XCTAssertNil(
            RelatedFileMatcher.match(
                entryName: "com.other.Bar",
                location: location(.containers),
                app: app,
                otherApps: []
            )
        )
        XCTAssertNil(
            RelatedFileMatcher.match(
                entryName: "Google",
                location: location(.applicationSupport),
                app: app,
                otherApps: []
            )
        )
    }

    func testDiagnosticReportPrefixMatch() {
        let decision = RelatedFileMatcher.match(
            entryName: "FooStudio_2026-01-01-120000_MacBook.ips",
            location: location(.diagnosticReports),
            app: app,
            otherApps: []
        )
        XCTAssertEqual(decision?.confidence, .possible)
    }

    func testLaunchAgentMatching() {
        XCTAssertEqual(
            RelatedFileMatcher.match(
                entryName: "com.example.Foo.plist",
                location: location(.launchAgents),
                app: app,
                otherApps: []
            )?.confidence,
            .certain
        )
        XCTAssertEqual(
            RelatedFileMatcher.match(
                entryName: "com.example.Foo.updater.plist",
                location: location(.launchAgents),
                app: app,
                otherApps: []
            )?.confidence,
            .possible
        )
    }

    func testVendorPrefix() {
        XCTAssertEqual(app.vendorPrefix, "com.example")
        XCTAssertNil(AppIdentity(bundleIdentifier: "com.foo", name: "x", executableName: "x", bundleURL: URL(fileURLWithPath: "/x")).vendorPrefix)
    }

    func testLocationsCoverRequiredDirectories() {
        let paths = RelatedFileMatcher.locations().map { $0.url.path }
        let required = [
            "/Library/Application Support",
            "/Library/Preferences"
        ]
        for path in required {
            XCTAssertTrue(paths.contains(path), "Eksik konum: \(path)")
        }
        XCTAssertTrue(paths.contains { $0.hasSuffix("Library/Containers") })
        XCTAssertTrue(paths.contains { $0.hasSuffix("Library/Group Containers") })
        XCTAssertTrue(paths.contains { $0.hasSuffix("Library/Saved Application State") })
        XCTAssertTrue(paths.contains { $0.hasSuffix("Library/Logs") })
        XCTAssertTrue(paths.contains { $0.hasSuffix("Library/Caches") })
        XCTAssertTrue(paths.contains { $0.hasSuffix("Library/Preferences") })
        XCTAssertTrue(paths.contains { $0.hasSuffix("Library/Application Support") })
    }
}
