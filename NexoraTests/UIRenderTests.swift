import AppKit
import SwiftUI
import XCTest
@testable import Nexora

@MainActor
final class UIRenderTests: XCTestCase {
    private func render<V: View>(_ view: V, name: String, size: CGSize, wait: TimeInterval) throws {
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.contentView = hosting
        window.setContentSize(size)
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.makeKeyAndOrderFront(nil)
        let deadline = Date().addingTimeInterval(wait)
        while Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        hosting.layoutSubtreeIfNeeded()
        let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds)!
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let data = rep.representation(using: .png, properties: [:])!
        try data.write(to: URL(fileURLWithPath: "/tmp/nexora-ui-\(name).png"))
        window.orderOut(nil)
    }

    func testRenderCleanerSearch() async throws {
        let viewModel = SystemCleanerViewModel()
        await viewModel.scan()
        viewModel.searchText = "brew"
        try render(
            SystemCleanerView(viewModel: viewModel).background(Color(nsColor: .windowBackgroundColor)),
            name: "cleaner-search",
            size: CGSize(width: 1280, height: 820),
            wait: 1.5
        )
        viewModel.searchText = "zzz-yok"
        try render(
            SystemCleanerView(viewModel: viewModel).background(Color(nsColor: .windowBackgroundColor)),
            name: "cleaner-search-empty",
            size: CGSize(width: 1280, height: 820),
            wait: 1.5
        )
    }
}
