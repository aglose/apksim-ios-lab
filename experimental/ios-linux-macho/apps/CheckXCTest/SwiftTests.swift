import XCTest
import Dispatch

private enum SampleError: Error { case example }

final class SwiftTests: XCTestCase {
  func testAssertions() throws {
    let object = NSObject()
    XCTAssert(true)
    XCTAssertTrue(true)
    XCTAssertFalse(false)
    XCTAssertNil(nil)
    XCTAssertNotNil(object)
    XCTAssertIdentical(object, object)
    XCTAssertNotIdentical(object, NSObject())
    XCTAssertEqual("word", "word")
    XCTAssertEqual(2.1, 2.11, accuracy: 0.02)
    XCTAssertNotEqual(1, 2)
    XCTAssertGreaterThan(3, 2)
    XCTAssertGreaterThanOrEqual(2, 2)
    XCTAssertLessThan(1, 3)
    XCTAssertLessThanOrEqual(1, 1)
    func fail() throws { throw SampleError.example }
    XCTAssertThrowsError(try fail()) { XCTAssertTrue($0 is SampleError) }
    XCTAssertNoThrow(try XCTUnwrap(Int("7")))
    let number = try XCTUnwrap(Int("8"))
    XCTAssertEqual(number, 8)
    try XCTSkipUnless(true)
    let sent = expectation(description: "callback")
    DispatchQueue.main.async { sent.fulfill() }
    wait(for: [sent], timeout: 2)
  }
  func testSkip() throws { try XCTSkipIf(true, "Swift skip") }

  func testAsync() async {
    let sent = expectation(description: "async callback")
    DispatchQueue.main.async { sent.fulfill() }
    await fulfillment(of: [sent], timeout: 2)
  }
}

final class SwiftFailureTests: XCTestCase {
  func testFailure() { XCTAssertEqual(2, 3, "Swift mismatch") }
  func testUnwrap() throws { _ = try XCTUnwrap(Int("bad")) }
  func testAsyncThrows() async throws { throw SampleError.example }
}
