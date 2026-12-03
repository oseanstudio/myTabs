import Foundation
import XCTest
@testable import TabHop

final class LinkQueueTests: XCTestCase {
    func testLegacyAndTimestampedLinks() {
        let batch = Data("""
        https://example.com/old
        1761001000|https://example.com/post?a=1&b=2|First title | extra
        1761001001|https://example.com/post?a=1&b=2|Sent again
        """.utf8)
        let links = LinkQueue.parse(batch)
        XCTAssertEqual(links.map(\.display), ["example.com", "First title | extra", "Sent again"])
        XCTAssertEqual(links.last?.url.absoluteString, "https://example.com/post?a=1&b=2")
        XCTAssertNotEqual(links[1].id, links[2].id)
    }

    func testOnlyHTTPLinksAreDelivered() {
        let batch = Data("""
        1|file:///etc/passwd|Local
        2|itms-apps://example.com/|Other app
        3|https://|Missing host
        4|https://example.com/|Web
        """.utf8)
        XCTAssertEqual(LinkQueue.parse(batch).map(\.display), ["Web"])
    }

    func testReaderSkipsUnchangedSweepsAndReadsAppends() async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let reader = QueueFileReader()
        let absent = try await reader.read(path.path, evenIfUnchanged: false)
        XCTAssertNil(absent)

        try Data("https://example.com/first\n".utf8).write(to: path, options: .atomic)
        let initial = try await reader.read(path.path, evenIfUnchanged: false)
        XCTAssertEqual(initial?.count, 1)
        let unchanged = try await reader.read(path.path, evenIfUnchanged: false)
        XCTAssertNil(unchanged)

        let handle = try FileHandle(forWritingTo: path)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("https://example.com/second\n".utf8))
        try handle.close()
        let appended = try await reader.read(path.path, evenIfUnchanged: false)
        XCTAssertEqual(appended?.count, 2)
    }
}
