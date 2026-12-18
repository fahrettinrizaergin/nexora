import Darwin
import Foundation

/// getattrlistbulk ile klasör ağaçlarını hızlı tarar.
///
/// FileManager tabanlı sayım her dosya için ayrı bir sistem çağrısı ve URL
/// tahsisi gerektirir; bu tarayıcı ise tek çağrıda onlarca girdiyi toplu olarak
/// okur. Sembolik bağlantılar izlenmez, yalnızca düzenli dosyalar sayılır.
enum FastDirectoryScanner {
    private static let bufferSize = 256 * 1024
    /// length (4) + returned (20) + name reference (8) + obj type (4)
    private static let fixedEntrySize = 36

    // sys/attr.h sabitleri (Swift'e aktarılmadığı için açıkça tanımlandı).
    /// ATTR_BIT_MAP_COUNT
    private static let bitmapCount: UInt16 = 5
    /// ATTR_CMN_RETURNED_ATTRS
    private static let commonReturnedAttributes: UInt32 = 0x8000_0000
    /// ATTR_CMN_NAME
    private static let commonName: UInt32 = 0x0000_0001
    /// ATTR_CMN_OBJTYPE
    private static let commonObjectType: UInt32 = 0x0000_0008
    /// ATTR_FILE_ALLOCSIZE
    private static let fileAllocatedSize: UInt32 = 0x0000_0004

    /// Klasörün ayrılmış disk alanını hesaplar.
    /// Dosya sistemi toplu okumayı desteklemiyorsa nil döndürür.
    static func directorySize(at path: String) -> FileSize? {
        var result = FileSize.zero
        var pending = [path]
        var buffer = [UInt8](repeating: 0, count: bufferSize)

        while let current = pending.popLast() {
            let descriptor = open(current, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
            if descriptor < 0 {
                result.isPartial = true
                continue
            }
            defer { close(descriptor) }

            var finished = false
            var unsupported = false
            while !finished {
                let count: Int32 = buffer.withUnsafeMutableBytes { raw in
                    guard let base = raw.baseAddress else { return -1 }
                    var list = attrlist()
                    list.bitmapcount = bitmapCount
                    list.commonattr = commonReturnedAttributes | commonName | commonObjectType
                    list.fileattr = fileAllocatedSize
                    return getattrlistbulk(descriptor, &list, base, raw.count, 0)
                }

                if count < 0 {
                    if errno == ENOTSUP || errno == EINVAL || errno == ENOSYS {
                        unsupported = true
                    }
                    result.isPartial = true
                    break
                }
                if count == 0 {
                    finished = true
                    break
                }

                var malformed = false
                buffer.withUnsafeBytes { raw in
                    guard let base = raw.baseAddress else { return }
                    var offset = 0
                    for _ in 0..<Int(count) {
                        let entryStart = offset
                        guard entryStart + fixedEntrySize <= raw.count else {
                            malformed = true
                            return
                        }
                        let length = Int(readUInt32(base, at: entryStart))
                        let entryEnd = entryStart + length
                        guard length >= fixedEntrySize, entryEnd <= raw.count else {
                            malformed = true
                            return
                        }

                        let returnedFileAttributes = readUInt32(base, at: entryStart + 4 + 12)
                        let nameReferencePosition = entryStart + 24
                        let nameOffset = Int(readUInt32(base, at: nameReferencePosition))
                        let nameLength = Int(readUInt32(base, at: nameReferencePosition + 4))
                        let objectType = readUInt32(base, at: entryStart + 32)
                        offset = entryEnd

                        let nameStart = nameReferencePosition + nameOffset
                        guard nameStart >= 0, nameLength >= 0, nameStart + nameLength <= raw.count else {
                            malformed = true
                            return
                        }
                        let name = decodeName(base: base, offset: nameStart, length: nameLength)

                        switch objectType {
                        case UInt32(VREG.rawValue):
                            // Dosya özniteliği, nesne türünden hemen sonra ve ad
                            // verisinden önce yer alır (ad verisi girişin sonundadır).
                            let sizeOffset = nameStart - 8
                            if returnedFileAttributes & fileAllocatedSize != 0, sizeOffset >= entryStart + fixedEntrySize {
                                result.bytes &+= readUInt64(base, at: sizeOffset)
                            }
                            result.fileCount += 1
                        case UInt32(VDIR.rawValue):
                            if name != ".", name != ".." {
                                pending.append(current + "/" + name)
                            }
                        default:
                            break
                        }
                    }
                }
                if malformed {
                    result.isPartial = true
                    break
                }
            }

            if unsupported { return nil }
        }
        return result
    }

    private static func decodeName(base: UnsafeRawPointer, offset: Int, length: Int) -> String {
        var length = length
        while length > 0, base.load(fromByteOffset: offset + length - 1, as: UInt8.self) == 0 {
            length -= 1
        }
        guard length > 0 else { return "" }
        let bytes = UnsafeRawBufferPointer(start: base.advanced(by: offset), count: length).bindMemory(to: UInt8.self)
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func readUInt32(_ base: UnsafeRawPointer, at offset: Int) -> UInt32 {
        var value: UInt32 = 0
        withUnsafeMutableBytes(of: &value) { destination in
            destination.copyMemory(from: UnsafeRawBufferPointer(start: base.advanced(by: offset), count: 4))
        }
        return UInt32(littleEndian: value)
    }

    private static func readUInt64(_ base: UnsafeRawPointer, at offset: Int) -> UInt64 {
        var value: UInt64 = 0
        withUnsafeMutableBytes(of: &value) { destination in
            destination.copyMemory(from: UnsafeRawBufferPointer(start: base.advanced(by: offset), count: 8))
        }
        return UInt64(littleEndian: value)
    }
}
