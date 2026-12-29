import Foundation

/// Debian-compatible version ordering used only for the package metadata we
/// implement ourselves. It does not imply that dpkg or maintainer scripts run.
enum DebVersion {
    struct Parsed {
        let epoch: Int
        let upstream: String
        let revision: String
    }

    static func parse(_ raw: String) -> Parsed? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= 200 else { return nil }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.+-~:")
        guard value.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        var epoch = 0
        var rest = value
        if let colon = value.firstIndex(of: ":") {
            let epochText = String(value[..<colon])
            guard let parsed = Int(epochText), parsed >= 0 else { return nil }
            epoch = parsed
            rest = String(value[value.index(after: colon)...])
        }
        var upstream = rest
        var revision = ""
        if let dash = rest.lastIndex(of: "-") {
            upstream = String(rest[..<dash])
            revision = String(rest[rest.index(after: dash)...])
        }
        guard !upstream.isEmpty else { return nil }
        return Parsed(epoch: epoch, upstream: upstream, revision: revision)
    }

    static func isValid(_ raw: String) -> Bool { parse(raw) != nil }

    static func compare(_ lhs: String, _ rhs: String) -> Int {
        guard let left = parse(lhs), let right = parse(rhs) else {
            return lhs.compare(rhs, options: [.numeric, .caseInsensitive]).rawValue
        }
        if left.epoch != right.epoch { return left.epoch < right.epoch ? -1 : 1 }
        let upstream = comparePart(left.upstream, right.upstream)
        if upstream != 0 { return upstream }
        return comparePart(left.revision, right.revision)
    }

    private static func comparePart(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs.unicodeScalars)
        let b = Array(rhs.unicodeScalars)
        var i = 0, j = 0
        while i < a.count || j < b.count {
            // Non-digit run.
            while (i < a.count && !isDigit(a[i])) || (j < b.count && !isDigit(b[j])) {
                let ca = i < a.count && !isDigit(a[i]) ? a[i] : nil
                let cb = j < b.count && !isDigit(b[j]) ? b[j] : nil
                let order = nonDigitOrder(ca) - nonDigitOrder(cb)
                if order != 0 { return order < 0 ? -1 : 1 }
                if ca != nil { i += 1 }
                if cb != nil { j += 1 }
            }
            // Digit run.
            var aStart = i, bStart = j
            while i < a.count && isDigit(a[i]) { i += 1 }
            while j < b.count && isDigit(b[j]) { j += 1 }
            let aDigits = String(String.UnicodeScalarView(a[aStart..<i]))
            let bDigits = String(String.UnicodeScalarView(b[bStart..<j]))
            let aTrim = aDigits.drop(while: { $0 == "0" })
            let bTrim = bDigits.drop(while: { $0 == "0" })
            if aTrim.count != bTrim.count { return aTrim.count < bTrim.count ? -1 : 1 }
            if aTrim != bTrim { return aTrim.lexicographicallyPrecedes(bTrim) ? -1 : 1 }
            if i == a.count && j == b.count { break }
            // Guard against zero progress when both sides end.
            if aStart == i && bStart == j { break }
        }
        return 0
    }

    private static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value >= 48 && scalar.value <= 57
    }

    /// Native Unicode scalar ordering with Debian's tilde and "end of part"
    /// rules. End-of-part sorts before letters, after tilde.
    private static func nonDigitOrder(_ scalar: Unicode.Scalar?) -> Int {
        guard let scalar else { return 0 }
        if scalar == "~" { return -1 }
        if scalar.properties.isAlphabetic { return Int(scalar.value) }
        return Int(scalar.value) + 256
    }
}

enum DependencyParser {
    static func parseRequirements(_ raw: String?) -> [DependencyRequirement] {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        return splitTopLevel(raw, separator: ",").compactMap { entry in
            let alternatives = entry.split(separator: "|").compactMap { parseAtom(String($0)) }
            return alternatives.isEmpty ? nil : DependencyRequirement(alternatives: alternatives)
        }
    }

    static func parseAtoms(_ raw: String?) -> [DependencyAtom] {
        parseRequirements(raw).flatMap(\.alternatives)
    }

    static func parseAtom(_ raw: String) -> DependencyAtom? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        // Architecture qualifiers are not needed to match the package name.
        if let colon = text.firstIndex(of: ":"), !text.contains("(") {
            let before = String(text[..<colon]).trimmingCharacters(in: .whitespaces)
            let after = String(text[text.index(after: colon)...])
            if after == "any" || after.hasPrefix("iphoneos") { text = before }
        }
        var name = text
        var constraints: [VersionConstraint] = []
        if let open = text.firstIndex(of: "("), let close = text.lastIndex(of: ")"), open < close {
            name = String(text[..<open]).trimmingCharacters(in: .whitespaces)
            let inside = String(text[text.index(after: open)..<close]).trimmingCharacters(in: .whitespaces)
            for piece in inside.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init) {
                if piece.isEmpty { continue }
                let ops: [(String, VersionConstraint.Operation)] = [("<<", .lessThan), ("<=", .lessOrEqual), (">=", .greaterOrEqual), (">>", .greaterThan), ("=", .equal), ("<", .lessThan), (">", .greaterThan)]
                if let match = ops.first(where: { inside.hasPrefix($0.0) && inside.count > $0.0.count }) {
                    let version = String(inside.dropFirst(match.0.count)).trimmingCharacters(in: .whitespaces)
                    if DebVersion.isValid(version) {
                        constraints.append(VersionConstraint(operation: match.1, version: version))
                        break
                    }
                }
            }
        }
        guard isValidPackageID(name) else { return nil }
        return DependencyAtom(name: name, constraints: constraints)
    }

    static func isValidPackageID(_ id: String) -> Bool {
        guard id.count >= 2, id.count <= 128 else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789+.-")
        guard let first = id.unicodeScalars.first, first.value >= 97 && first.value <= 122 else { return false }
        return id.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func splitTopLevel(_ raw: String, separator: Character) -> [String] {
        var result: [String] = []
        var current = ""
        var depth = 0
        for ch in raw {
            if ch == "(" { depth += 1 }
            if ch == ")" { depth = max(0, depth - 1) }
            if ch == separator && depth == 0 {
                let value = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { result.append(value) }
                current = ""
            } else {
                current.append(ch)
            }
        }
        let last = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !last.isEmpty { result.append(last) }
        return result
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
