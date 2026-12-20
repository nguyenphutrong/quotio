import Foundation
import QuotioApplication
import QuotioDomain
import SQLite3

/// Reads only numeric usage metadata and its generation timestamp from the
/// local conversation databases. It never reads step_payload, auth files or text.
public actor LocalAntigravityTokenUsageReader: AntigravityTokenUsageReading {
    private struct Event: Equatable {
        let timestamp: Date
        let counts: AntigravityTokenCounts
    }

    private struct Scan {
        var events: [Data: Event] = [:]
        var conflicts: Set<Data> = []
        var partial = false

        mutating func insert(id: Data, event: Event) {
            guard !conflicts.contains(id) else { return }
            if let existing = events[id], existing != event {
                events.removeValue(forKey: id)
                conflicts.insert(id)
                partial = true
            } else {
                events[id] = event
            }
        }

        mutating func merge(_ other: Scan) {
            partial = partial || other.partial
            for id in other.conflicts {
                events.removeValue(forKey: id)
                conflicts.insert(id)
            }
            for (id, event) in other.events { insert(id: id, event: event) }
        }
    }

    private struct FileSignature: Equatable {
        let size: Int
        let modified: Date
        let identifier: String?
    }

    private struct Signature: Equatable {
        let main: FileSignature
        let wal: FileSignature?
    }

    private struct CacheEntry {
        let signature: Signature
        let scan: Scan
    }

    private enum ReadError: Error { case unavailable }
    private let directories: [URL]
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone
    private var cache: [URL: CacheEntry] = [:]

    public init(
        directories: [URL] = ["antigravity", "antigravity-cli", "antigravity-ide"].map {
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".gemini", isDirectory: true)
                .appendingPathComponent($0, isDirectory: true)
                .appendingPathComponent("conversations", isDirectory: true)
        },
        now: @escaping @Sendable () -> Date = Date.init,
        timeZone: @escaping @Sendable () -> TimeZone = { .current }
    ) {
        self.directories = directories
        self.now = now
        self.timeZone = timeZone
    }

    public func readTokenUsage() async -> AntigravityTokenUsageReport {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone()
        let deadline = ProcessInfo.processInfo.systemUptime + 20
        var aggregate = Scan()
        var candidates: Set<URL> = []
        var recognizedDirectory = false
        for root in directories {
            guard FileManager.default.fileExists(atPath: root.path) else { continue }
            do {
                let values = try root.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values.isDirectory == true, values.isSymbolicLink != true else {
                    aggregate.partial = true
                    continue
                }
                recognizedDirectory = true
                for url in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
                where url.pathExtension == "db" && UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil {
                    // Preserve the filesystem URL: standardizing /private/var to\n                    // /var introduces a symlink that SQLite NOFOLLOW rejects.
                    candidates.insert(url)
                }
            } catch {
                aggregate.partial = true
            }
        }

        cache = cache.filter { candidates.contains($0.key) }
        var readable = 0
        for url in candidates.sorted(by: { $0.path < $1.path }).prefix(1_000) {
            guard !Task.isCancelled, ProcessInfo.processInfo.systemUptime < deadline else {
                aggregate.partial = true
                break
            }
            guard let initial = signature(url) else {
                aggregate.partial = true
                continue
            }
            if let entry = cache[url], entry.signature == initial {
                aggregate.merge(entry.scan)
                readable += 1
                continue
            }
            do {
                let scan = try read(url, signature: initial, deadline: deadline)
                if signature(url) == initial { cache[url] = CacheEntry(signature: initial, scan: scan) }
                aggregate.merge(scan)
                readable += 1
            } catch {
                aggregate.partial = true
            }
            if aggregate.events.count > 1_000_000 {
                // Avoid publishing an overflowing or unbounded truncated aggregate.
                return .init(days: [], coverage: .unavailable, asOf: now(), calendar: calendar)
            }
        }
        if candidates.count > 1_000 { aggregate.partial = true }

        let asOf = now()
        var days: [Date: AntigravityTokenCounts] = [:]
        for event in aggregate.events.values {
            guard event.timestamp <= asOf else {
                aggregate.partial = true
                continue
            }
            let date = calendar.startOfDay(for: event.timestamp)
            days[date, default: .init()] = days[date, default: .init()] + event.counts
        }
        let coverage: AntigravityTokenUsageReport.Coverage
        if !recognizedDirectory || (!candidates.isEmpty && readable == 0) {
            coverage = .unavailable
        } else if aggregate.partial {
            coverage = .partial
        } else {
            coverage = .available
        }
        return .init(
            days: days.map { .init(date: $0.key, counts: $0.value) },
            coverage: coverage, asOf: asOf, calendar: calendar
        )
    }

    private func fileSignature(_ url: URL) -> FileSignature? {
        guard let values = try? URL(fileURLWithPath: url.path).resourceValues(forKeys: [
            .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey, .fileResourceIdentifierKey
        ]), values.isRegularFile == true, values.isSymbolicLink != true,
            let size = values.fileSize, let modified = values.contentModificationDate else { return nil }
        return FileSignature(size: size, modified: modified, identifier: values.fileResourceIdentifier.map { String(describing: $0) })
    }

    private func signature(_ url: URL) -> Signature? {
        guard let main = fileSignature(url) else { return nil }
        let wal = URL(fileURLWithPath: url.path + "-wal")
        let walSignature = fileSignature(wal)
        if FileManager.default.fileExists(atPath: wal.path), walSignature == nil { return nil }
        return Signature(main: main, wal: walSignature)
    }

    private func read(_ url: URL, signature initial: Signature, deadline: TimeInterval) throws -> Scan {
        // A cleanly closed WAL database may not have its sidecars. The immutable
        // fallback is safe only when no WAL exists and the file remains unchanged.
        if initial.wal == nil {
            guard signature(url) == initial else { throw ReadError.unavailable }
            let result = try readDatabase(uri: url.absoluteString + "?mode=ro&immutable=1", deadline: deadline)
            guard signature(url) == initial else { throw ReadError.unavailable }
            return result
        }
        // Do not open a live WAL without its shared-memory sidecar: SQLite
        // could otherwise create that file even for a read-only connection.
        guard fileSignature(URL(fileURLWithPath: url.path + "-shm")) != nil else {
            throw ReadError.unavailable
        }
        return try readDatabase(uri: url.absoluteString + "?mode=ro", deadline: deadline)
    }

    private func readDatabase(uri: String, deadline: TimeInterval) throws -> Scan {
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOFOLLOW
        guard sqlite3_open_v2(uri, &db, flags, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            throw ReadError.unavailable
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 100)
        guard sqlite3_exec(db, "PRAGMA query_only=ON; PRAGMA trusted_schema=OFF; BEGIN", nil, nil, nil) == SQLITE_OK else {
            throw ReadError.unavailable
        }
        defer { sqlite3_exec(db, "ROLLBACK", nil, nil, nil) }

        var version: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA user_version", -1, &version, nil) == SQLITE_OK, let version else {
            if let version { sqlite3_finalize(version) }
            throw ReadError.unavailable
        }
        let supported = sqlite3_step(version) == SQLITE_ROW && sqlite3_column_int(version, 0) == 1
        sqlite3_finalize(version)
        guard supported else { throw ReadError.unavailable }

        do {
            var statement: OpaquePointer?
            let sql = "SELECT type, sql FROM sqlite_master WHERE name = 'steps'"
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
                if let statement { sqlite3_finalize(statement) }
                throw ReadError.unavailable
            }
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_ROW,
                  let type = sqlite3_column_text(statement, 0), String(cString: type) == "table",
                  let schema = sqlite3_column_text(statement, 1),
                  !String(cString: schema).uppercased().hasPrefix("CREATE VIRTUAL TABLE") else {
                throw ReadError.unavailable
            }
        }

        var result = Scan()
        // Step metadata includes the usage ID, validated counters and its
        // wall-clock timestamp in the same record. Counting gen_metadata as
        // well would duplicate calls and can load large request metadata.
        try rows(db, sql: "SELECT idx, metadata FROM steps WHERE metadata IS NOT NULL", deadline: deadline) { _, data in
            do {
                guard let step = try AntigravityTokenRecordDecoder.step(data) else { return }
                result.insert(id: step.usage.identifier, event: .init(
                    timestamp: step.timestamp, counts: step.usage.counts
                ))
            } catch {
                result.partial = true
            }
        }
        return result
    }

    private func rows(_ db: OpaquePointer, sql: String, deadline: TimeInterval, visit: (Int64, Data) -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            if let statement { sqlite3_finalize(statement) }
            throw ReadError.unavailable
        }
        defer { sqlite3_finalize(statement) }
        var count = 0
        while true {
            guard !Task.isCancelled, count < 200_000, ProcessInfo.processInfo.systemUptime < deadline else {
                throw ReadError.unavailable
            }
            let status = sqlite3_step(statement)
            if status == SQLITE_DONE { return }
            guard status == SQLITE_ROW, sqlite3_column_type(statement, 0) == SQLITE_INTEGER,
                  sqlite3_column_type(statement, 1) == SQLITE_BLOB else { throw ReadError.unavailable }
            let size = Int(sqlite3_column_bytes(statement, 1))
            guard size <= 2_097_152 else { throw ReadError.unavailable }
            let data: Data
            if size == 0 {
                data = Data()
            } else {
                guard let bytes = sqlite3_column_blob(statement, 1) else { throw ReadError.unavailable }
                data = Data(bytes: bytes, count: size)
            }
            visit(sqlite3_column_int64(statement, 0), data)
            count += 1
        }
    }
}
