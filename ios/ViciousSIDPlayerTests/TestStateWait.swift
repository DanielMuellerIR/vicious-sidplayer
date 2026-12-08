import Combine
import XCTest

@MainActor
func awaitState<P: Publisher>(
    _ publisher: P,
    timeout: TimeInterval = 6,
    file: StaticString = #filePath,
    line: UInt = #line,
    until matches: @escaping (P.Output) -> Bool
) async where P.Failure == Never {
    let reached = XCTestExpectation(description: "Erwarteter Zustand")
    let subscription = publisher.first(where: matches).sink { _ in reached.fulfill() }
    defer { subscription.cancel() }
    let result = await XCTWaiter.fulfillment(of: [reached], timeout: timeout)
    XCTAssertEqual(result, .completed, "Erwarteter Zustand wurde nicht erreicht.", file: file, line: line)
}
