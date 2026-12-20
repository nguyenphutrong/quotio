import Foundation
import QuotioDomain
import SQLite3
import XCTest
@testable import QuotioInfrastructure

final class AntigravityTokenUsageReaderTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_728_000_000)

    func testReadsActualStepDayAndDoesNotDoubleCountReasoningOrCopies() async throws {
        let root = try createRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let other = root.appendingPathComponent("copy")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        let first = root.appendingPathComponent(UUID().uuidString + ".db")
        try createDatabase(first, events: [
            (1, 50, usage(id: "generation-a", input: 100, output: 30, cached: 40), start),
            (2, 80, usage(id: "generation-b", input: 200, output: 60, cached: 10), start.addingTimeInterval(86_400))
        ])
        try FileManager.default.copyItem(at: first, to: other.appendingPathComponent(first.lastPathComponent))
        let now = start.addingTimeInterval(86_400 * 2)
        let reader = LocalAntigravityTokenUsageReader(directories: [root, other], now: { now }, timeZone: { .gmt })
        let report = await reader.readTokenUsage()
        XCTAssertEqual(report.coverage, .available)
        XCTAssertEqual(report.days.count, 2)
        XCTAssertEqual(report.counts(on: start).total, 170)
        XCTAssertEqual(report.counts(on: start.addingTimeInterval(86_400)).total, 270)
        XCTAssertEqual(report.total.output, 90)
        XCTAssertEqual(report.total.cacheRead, 50)
        XCTAssertEqual(report.total.total, 440)
        XCTAssertEqual(report.peakDaily, 270)
        XCTAssertEqual(report.counts(lastDays: 2, relativeTo: now).total, 270)
        XCTAssertEqual(report.longestStreak, 2)
        XCTAssertEqual(report.currentStreak(relativeTo: now), 2)
        let repeatedReport = await reader.readTokenUsage()
        XCTAssertEqual(repeatedReport, report)
    }

    func testRejectsInconsistentOutputAndMissingGenerationTimestamp() async throws {
        let root = try createRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let db = root.appendingPathComponent(UUID().uuidString + ".db")
        try createDatabase(db, events: [
            (0, 50, usage(id: "valid", input: 100, output: 20, cached: 0), start),
            (1, 51, usage(id: "bad-output", input: 100, output: 20, cached: 0, inconsistent: true), start),
            (2, 52, usage(id: "undated", input: 100, output: 20, cached: 0), nil)
        ])
        let now = start.addingTimeInterval(60)
        let reader = LocalAntigravityTokenUsageReader(directories: [root], now: { now }, timeZone: { .gmt })
        let report = await reader.readTokenUsage()
        XCTAssertEqual(report.coverage, .partial)
        XCTAssertEqual(report.total.total, 120)
        XCTAssertEqual(report.days.count, 1)
    }

    func testConflictingDuplicateIsExcludedAndUnknownSchemaIsUnavailable() async throws {
        let root = try createRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let a = root.appendingPathComponent(UUID().uuidString + ".db")
        let b = root.appendingPathComponent(UUID().uuidString + ".db")
        try createDatabase(a, events: [(0, 1, usage(id: "same", input: 10, output: 20, cached: 0), start)])
        try createDatabase(b, events: [(1, 2, usage(id: "same", input: 20, output: 20, cached: 0), start)])
        let now = start.addingTimeInterval(60)
        let reader = LocalAntigravityTokenUsageReader(directories: [root], now: { now }, timeZone: { .gmt })
        let report = await reader.readTokenUsage()
        XCTAssertEqual(report.coverage, .partial)
        XCTAssertTrue(report.days.isEmpty)
        try FileManager.default.removeItem(at: a)
        try FileManager.default.removeItem(at: b)
        try createDatabase(a, version: 2, events: [])
        let unsupported = await reader.readTokenUsage()
        XCTAssertEqual(unsupported.coverage, .unavailable)
    }

    private func createRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private typealias FixtureEvent = (generation: Int64, step: Int64, usage: Data, time: Date?)

    private func createDatabase(_ url: URL, version: Int = 1, events: [FixtureEvent]) throws {
        var db: OpaquePointer?
        guard sqlite3_open(url.path, &db) == SQLITE_OK, let db else { throw FixtureError.sqlite }
        defer { sqlite3_close(db) }
        let schema = """
        PRAGMA user_version=\(version);
        CREATE TABLE steps (idx INTEGER PRIMARY KEY, metadata BLOB);
        CREATE TABLE gen_metadata (idx INTEGER PRIMARY KEY, data BLOB);
        """
        guard sqlite3_exec(db, schema, nil, nil, nil) == SQLITE_OK else { throw FixtureError.sqlite }

        for event in events {
            let timestamp = event.time.map { bytes(1, integer(1, UInt64($0.timeIntervalSince1970))) } ?? Data()
            let metadata = timestamp + bytes(9, event.usage)
            try insert(db, "INSERT INTO steps VALUES (?, ?)", event.step, metadata)
            let chatModel = bytes(4, event.usage)
            let generation = bytes(1, chatModel) + bytes(2, varint(UInt64(event.step)))
            try insert(db, "INSERT INTO gen_metadata VALUES (?, ?)", event.generation, generation)
        }
    }

    private func insert(_ db: OpaquePointer, _ sql: String, _ id: Int64, _ data: Data) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw FixtureError.sqlite
        }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int64(stmt, 1, id)
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        let result = data.withUnsafeBytes {
            sqlite3_bind_blob(stmt, 2, $0.baseAddress, Int32($0.count), transient)
        }
        guard result == SQLITE_OK, sqlite3_step(stmt) == SQLITE_DONE else { throw FixtureError.sqlite }
    }

    // Synthetic wire fixtures contain no real conversation content or identifiers.
    private func usage(id: String, input: UInt64, output: UInt64, cached: UInt64, inconsistent: Bool = false) -> Data {
        integer(1, 17) + integer(2, input) + integer(3, output)
            + integer(5, cached) + bytes(7, Data(id.utf8))
            + integer(9, output / 2) + integer(10, inconsistent ? 0 : output - output / 2)
    }

    private func integer(_ tag: UInt64, _ number: UInt64) -> Data {
        varint(tag << 3) + varint(number)
    }

    private func bytes(_ tag: UInt64, _ payload: Data) -> Data {
        varint((tag << 3) | 2) + varint(UInt64(payload.count)) + payload
    }

    private func varint(_ number: UInt64) -> Data {
        var value = number
        var result = Data()
        while value >= 128 {
            result.append(UInt8(truncatingIfNeeded: value) | 0x80)
            value >>= 7
        }
        result.append(UInt8(value))
        return result
    }

    private enum FixtureError: Error { case sqlite }
}
