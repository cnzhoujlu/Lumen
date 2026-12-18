import Foundation
import Compression

enum StudyBuddyArchiveError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let value): return value
        }
    }
}

/// Minimal ZIP reader for `.studybuddyf` / `.studybuddyq` archives.
///
/// Supports stored and deflated entries only. ZIP64, encryption, multi-disk
/// archives and path traversal are rejected instead of guessed at, matching the
/// desktop reader.
struct StudyBuddyZipArchive {
    let entries: [String: Data]

    static let maxEntries = 2000
    static let maxEntrySize = 30 * 1024 * 1024
    static let maxTotalSize = 180 * 1024 * 1024

    init(data: Data) throws {
        guard let eocd = Self.findEndOfCentralDirectory(data) else {
            throw StudyBuddyArchiveError.message("不是有效的 ZIP 压缩包")
        }
        guard let diskNumber = Self.u16(data, eocd + 4),
              let centralDisk = Self.u16(data, eocd + 6),
              let entriesOnDisk = Self.u16(data, eocd + 8),
              let totalEntries = Self.u16(data, eocd + 10),
              let centralSize = Self.u32(data, eocd + 12),
              let centralOffset = Self.u32(data, eocd + 16) else {
            throw StudyBuddyArchiveError.message("ZIP 结尾记录损坏")
        }
        guard diskNumber == 0, centralDisk == 0, entriesOnDisk == totalEntries else {
            throw StudyBuddyArchiveError.message("不支持分卷 ZIP 压缩包")
        }
        guard totalEntries != 0xffff, centralOffset != 0xffffffff, centralSize != 0xffffffff else {
            throw StudyBuddyArchiveError.message("不支持 ZIP64 压缩包，请用普通 ZIP 重新打包")
        }
        guard totalEntries > 0 else {
            throw StudyBuddyArchiveError.message("ZIP 压缩包是空的")
        }
        guard totalEntries <= Self.maxEntries else {
            throw StudyBuddyArchiveError.message("ZIP 内文件数量超过上限（最多 \(Self.maxEntries) 个）")
        }
        guard centralOffset + centralSize <= data.count else {
            throw StudyBuddyArchiveError.message("ZIP 中央目录损坏")
        }

        var result: [String: Data] = [:]
        var position = centralOffset
        var totalUncompressed = 0

        for _ in 0..<totalEntries {
            guard position + 46 <= data.count,
                  Self.u32(data, position) == 0x02014b50,
                  let flags = Self.u16(data, position + 8),
                  let method = Self.u16(data, position + 10),
                  let expectedCRC = Self.u32(data, position + 16),
                  let compressedSize = Self.u32(data, position + 20),
                  let uncompressedSize = Self.u32(data, position + 24),
                  let nameLength = Self.u16(data, position + 28),
                  let extraLength = Self.u16(data, position + 30),
                  let commentLength = Self.u16(data, position + 32),
                  let localHeaderOffset = Self.u32(data, position + 42) else {
                throw StudyBuddyArchiveError.message("ZIP 中央目录条目损坏")
            }
            let nameStart = position + 46
            let nameEnd = nameStart + nameLength
            guard nameEnd + extraLength + commentLength <= data.count else {
                throw StudyBuddyArchiveError.message("ZIP 中央目录条目损坏")
            }
            guard flags & 0x0001 == 0, flags & 0x0040 == 0 else {
                throw StudyBuddyArchiveError.message("不支持加密的 ZIP 压缩包")
            }
            guard compressedSize != 0xffffffff, uncompressedSize != 0xffffffff, localHeaderOffset != 0xffffffff else {
                throw StudyBuddyArchiveError.message("不支持 ZIP64 压缩包，请用普通 ZIP 重新打包")
            }
            guard method == 0 || method == 8 else {
                throw StudyBuddyArchiveError.message("ZIP 使用了不支持的压缩方式")
            }
            guard uncompressedSize <= Self.maxEntrySize else {
                throw StudyBuddyArchiveError.message("ZIP 内单个文件过大")
            }
            totalUncompressed += uncompressedSize
            guard totalUncompressed <= Self.maxTotalSize else {
                throw StudyBuddyArchiveError.message("ZIP 解压后的总大小超过上限")
            }

            let nameData = data.subdata(in: nameStart..<nameEnd)
            guard let rawName = String(data: nameData, encoding: .utf8) else {
                throw StudyBuddyArchiveError.message("ZIP 包含无法识别的文件名")
            }
            guard let normalizedName = Self.normalizePath(rawName) else {
                throw StudyBuddyArchiveError.message("ZIP 包含不安全的文件路径")
            }
            position = nameEnd + extraLength + commentLength
            if rawName.hasSuffix("/") { continue }
            guard result[normalizedName] == nil else {
                throw StudyBuddyArchiveError.message("ZIP 包含重复的文件路径")
            }

            guard localHeaderOffset + 30 <= data.count,
                  Self.u32(data, localHeaderOffset) == 0x04034b50,
                  let localFlags = Self.u16(data, localHeaderOffset + 6),
                  let localNameLength = Self.u16(data, localHeaderOffset + 26),
                  let localExtraLength = Self.u16(data, localHeaderOffset + 28) else {
                throw StudyBuddyArchiveError.message("ZIP 本地文件头损坏")
            }
            guard localFlags & 0x0001 == 0, localFlags & 0x0040 == 0 else {
                throw StudyBuddyArchiveError.message("不支持加密的 ZIP 压缩包")
            }
            let dataStart = localHeaderOffset + 30 + localNameLength + localExtraLength
            guard dataStart + compressedSize <= data.count else {
                throw StudyBuddyArchiveError.message("ZIP 文件数据不完整")
            }
            let compressed = data.subdata(in: dataStart..<(dataStart + compressedSize))

            let unpacked: Data
            if method == 0 {
                unpacked = compressed
            } else {
                unpacked = try Self.inflate(compressed, expectedSize: uncompressedSize)
            }
            guard unpacked.count == uncompressedSize else {
                throw StudyBuddyArchiveError.message("ZIP 文件大小校验失败")
            }
            guard Self.crc32(unpacked) == expectedCRC else {
                throw StudyBuddyArchiveError.message("ZIP 文件 CRC 校验失败")
            }
            result[normalizedName] = unpacked
        }
        entries = result
    }

    private static func findEndOfCentralDirectory(_ data: Data) -> Int? {
        guard data.count >= 22 else { return nil }
        let minimum = max(0, data.count - 22 - 0xffff)
        var offset = data.count - 22
        while offset >= minimum {
            if u32(data, offset) == 0x06054b50,
               let commentLength = u16(data, offset + 20),
               offset + 22 + commentLength <= data.count {
                return offset
            }
            offset -= 1
        }
        return nil
    }

    private static func normalizePath(_ value: String) -> String? {
        let slashed = value.replacingOccurrences(of: "\\", with: "/")
        guard !slashed.isEmpty, !slashed.contains("\0") else { return nil }
        guard !slashed.hasPrefix("/") else {
            return nil
        }
        var parts: [String] = []
        for part in slashed.split(separator: "/", omittingEmptySubsequences: true) {
            if part == "." { continue }
            if part == ".." { return nil }
            parts.append(String(part))
        }
        return parts.isEmpty ? nil : parts.joined(separator: "/")
    }

    private static func inflate(_ source: Data, expectedSize: Int) throws -> Data {
        guard expectedSize > 0 else { return Data() }
        guard !source.isEmpty else {
            throw StudyBuddyArchiveError.message("ZIP 文件解压失败")
        }
        var destination = Data(count: expectedSize)
        let decoded = destination.withUnsafeMutableBytes { destinationBytes -> Int in
            source.withUnsafeBytes { sourceBytes -> Int in
                guard let destinationPointer = destinationBytes.bindMemory(to: UInt8.self).baseAddress,
                      let sourcePointer = sourceBytes.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(
                    destinationPointer,
                    destinationBytes.count,
                    sourcePointer,
                    sourceBytes.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }
        }
        guard decoded == expectedSize else {
            throw StudyBuddyArchiveError.message("ZIP 文件解压失败")
        }
        return destination
    }

    private static func u16(_ data: Data, _ offset: Int) -> Int? {
        guard offset >= 0, offset + 2 <= data.count else { return nil }
        return Int(data[offset]) | (Int(data[offset + 1]) << 8)
    }

    private static func u32(_ data: Data, _ offset: Int) -> Int? {
        guard offset >= 0, offset + 4 <= data.count else { return nil }
        return Int(data[offset])
            | (Int(data[offset + 1]) << 8)
            | (Int(data[offset + 2]) << 16)
            | (Int(data[offset + 3]) << 24)
    }

    private static let crcTable: [UInt32] = {
        (0..<256).map { index in
            var value = UInt32(index)
            for _ in 0..<8 {
                value = (value & 1) == 1 ? 0xedb88320 ^ (value >> 1) : value >> 1
            }
            return value
        }
    }()

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffffffff
        for byte in data {
            crc = crcTable[Int((crc ^ UInt32(byte)) & 0xff)] ^ (crc >> 8)
        }
        return crc ^ 0xffffffff
    }
}
