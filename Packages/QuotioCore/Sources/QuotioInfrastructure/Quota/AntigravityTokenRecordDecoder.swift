import Foundation
import QuotioDomain

/// Antigravity stores usage metadata as protobuf, separately from encrypted step payloads.
/// Field meanings are documented by independent read-only parsers (see
/// https://github.com/ColumbusLabs/QuotaKit/blob/main/docs/antigravity.md
/// and https://github.com/nocoo/pew/blob/main/docs/51-antigravity-support.md).
/// The format is not a Google public contract; unsupported records fail closed.
enum AntigravityTokenRecordDecoder {
    struct Usage: Equatable {
        let identifier: Data
        let counts: AntigravityTokenCounts
    }

    struct Step {
        let timestamp: Date
        let usage: Usage
    }

    enum DecodeError: Error { case malformed }

    static func step(_ data: Data) throws -> Step? {
        let fields = try Message(data, retaining: [1, 9])
        guard let usageData = try fields.bytes(9),
              let usage = try usage(usageData) else { return nil }
        guard let timestampData = try fields.bytes(1) else { throw DecodeError.malformed }
        let timestamp = try Message(timestampData, retaining: [1, 2])
        let seconds = try timestamp.integer(1)
        let nanos = try timestamp.integer(2) ?? 0
        guard let seconds, (1_577_836_800...4_102_444_800).contains(seconds), nanos < 1_000_000_000 else {
            throw DecodeError.malformed
        }
        return Step(
            timestamp: Date(timeIntervalSince1970: Double(seconds) + Double(nanos) / 1e9),
            usage: usage
        )
    }

    private static func usage(_ data: Data) throws -> Usage? {
        let fields = try Message(data, retaining: [2, 3, 4, 5, 7, 9, 10])
        let counts = try [2, 3, 4, 5, 9, 10].map { field -> Int64 in
            let value = try fields.integer(UInt64(field)) ?? 0
            guard value <= 1_000_000_000_000 else { throw DecodeError.malformed }
            return Int64(value)
        }
        guard counts[0...3].contains(where: { $0 != 0 }) else { return nil }
        // Field 3 is total output, including reasoning. Never add reasoning twice.
        guard counts[1] == counts[4] + counts[5],
              let identifier = try fields.bytes(7), !identifier.isEmpty, identifier.count <= 256 else {
            throw DecodeError.malformed
        }
        return Usage(identifier: identifier, counts: .init(
            input: counts[0], output: counts[1], cacheRead: counts[3], cacheWrite: counts[2]
        ))
    }

    private enum Value {
        case integer(UInt64)
        case bytes(Data)
        case skipped
    }

    private struct Message {
        private var fields: [UInt64: [Value]] = [:]

        init(_ data: Data, retaining: Set<UInt64>) throws {
            guard data.count <= 2_097_152 else { throw DecodeError.malformed }
            var cursor = Cursor(data)
            while !cursor.atEnd {
                let tag = try cursor.varint()
                let field = tag >> 3
                guard field > 0, field <= 536_870_911 else { throw DecodeError.malformed }
                let value: Value
                switch tag & 7 {
                case 0:
                    value = .integer(try cursor.varint())
                case 1:
                    try cursor.skip(8)
                    value = .skipped
                case 2:
                    let length = try cursor.varint()
                    guard length <= UInt64(data.count) else { throw DecodeError.malformed }
                    if retaining.contains(field) {
                        value = .bytes(try cursor.read(Int(length)))
                    } else {
                        try cursor.skip(Int(length))
                        value = .skipped
                    }
                case 5:
                    try cursor.skip(4)
                    value = .skipped
                default:
                    throw DecodeError.malformed
                }
                if retaining.contains(field) { fields[field, default: []].append(value) }
            }
        }

        func integer(_ field: UInt64) throws -> UInt64? {
            guard let values = fields[field] else { return nil }
            guard values.count == 1, case .integer(let value) = values[0] else { throw DecodeError.malformed }
            return value
        }

        func bytes(_ field: UInt64) throws -> Data? {
            guard let values = fields[field] else { return nil }
            guard values.count == 1, case .bytes(let value) = values[0] else { throw DecodeError.malformed }
            return value
        }

    }

    private struct Cursor {
        let data: Data
        var index = 0

        init(_ data: Data) { self.data = data }

        var atEnd: Bool { index == data.count }

        mutating func varint() throws -> UInt64 {
            var value: UInt64 = 0
            for offset in 0..<10 {
                guard index < data.count else { throw DecodeError.malformed }
                let byte = data[index]
                index += 1
                guard offset < 9 || byte <= 1 else { throw DecodeError.malformed }
                value |= UInt64(byte & 0x7f) << (offset * 7)
                if byte & 0x80 == 0 { return value }
            }
            throw DecodeError.malformed
        }

        mutating func skip(_ count: Int) throws {
            guard count >= 0, count <= data.count - index else { throw DecodeError.malformed }
            index += count
        }

        mutating func read(_ count: Int) throws -> Data {
            let start = index
            try skip(count)
            return data.subdata(in: start..<index)
        }
    }
}
