import XCTest
@testable import Runner

final class RunnerTests: XCTestCase {
  func testIndependentStationKeys() {
    let first = Binding.randomKey()
    let second = Binding.randomKey()
    XCTAssertEqual(first.count, 32)
    XCTAssertNotEqual(Binding.name(first), Binding.name(second))
    XCTAssertTrue(Binding.parameters(first).includePeerToPeer)
  }

  func testKeychainRoundTrip() throws {
    let account = "test." + UUID().uuidString
    defer { try? Binding.save(nil, account) }
    let first = Binding.randomKey()
    try Binding.save(first, account)
    XCTAssertThrowsError(try Binding.save(Binding.randomKey(), account))
    XCTAssertEqual(try Binding.read(account), first)
    try Binding.save(nil, account)
    XCTAssertNil(try Binding.read(account))
  }
}
