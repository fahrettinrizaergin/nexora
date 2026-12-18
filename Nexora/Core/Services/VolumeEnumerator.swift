import Foundation

enum VolumeEnumerator {
    /// Bağlı ve Finder'da görünür tüm volume'ları listeler.
    static func volumes() -> [VolumeInfo] {
        let keys: [URLResourceKey] = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeIsReadOnlyKey,
            .volumeIsRemovableKey,
            .volumeIsInternalKey,
            .volumeLocalizedFormatDescriptionKey,
            .volumeIsBrowsableKey
        ]
        guard let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) else { return [] }

        var result: [VolumeInfo] = []
        for url in urls {
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            guard values.volumeIsBrowsable ?? true else { continue }
            let total = UInt64(max(0, values.volumeTotalCapacity ?? 0))
            let available = UInt64(max(0, values.volumeAvailableCapacity ?? 0))
            guard total > 0 else { continue }
            let name = values.volumeName ?? url.lastPathComponent
            result.append(
                VolumeInfo(
                    name: name.isEmpty ? url.path : name,
                    mountPath: url.path,
                    total: total,
                    available: min(available, total),
                    isReadOnly: values.volumeIsReadOnly ?? false,
                    isRemovable: values.volumeIsRemovable ?? false,
                    isInternal: values.volumeIsInternal ?? true,
                    format: values.volumeLocalizedFormatDescription ?? "—"
                )
            )
        }

        return result.sorted { lhs, rhs in
            if lhs.mountPath == "/" { return true }
            if rhs.mountPath == "/" { return false }
            if lhs.isInternal != rhs.isInternal { return lhs.isInternal }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }
}
