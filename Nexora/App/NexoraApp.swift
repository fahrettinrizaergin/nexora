import AppKit
import SwiftUI

@main
struct NexoraApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("Nexora", id: "main") {
            RootView()
                .frame(minWidth: 1040, minHeight: 660)
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

/// Menü çubuğu simgesini ve açılır paneli yönetir.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let panelViewModel = MenuBarPanelViewModel()
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var retryPending = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: "gauge.with.dots.needle.50percent",
                accessibilityDescription: "Nexora"
            )
            button.image?.isTemplate = true
            button.target = self
            button.action = #selector(togglePanel)
        }
        statusItem = item

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPanelView(viewModel: panelViewModel)
        )
        self.popover = popover
    }

    @objc private func togglePanel() {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPanel(from: button, allowRetry: true)
        }
    }

    private func showPanel(from button: NSStatusBarButton, allowRetry: Bool) {
        guard let popover else { return }
        // İçerik ilk kez gösterilecekse önceden yerleşimini tamamla.
        popover.contentViewController?.view.layoutSubtreeIfNeeded()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        panelViewModel.start()

        guard allowRetry else { return }
        // Menü çubuğu simgesi henüz yerleşmediyse ilk açılış sessizce başarısız
        // olabilir; kısa süre sonra bir kez yeniden dene.
        retryPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, self.retryPending, let popover = self.popover, !popover.isShown else { return }
            self.retryPending = false
            self.showPanel(from: button, allowRetry: false)
        }
    }

    // MARK: - NSPopoverDelegate

    func popoverWillShow(_ notification: Notification) {
        panelViewModel.start()
    }

    func popoverDidClose(_ notification: Notification) {
        retryPending = false
        panelViewModel.stop()
    }

    // MARK: - NSApplicationDelegate

    /// Ana pencere kapatılsa bile uygulama menü çubuğunda çalışmaya devam eder.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }
}
