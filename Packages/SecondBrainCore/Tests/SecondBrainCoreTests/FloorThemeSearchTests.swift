import XCTest
@testable import SecondBrainCore

/// The Floor Ready theme names shown in Settings › Display › Appearance can be searched for.
final class FloorThemeSearchTests: XCTestCase {
    private func titles(_ query: String) -> [String] { SettingsSearch.results(for: query).map(\.title) }

    func testThemeNamesFindAppearance() {
        XCTAssertEqual(titles("graphite").first, "Appearance")
        XCTAssertEqual(titles("concrete").first, "Appearance")
        XCTAssertEqual(titles("match iphone").first, "Appearance")
        XCTAssertEqual(titles("dark").first, "Appearance", "The old word still works")
    }
}
