import XCTest
@testable import Nexora

/// Gerçek sistem API'leriyle çalışan salt okunur bütünleşme testleri.
final class SystemIntegrationTests: XCTestCase {
    func testProcessListContainsSystemProcesses() {
        let processes = SystemProcessList.all()
        XCTAssertFalse(processes.isEmpty)
        XCTAssertTrue(processes.contains { $0.pid == 1 }, "launchd (PID 1) bulunamadı")
        XCTAssertNotNil(SystemProcessList.path(of: 1))
        XCTAssertTrue(SystemProcessList.isAlive(pid: 1))
    }

    func testUserProcessSnapshot() async {
        let snapshot = await ProcessService().snapshot(includeSystem: false, runningApps: [:])
        XCTAssertFalse(snapshot.processes.isEmpty, "Kullanıcıya ait süreç listesi boş geldi")
        for item in snapshot.processes {
            XCTAssertFalse(item.isSystem, "Sistem süreci kullanıcı listesinde: \(item.name)")
            XCTAssertEqual(item.uid, getuid())
            XCTAssertNotNil(item.memoryBytes)
        }
        let own = snapshot.processes.first { $0.pid == getpid() }
        XCTAssertNotNil(own, "Test süreci listede olmalı")
        XCTAssertEqual(own?.isProtected, true)
        XCTAssertEqual(own?.statsSource, .libproc)
        XCTAssertGreaterThan(own?.memoryBytes ?? 0, 0, "Kendi sürecimizin bellek kullanımı okunabilmeli")
    }

    func testSystemProcessSnapshotUsesFallbackTool() async {
        let snapshot = await ProcessService().snapshot(includeSystem: true, runningApps: [:])
        XCTAssertTrue(snapshot.processes.contains { $0.isSystem })
        XCTAssertTrue(snapshot.usedSystemTool, "Sistem süreçleri için top aracı kullanılmalı")
        let launchd = snapshot.processes.first { $0.pid == 1 }
        XCTAssertNotNil(launchd)
        XCTAssertNotNil(launchd?.memoryBytes, "top üzerinden bellek bilgisi gelmeli")
        XCTAssertTrue(launchd?.isProtected ?? false)
    }

    func testPortSnapshotEntriesAreValid() async {
        let snapshot = await PortService().snapshot(runningApps: [:])
        for entry in snapshot.entries {
            XCTAssertGreaterThan(entry.pid, 0)
            XCTAssertFalse(entry.localAddress.isEmpty)
            XCTAssertGreaterThan(entry.port, 0)
        }
    }

    func testSystemMonitorSnapshot() async {
        let service = SystemMonitorService()
        let first = await service.sample()
        try? await Task.sleep(for: .milliseconds(200))
        let second = await service.sample()

        XCTAssertGreaterThan(first.memory.total, 0)
        XCTAssertLessThanOrEqual(first.memory.used, first.memory.total)
        XCTAssertFalse(first.volumes.isEmpty)
        XCTAssertGreaterThan(second.cpu.logicalCores, 0)
        XCTAssertGreaterThanOrEqual(second.cpu.usage, 0)
        XCTAssertLessThanOrEqual(second.cpu.usage, 1)
        XCTAssertGreaterThan(second.network.totalReceived, 0)
        XCTAssertGreaterThan(second.diskIO.totalRead, 0)
        XCTAssertGreaterThanOrEqual(second.diskIO.readRate, 0)
    }

    func testOpenFileRegistryFindsAncestors() async {
        let paths = await OpenFileRegistry().inUsePaths()
        XCTAssertTrue(paths.contains("/"), "Açık dosyaların kök klasörü kümede olmalı")
    }

    func testAppCatalogReturnsValidApps() async {
        let apps = await AppCatalog().userApps().apps
        for app in apps {
            XCTAssertFalse(app.bundleIdentifier.isEmpty)
            XCTAssertEqual(app.bundleURL.pathExtension, "app")
        }
        let identifiers = await AppCatalog().bundleIdentifiers()
        XCTAssertTrue(identifiers.contains("com.apple.finder"))
    }

    @MainActor
    func testRunningApplicationsSnapshot() {
        let snapshot = RunningApplications.snapshot()
        XCTAssertFalse(snapshot.isEmpty)
        XCTAssertNotNil(snapshot[getpid()])
    }
}
