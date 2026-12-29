import Foundation

enum ArchiveError: LocalizedError {
    case truncated(String)
    case unsupported(String)
    case corrupt(String)
    case unsafePath(String)
    case duplicatePath(String)
    case limitExceeded(String)

    var errorDescription: String? {
        switch self {
        case .truncated(let value): return "Truncated archive: \(value)"
        case .unsupported(let value): return "Unsupported archive feature: \(value)"
        case .corrupt(let value): return "Corrupt archive: \(value)"
        case .unsafePath(let value): return "Unsafe archive path rejected: \(value)"
        case .duplicatePath(let value): return "Duplicate archive path: \(value)"
        case .limitExceeded(let value): return "Archive limit exceeded: \(value)"
        }
    }
}

struct TarLimits: Sendable {
    var maximumEntries = 4096
    var maximumTotalBytes = 128 * 1024 * 1024
    var maximumFileBytes = 48 * 1024 * 1024
    var maximumPathBytes = 512
}

struct TarEntry: Hashable, Sendable {
    enum Kind: Sendable { case file, directory }
    let path: String
    let kind: Kind
    let mode: UInt32
    let data: Data

    var isFile: Bool { kind == .file }
    var isDirectory: Bool { kind == .directory }
    var isExecutable: Bool { mode & 0o111 != 0 }
    var hasShebang: Bool { data.starts(with: Array("#!".utf8)) }
}

enum TarExtractor {
    static func detectCompression(_ data: Data) -> SLCoalescedCompression { SLDetectCompression(data) }

    static func decompress(_ data: Data, limits: TarLimits) throws -> Data {
        let kind = SLDetectCompression(data)
        if kind == .zstd { throw ArchiveError.unsupported("zstd compression") }
        if kind == .xz { throw ArchiveError.unsupported("xz compression") }
        guard let expanded = SLDecompressData(data, kind, UInt(limits.maximumTotalBytes)) else {
            throw ArchiveError.corrupt("compression stream or expanded-size limit")
        }
        return expanded
    }

    static func parse(_ data: Data, limits: TarLimits = TarLimits()) throws -> [TarEntry] {
        guard data.count >= 512 else { throw ArchiveError.truncated("tar header") }
        var offset = 0
        var entries: [TarEntry] = []
        var paths = Set<String>()
        var filePaths = Set<String>()
        var total: Int = 0
        var pax: [String: String] = [:]
        var gnuLongName: String?
        var zeroBlocks = 0

        func field(_ start: Int, _ length: Int) -> [UInt8] {
            Array(data[(data.startIndex + start)..<(data.startIndex + start + length)])
        }
        func stringField(_ start: Int, _ length: Int) -> String {
            let bytes = Array(field(start, length)).prefix(while: { $0 != 0 })
            return String(bytes: bytes, encoding: .utf8) ?? ""
        }
        func number(_ start: Int, _ length: Int) throws -> UInt64 {
            let bytes = Array(field(start, length))
            if let first = bytes.first, first & 0x80 != 0 {
                // GNU base-256 (positive values only in a package archive).
                guard first == 0x80 else { throw ArchiveError.unsupported("negative base-256 tar number") }
                var value: UInt64 = 0
                for byte in bytes.dropFirst() {
                    guard value <= (UInt64.max >> 8) else { throw ArchiveError.limitExceeded("tar number overflow") }
                    value = (value << 8) | UInt64(byte)
                }
                return value
            }
            let text = String(bytes: bytes, encoding: .ascii)?.trimmingCharacters(in: CharacterSet(charactersIn: " \t\u{0}")) ?? ""
            if text.isEmpty { return 0 }
            guard let value = UInt64(text, radix: 8) else { throw ArchiveError.corrupt("invalid octal field") }
            return value
        }

        while offset + 512 <= data.count {
            let headerOffset = offset
            let header = data.subdata(in: headerOffset..<(headerOffset + 512))
            if header.allSatisfy({ $0 == 0 }) {
                zeroBlocks += 1
                offset += 512
                if zeroBlocks >= 2 { break }
                continue
            }
            zeroBlocks = 0
            let storedChecksum = try number(headerOffset + 148, 8)
            var unsignedSum: UInt64 = 0
            var signedSum: Int64 = 0
            for i in 0..<512 {
                let value = i >= 148 && i < 156 ? 32 : UInt64(header[header.startIndex + i])
                unsignedSum += value
                signedSum += i >= 148 && i < 156 ? 32 : Int64(Int8(bitPattern: header[header.startIndex + i]))
            }
            guard storedChecksum == unsignedSum || storedChecksum == UInt64(bitPattern: signedSum) else {
                throw ArchiveError.corrupt("tar header checksum mismatch")
            }
            let sizeValue = try number(headerOffset + 124, 12)
            guard sizeValue <= UInt64(Int.max) else { throw ArchiveError.limitExceeded("tar member size") }
            let size = Int(sizeValue)
            let dataStart = headerOffset + 512
            guard size <= data.count - dataStart else { throw ArchiveError.truncated("tar member body") }
            let type = stringField(headerOffset + 156, 1).first ?? "0"
            let padded = (size + 511) & ~511
            guard padded >= size, padded <= data.count - dataStart else { throw ArchiveError.truncated("tar member padding") }
            let body = data.subdata(in: dataStart..<(dataStart + size))
            offset = dataStart + padded

            if type == "x" { pax.merge(try parsePAX(body), uniquingKeysWith: { _, new in new }); continue }
            if type == "g" { continue }
            if type == "L" {
                gnuLongName = String(data: body.prefix(while: { $0 != 0 }), encoding: .utf8)
                continue
            }
            if type == "K" { continue } // links are rejected below

            var rawName = stringField(headerOffset + 0, 100)
            let magic = stringField(headerOffset + 257, 6)
            if magic.hasPrefix("ustar") {
                let prefix = stringField(headerOffset + 345, 155)
                if !prefix.isEmpty { rawName = prefix + "/" + rawName }
            }
            if let long = gnuLongName { rawName = long; gnuLongName = nil }
            if let paxPath = pax["path"] { rawName = paxPath }
            if let paxSize = pax["size"], let parsed = Int(paxSize), parsed != size {
                throw ArchiveError.unsupported("PAX size override")
            }
            pax.removeAll()

            if type == "1" || type == "2" || type == "3" || type == "4" || type == "6" {
                throw ArchiveError.unsupported("links, devices, and FIFOs in package payloads")
            }
            let kind: TarEntry.Kind
            if type == "5" {
                kind = .directory
            } else if type == "0" || type == "\0" || type == "7" {
                kind = .file
            } else {
                throw ArchiveError.unsupported("tar type '\(type)'")
            }
            let path = try safePath(rawName)
            guard path.utf8.count <= limits.maximumPathBytes else { throw ArchiveError.limitExceeded("path length") }
            guard paths.insert(path).inserted else { throw ArchiveError.duplicatePath(path) }
            let mode = UInt32(try number(headerOffset + 100, 8) & 0xFFF)
            if kind == .file {
                guard size <= limits.maximumFileBytes else { throw ArchiveError.limitExceeded("single file size") }
                total += size
                guard total <= limits.maximumTotalBytes else { throw ArchiveError.limitExceeded("total expanded size") }
                filePaths.insert(path)
            }
            entries.append(TarEntry(path: path, kind: kind, mode: mode, data: kind == .file ? body : Data()))
            guard entries.count <= limits.maximumEntries else { throw ArchiveError.limitExceeded("entry count") }
        }
        guard !entries.isEmpty else { throw ArchiveError.corrupt("empty tar archive") }
        for file in filePaths {
            let components = file.split(separator: "/")
            guard components.count > 1 else { continue }
            var prefix = ""
            for component in components.dropLast() {
                prefix += (prefix.isEmpty ? "" : "/") + component
                if filePaths.contains(prefix) { throw ArchiveError.corrupt("file is also used as a directory: \(prefix)") }
            }
        }
        return entries
    }

    private static func safePath(_ raw: String) throws -> String {
        guard !raw.isEmpty, !raw.hasPrefix("/"), !raw.contains("\\"), !raw.contains("\0") else {
            throw ArchiveError.unsafePath(raw)
        }
        var components: [String] = []
        for component in raw.split(separator: "/", omittingEmptySubsequences: true) {
            if component == "." { continue }
            if component == ".." { throw ArchiveError.unsafePath(raw) }
            guard !component.isEmpty else { continue }
            components.append(String(component))
        }
        guard !components.isEmpty else { throw ArchiveError.unsafePath(raw) }
        return components.joined(separator: "/")
    }

    private static func parsePAX(_ data: Data) throws -> [String: String] {
        var result: [String: String] = [:]
        var index = data.startIndex
        while index < data.endIndex {
            guard let space = data[index...].firstIndex(of: 0x20),
                  let length = Int(String(decoding: data[index..<space], as: UTF8.self)),
                  length > 0, index + length <= data.endIndex else {
                throw ArchiveError.corrupt("invalid PAX record")
            }
            let record = data[(space + 1)..<(index + length)]
            guard let equals = record.firstIndex(of: 0x3D) else { throw ArchiveError.corrupt("PAX record without '='") }
            let key = String(decoding: record[..<equals], as: UTF8.self)
            var valueBytes = record[record.index(after: equals)...]
            if valueBytes.last == 0x0A { valueBytes = valueBytes.dropLast() }
            result[key] = String(decoding: valueBytes, as: UTF8.self)
            index += length
        }
        return result
    }

    /// Corrupt or unsafe archives are fully parsed before the first byte is
    /// written, so a rejected payload never leaves partial files behind.
    static func extract(_ entries: [TarEntry], to destination: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        let root = destination.standardizedFileURL
        for entry in entries where entry.isDirectory {
            let target = root.appendingPathComponent(entry.path, isDirectory: true).standardizedFileURL
            guard target.path.hasPrefix(root.path + "/") else { throw ArchiveError.unsafePath(entry.path) }
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
        }
        for entry in entries where entry.isFile {
            let target = root.appendingPathComponent(entry.path).standardizedFileURL
            guard target.path.hasPrefix(root.path + "/") else { throw ArchiveError.unsafePath(entry.path) }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try entry.data.write(to: target, options: [.atomic, .completeFileProtectionUnlessOpen])
        }
    }
}

struct DebArchive {
    let members: [String: Data]
    let controlFields: [String: String]
    let controlFiles: [String: Data]
    let dataEntries: [TarEntry]
    let dataArchiveName: String

    static func read(_ deb: Data, limits: TarLimits = TarLimits()) throws -> DebArchive {
        let members = try ArArchive.parse(deb)
        guard members["debian-binary"] != nil else { throw ArchiveError.corrupt("missing debian-binary") }
        guard let dataName = members.keys.first(where: { $0.hasPrefix("data.tar") }),
              let dataMember = members[dataName] else { throw ArchiveError.corrupt("missing data.tar member") }
        guard let controlName = members.keys.first(where: { $0.hasPrefix("control.tar") }),
              let controlMember = members[controlName] else { throw ArchiveError.corrupt("missing control.tar member") }
        let controlTar = try TarExtractor.decompress(controlMember, limits: limits)
        let controlEntries = try TarExtractor.parse(controlTar, limits: limits)
        guard let controlData = controlEntries.first(where: { $0.path == "control" || $0.path == "./control" || $0.path.hasSuffix("/control") })?.data else {
            throw ArchiveError.corrupt("control archive has no control file")
        }
        let controlText = String(decoding: controlData, as: UTF8.self)
        let controlFields = parseControl(controlText)
        let dataTar = try TarExtractor.decompress(dataMember, limits: limits)
        let dataEntries = try TarExtractor.parse(dataTar, limits: limits)
        var controlFiles: [String: Data] = [:]
        for entry in controlEntries where entry.isFile { controlFiles[entry.path] = entry.data }
        return DebArchive(members: members, controlFields: controlFields, controlFiles: controlFiles,
                          dataEntries: dataEntries, dataArchiveName: dataName)
    }

    static func parseControl(_ text: String) -> [String: String] {
        var fields: [String: String] = [:]
        var key: String?
        for line in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            if line.hasPrefix(" ") || line.hasPrefix("\t"), let current = key {
                fields[current, default: ""] += "\n" + line.trimmed
            } else if let colon = line.firstIndex(of: ":") {
                key = String(line[..<colon]).trimmed.lowercased()
                fields[key!] = String(line[line.index(after: colon)...]).trimmed
            }
        }
        return fields
    }
}

enum ArArchive {
    static func parse(_ data: Data, maximumMemberBytes: Int = 160 * 1024 * 1024) throws -> [String: Data] {
        let magic = Data("!<arch>\n".utf8)
        guard data.count >= 8, data.prefix(8) == magic else { throw ArchiveError.corrupt("not an ar archive") }
        var offset = 8
        var members: [String: Data] = [:]
        while offset < data.count {
            guard offset + 60 <= data.count else { throw ArchiveError.truncated("ar header") }
            guard let header = String(data: data.subdata(in: offset..<(offset + 60)), encoding: .ascii) else {
                throw ArchiveError.corrupt("non-ASCII ar header")
            }
            guard header.hasSuffix("`\n") else { throw ArchiveError.corrupt("invalid ar header terminator") }
            let nameField = String(header.prefix(16)).trimmed
            let sizeText = String(header.dropFirst(48).prefix(10)).trimmed
            guard let sizeValue = Int(sizeText), sizeValue >= 0, sizeValue <= maximumMemberBytes else {
                throw ArchiveError.limitExceeded("ar member size")
            }
            let start = offset + 60
            guard sizeValue <= data.count - start else { throw ArchiveError.truncated("ar member") }
            var name = nameField
            var bodyStart = start
            var size = sizeValue
            if nameField.hasPrefix("#1/") {
                guard let nameLength = Int(nameField.dropFirst(3)), nameLength >= 0, nameLength <= sizeValue else {
                    throw ArchiveError.corrupt("BSD ar name")
                }
                name = String(decoding: data[start..<(start + nameLength)], as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\0"))
                bodyStart += nameLength
                size -= nameLength
            } else {
                if name.hasSuffix("/") { name.removeLast() }
                if name == "//" { name = "//" } // GNU table, not needed for .deb
            }
            if !name.isEmpty, name != "/", name != "//" {
                guard members[name] == nil else { throw ArchiveError.duplicatePath(name) }
                members[name] = data.subdata(in: bodyStart..<(bodyStart + size))
            }
            offset = start + sizeValue + (sizeValue & 1)
        }
        return members
    }
}
