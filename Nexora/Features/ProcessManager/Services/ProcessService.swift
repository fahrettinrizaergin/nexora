import AppKit
import Darwin
import Foundation

/// Süreç listesinin tek bir andaki görüntüsü.
struct ProcessSnapshot: Sendable {
    var processes: [ProcessItem]
    /// İstatistikleri hiçbir kaynaktan alınamayan süreç sayısı.
    var unavailableStatsCount: Int
    /// Süreç listesi çekirdekten alınamadıysa true.
    var listFailed: Bool
    /// Sistem süreçleri için top aracının kullanılıp kullanılmadığı.
    var usedSystemTool: Bool
    var takenAt: Date
}

/// Süreç listeleme ve sonlandırma servisi için soyutlama.
protocol ProcessProviding: Sendable {
    func snapshot(includeSystem: Bool, runningApps: [Int32: RunningAppInfo]) async -> ProcessSnapshot
    func terminate(pids: [Int32], force: Bool) async -> [TerminationResult]
}

/// libproc ve sysctl üzerinden süreçleri listeler, sinyallerle sonlandırır.
actor ProcessService: ProcessProviding {
    private struct Sample {
        var cpuTime: UInt64
        var wallTime: UInt64
    }

    private var previousSamples: [Int32: Sample] = [:]
    private let selfPID = getpid()
    private let currentUID = getuid()
    private let systemStatsReader = SystemProcessSnapshotReader()
    private let timebase: mach_timebase_info_data_t

    init() {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        timebase = info
    }

    // MARK: - Listeleme

    func snapshot(includeSystem: Bool, runningApps: [Int32: RunningAppInfo]) async -> ProcessSnapshot {
        let rawProcesses = SystemProcessList.all()
        guard !rawProcesses.isEmpty else {
            Log.process.error("Süreç listesi okunamadı")
            return ProcessSnapshot(processes: [], unavailableStatsCount: 0, listFailed: true, usedSystemTool: false, takenAt: Date())
        }
        let now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
        var items: [ProcessItem] = []
        var samples: [Int32: Sample] = [:]
        var missingSystemStats = false

        for raw in rawProcesses {
            guard raw.pid > 0 else { continue }
            // İstatistik toplamak için başlattığımız top yardımcı sürecini gizle.
            if raw.parentPID == selfPID, raw.command == "top" { continue }

            let path = SystemProcessList.path(of: raw.pid)
            let runningApp = runningApps[raw.pid]
            let classification = ProcessClassifier.classify(
                pid: raw.pid,
                path: path,
                uid: raw.uid,
                flags: raw.flags,
                command: raw.command,
                runningApp: runningApp,
                selfPID: selfPID
            )

            if !includeSystem, classification.isSystem || raw.uid != currentUID { continue }

            var item = ProcessItem(
                pid: raw.pid,
                parentPID: raw.parentPID,
                name: runningApp?.name ?? path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? raw.command,
                command: raw.command,
                path: path,
                bundleIdentifier: runningApp?.bundleIdentifier,
                bundlePath: runningApp?.bundlePath ?? ProcessClassifier.bundlePath(fromPath: path),
                uid: raw.uid,
                cpuUsage: nil,
                memoryBytes: nil,
                status: ProcessStatus.from(pStat: raw.status),
                kind: classification.kind,
                isSystem: classification.isSystem,
                isProtected: classification.isProtected,
                protectionReason: classification.protectionReason,
                statsSource: .unavailable
            )

            if let stats = readTaskStats(pid: raw.pid, now: now) {
                item.cpuUsage = stats.cpuPercent
                item.memoryBytes = stats.memory
                item.statsSource = .libproc
                samples[raw.pid] = Sample(cpuTime: stats.cpuTime, wallTime: now)
            } else if classification.isSystem {
                missingSystemStats = true
            }
            items.append(item)
        }

        previousSamples = samples

        var usedSystemTool = false
        if includeSystem, missingSystemStats {
            let systemStats = await systemStatsReader.read()
            if !systemStats.isEmpty {
                usedSystemTool = true
                for index in items.indices where items[index].statsSource == .unavailable {
                    guard let stats = systemStats[items[index].pid] else { continue }
                    items[index].cpuUsage = stats.cpuUsage
                    items[index].memoryBytes = stats.memoryBytes
                    items[index].statsSource = .systemTool
                }
            }
        }

        let unavailable = items.filter { $0.statsSource == .unavailable }.count
        return ProcessSnapshot(
            processes: items,
            unavailableStatsCount: unavailable,
            listFailed: false,
            usedSystemTool: usedSystemTool,
            takenAt: Date()
        )
    }

    /// proc_pidinfo ve proc_pid_rusage ile CPU süresi ve bellek kullanımını okur.
    private func readTaskStats(pid: Int32, now: UInt64) -> (cpuPercent: Double, cpuTime: UInt64, memory: UInt64)? {
        var info = proc_taskinfo()
        let expected = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, expected) == expected else { return nil }

        let ticks = info.pti_total_user &+ info.pti_total_system
        let cpuTime = ticksToNanoseconds(ticks)
        var memory = info.pti_resident_size

        // proc_pid_rusage, C tarafında "void **" imzasına sahip olduğu için
        // çekirdek veriyi doğrudan geçirilen adrese yazar; bu nedenle yapının
        // kendi adresi (türü yeniden yorumlanarak) verilmelidir.
        var usage = rusage_info_v4()
        let rusageResult = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rebound in
                proc_pid_rusage(pid, RUSAGE_INFO_V4, rebound)
            }
        }
        if rusageResult == 0, usage.ri_phys_footprint > 0 {
            memory = usage.ri_phys_footprint
        }

        let previous = previousSamples[pid]
        guard let previous, now > previous.wallTime, cpuTime >= previous.cpuTime else {
            return (0, cpuTime, memory)
        }
        let percent = Double(cpuTime - previous.cpuTime) / Double(now - previous.wallTime) * 100
        return (percent, cpuTime, memory)
    }

    private func ticksToNanoseconds(_ ticks: UInt64) -> UInt64 {
        guard timebase.denom != 0 else { return ticks }
        return UInt64(Double(ticks) * Double(timebase.numer) / Double(timebase.denom))
    }

    // MARK: - Sonlandırma

    func terminate(pids: [Int32], force: Bool) async -> [TerminationResult] {
        var results: [TerminationResult] = []
        for pid in pids {
            results.append(await terminate(pid: pid, force: force))
        }
        return results
    }

    private func terminate(pid: Int32, force: Bool) async -> TerminationResult {
        guard let raw = SystemProcessList.process(pid: pid) else {
            return TerminationResult(
                pid: pid,
                name: "PID \(pid)",
                outcome: .failed(message: NexoraError.processNotFound(pid: pid).localizedDescription),
                usedPrivileges: false
            )
        }
        let path = SystemProcessList.path(of: pid)
        let name = path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? raw.command
        let classification = ProcessClassifier.classify(
            pid: pid,
            path: path,
            uid: raw.uid,
            flags: raw.flags,
            command: raw.command,
            runningApp: nil,
            selfPID: selfPID
        )
        if classification.isProtected {
            return TerminationResult(
                pid: pid,
                name: name,
                outcome: .skipped(reason: classification.protectionReason ?? "Korumalı süreç"),
                usedPrivileges: false
            )
        }

        var sent = false
        var usedPrivileges = false

        // Normal sonlandırmada önce uygulamanın kendi çıkış isteğini dene.
        if !force, let app = await MainActor.run(body: { RunningApplications.application(pid: pid) }) {
            sent = await MainActor.run { app.terminate() }
        }

        if !sent {
            let signal: Int32 = force ? SIGKILL : SIGTERM
            if kill(pid, signal) == 0 {
                sent = true
            } else {
                let code = errno
                switch code {
                case EPERM:
                    do {
                        _ = try await PrivilegedCommandRunner.shared.run(script: "kill -\(force ? "KILL" : "TERM") \(pid)")
                        sent = true
                        usedPrivileges = true
                    } catch let error as NexoraError {
                        return TerminationResult(
                            pid: pid,
                            name: name,
                            outcome: .failed(message: error.localizedDescription),
                            usedPrivileges: false
                        )
                    } catch {
                        return TerminationResult(
                            pid: pid,
                            name: name,
                            outcome: .failed(message: error.localizedDescription),
                            usedPrivileges: false
                        )
                    }
                case ESRCH:
                    return TerminationResult(pid: pid, name: name, outcome: .terminated, usedPrivileges: false)
                default:
                    return TerminationResult(
                        pid: pid,
                        name: name,
                        outcome: .failed(message: "Sinyal gönderilemedi: \(POSIXErrorText.message(for: code))"),
                        usedPrivileges: false
                    )
                }
            }
        }

        try? await Task.sleep(for: .milliseconds(1200))
        if SystemProcessList.isAlive(pid: pid) {
            return TerminationResult(
                pid: pid,
                name: name,
                outcome: force ? .failed(message: "Süreç sonlandırılamadı.") : .stillRunning,
                usedPrivileges: usedPrivileges
            )
        }
        return TerminationResult(pid: pid, name: name, outcome: .terminated, usedPrivileges: usedPrivileges)
    }
}
