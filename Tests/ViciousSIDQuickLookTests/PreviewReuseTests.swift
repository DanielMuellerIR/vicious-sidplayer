import XCTest
import ViciousSIDTestSupport
@testable import ViciousSIDQuickLook

@MainActor
final class PreviewReuseTests: XCTestCase {
    func testPreparingTwoFilesOnTheSameControllerReplacesBindingsAndUsesFilename() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = directory.appendingPathComponent("First.sid")
        let second = directory.appendingPathComponent("Second tune.sid")
        try makeSID(title: "Header title").write(to: first)
        try makeSID(title: "").write(to: second)

        let controller = PreviewViewController()
        controller.loadView()
        defer { controller.viewWillDisappear() }
        try await controller.preparePreviewOfFile(at: first)
        XCTAssertEqual(controller.displayedTitle, "Header title")
        XCTAssertEqual(controller.cancellables.count, 3)

        try await controller.preparePreviewOfFile(at: second)
        XCTAssertEqual(controller.displayedTitle, "Second tune")
        XCTAssertEqual(controller.cancellables.count, 3)

        do {
            try await controller.preparePreviewOfFile(at: directory.appendingPathComponent("Missing.sid"))
            XCTFail("Missing file did not fail")
        } catch {
            XCTAssertTrue(controller.cancellables.isEmpty)
            XCTAssertFalse(controller.coordinator.isPlaying)
        }

        try await controller.preparePreviewOfFile(at: second)
        try XCTSkipUnless(controller.coordinator.isPlaying, "Kein Audioausgabegerät für die Schließprüfung")
        controller.viewWillDisappear()
        XCTAssertTrue(controller.cancellables.isEmpty)
        XCTAssertFalse(controller.coordinator.isPlaying)
    }

    private func makeSID(title: String) -> Data {
        SIDFixtureBuilder.psid(playAddress: 0x1000, title: title, program: [0x60])
    }
}
