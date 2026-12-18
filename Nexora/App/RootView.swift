import SwiftUI

struct RootView: View {
    @State private var selection: SidebarItem?
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    init(initialSelection: SidebarItem = .dashboard) {
        _selection = State(initialValue: initialSelection)
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(selection: $selection)
        } detail: {
            detailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .navigationSplitViewStyle(.balanced)
    }

    @ViewBuilder
    private var detailView: some View {
        switch selection ?? .dashboard {
        case .dashboard:
            DashboardView()
        case .processManager:
            ProcessManagerView()
        case .portManager:
            PortManagerView()
        case .appUninstaller:
            AppUninstallerView()
        case .systemCleaner:
            SystemCleanerView()
        }
    }
}
