import AppKit
import SwiftUI

/// Uygulama simgelerini önbellekli olarak yükler.
@MainActor
final class IconStore {
    static let shared = IconStore()

    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 400
    }

    func icon(forPath path: String) -> NSImage? {
        if let cached = cache.object(forKey: path as NSString) {
            return cached
        }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: path)
        cache.setObject(image, forKey: path as NSString)
        return image
    }
}

/// Bir uygulama paketinin simgesini gösterir; bulunamazsa SF Symbol kullanır.
struct AppIconView: View {
    let path: String?
    var size: CGFloat = 28
    var fallbackSystemImage: String = "app.dashed"

    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: fallbackSystemImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: size, height: size)
        .task(id: path) {
            image = path.flatMap { IconStore.shared.icon(forPath: $0) }
        }
    }
}
