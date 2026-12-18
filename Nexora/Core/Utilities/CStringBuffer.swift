import Foundation

/// C karakter tamponlarını güvenli biçimde `String`'e çeviren yardımcılar.
enum CStringBuffer {
    /// NUL sonlandırmalı bir C tamponunu en fazla `maxLength` bayt okuyarak `String`'e çevirir.
    static func string(from pointer: UnsafePointer<CChar>, maxLength: Int) -> String {
        let length = strnlen(pointer, maxLength)
        guard length > 0 else { return "" }
        let bytes = UnsafeRawBufferPointer(start: pointer, count: length).bindMemory(to: UInt8.self)
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Sabit boyutlu bir C karakter dizisini (`(CChar, CChar, ...)`) `String`'e çevirir.
    static func string<T>(fromTuple tuple: inout T, capacity: Int) -> String {
        withUnsafePointer(to: &tuple) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: capacity) { string(from: $0, maxLength: capacity) }
        }
    }

    /// `String` değerini NUL sonlandırmalı C karakter dizisine yazar.
    static func withCString<Result>(_ value: String, _ body: (UnsafePointer<CChar>) -> Result) -> Result {
        value.withCString(body)
    }
}
