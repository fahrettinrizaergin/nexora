import XCTest
@testable import Nexora

final class CleanerSearchTests: XCTestCase {
    private func item(
        name: String,
        path: String,
        category: CleanerCategory = .userCache,
        inUse: Bool = false
    ) -> CleanableItem {
        CleanableItem(
            url: URL(fileURLWithPath: path),
            name: name,
            size: 1_024,
            fileCount: 3,
            lastModified: nil,
            category: category,
            isDirectory: true,
            isInUse: inUse,
            isSystemRelated: false,
            note: nil
        )
    }

    func testEmptyQueryMatchesEverything() {
        let candidate = item(name: "Homebrew", path: "/Users/tester/Library/Caches/Homebrew")
        XCTAssertTrue(SystemCleanerViewModel.matches(candidate, query: ""))
        XCTAssertTrue(SystemCleanerViewModel.matches(candidate, query: "   "))
    }

    func testNameMatchIsCaseInsensitive() {
        let candidate = item(name: "Homebrew", path: "/Users/tester/Library/Caches/Homebrew")
        XCTAssertTrue(SystemCleanerViewModel.matches(candidate, query: "homebrew"))
        XCTAssertTrue(SystemCleanerViewModel.matches(candidate, query: "BREW"))
    }

    func testPathMatch() {
        let candidate = item(name: "pip", path: "/Users/tester/Library/Caches/pip")
        XCTAssertTrue(SystemCleanerViewModel.matches(candidate, query: "Library/Caches"))
        XCTAssertFalse(SystemCleanerViewModel.matches(candidate, query: "Containers"))
    }

    func testCategoryMatch() {
        let candidate = item(name: "A52A6A6C", path: "/tmp/A52A6A6C", category: .tempFiles)
        XCTAssertTrue(SystemCleanerViewModel.matches(candidate, query: "geçici"))
    }

    func testNoMatch() {
        let candidate = item(name: "Google", path: "/Users/tester/Library/Caches/Google")
        XCTAssertFalse(SystemCleanerViewModel.matches(candidate, query: "brave"))
    }

    @MainActor
    func testVisibleItemsFilterBySearchAndCategory() {
        let viewModel = SystemCleanerViewModel()
        // Tarama yapılmadan görünür liste boş olmalı.
        XCTAssertTrue(viewModel.visibleItems.isEmpty)
        XCTAssertFalse(viewModel.hasSearchQuery)
        viewModel.searchText = "  brew "
        XCTAssertTrue(viewModel.hasSearchQuery)
    }
}
