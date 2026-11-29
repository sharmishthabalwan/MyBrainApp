import Foundation
import CryptoKit

enum VaultError: Error, Equatable {
    case invalidUTF8, tooLarge, frontmatter, duplicateProperty(String), unsupportedProperty(String)
    case invalidIdentity, missingProperty(String), invalidValue(String), unsafePath, duplicatePath
    case unavailable, symbolicLink, duplicateIdentity, unknownArea(String), ambiguousArea(String)
}

struct VaultFields: Equatable, Codable, Sendable {
    var title: String
    var body: String
    var areas: [String]
    var pinned: Bool

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.title.utf8.elementsEqual(rhs.title.utf8) && lhs.body.utf8.elementsEqual(rhs.body.utf8)
            && lhs.areas.count == rhs.areas.count
            && zip(lhs.areas, rhs.areas).allSatisfy { $0.utf8.elementsEqual($1.utf8) }
            && lhs.pinned == rhs.pinned
    }
}

/// A deliberately bounded YAML subset for owned fields, with opaque preservation
/// of unknown fields. This is not a general YAML parser or a filesystem writer.
struct VaultDocument: Sendable {
    static let maximumBytes = 2 * 1024 * 1024
    static let maximumHeaderBytes = 64 * 1024
    static let owned = Set(["jot_format", "jot_id", "jot_library_id", "title", "areas", "pinned"])
    let bytes: Data
    let noteID: UUID?
    let libraryID: UUID?
    let fields: VaultFields
    private let lines: [String]
    private let ending: String
    private let headerEnd: Int?
    private let properties: [String: Property]

    private struct Property: Sendable {
        var start: Int
        var end: Int
        var colon: String.Index
        var value: String
    }

    init(_ bytes: Data) throws {
        guard bytes.count <= Self.maximumBytes else { throw VaultError.tooLarge }
        guard String(data: bytes, encoding: .utf8) != nil else { throw VaultError.invalidUTF8 }
        // Foundation's Data initializer strips a UTF-8 BOM. Decode losslessly after validation.
        let text = String(decoding: bytes, as: UTF8.self)
        guard !text.contains("\0") else { throw VaultError.invalidUTF8 }
        self.bytes = bytes
        let lines = Self.split(text)
        self.lines = lines
        ending = text.contains("\r\n") ? "\r\n" : "\n"
        let first = lines.first.map(Self.content) ?? ""
        let hasHeader = first == "---" || first == "\u{feff}---"
        guard hasHeader else {
            headerEnd = nil; properties = [:]; noteID = nil; libraryID = nil
            fields = VaultFields(title: "", body: text, areas: [], pinned: false)
            return
        }
        guard let end = lines.indices.dropFirst().first(where: { Self.content(lines[$0]) == "---" }) else {
            throw VaultError.frontmatter
        }
        guard lines[0...end].reduce(0, { $0 + $1.utf8.count }) <= Self.maximumHeaderBytes else { throw VaultError.tooLarge }
        headerEnd = end
        var parsed: [String: Property] = [:]
        var lastKey: String?
        for index in 1..<end {
            let line = Self.content(lines[index])
            if line.trimmingCharacters(in: .whitespaces).isEmpty || line.trimmingCharacters(in: .whitespaces).hasPrefix("#") { continue }
            if line.hasPrefix("- "), lastKey != nil { continue }
            if line.first == " " {
                guard lastKey != nil, line.prefix(while: { $0 == " " }).count <= 64 else { throw VaultError.frontmatter }
                continue
            }
            guard !line.hasPrefix("\t"), let colon = Self.delimiter(":", in: line),
                  line.index(after: colon) == line.endIndex || line[line.index(after: colon)].isWhitespace else { throw VaultError.frontmatter }
            let rawKey = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            let key = try Self.scalar(rawKey)
            guard !key.isEmpty, key != "<<", !key.contains(where: { "[]{}&*!|>".contains($0) }) else { throw VaultError.frontmatter }
            guard parsed[key] == nil else { throw VaultError.duplicateProperty(key) }
            if let lastKey { parsed[lastKey]?.end = index }
            parsed[key] = Property(start: index, end: end, colon: colon,
                                   value: Self.valueAndComment(String(line[line.index(after: colon)...])).0)
            lastKey = key
        }
        properties = parsed
        let identityKeys = ["jot_format", "jot_id", "jot_library_id"]
        let count = identityKeys.filter { parsed[$0] != nil }.count
        guard count == 0 || count == 3 else { throw VaultError.invalidIdentity }
        if count == 3 {
            guard try Self.readScalar("jot_format", parsed, lines) == "jot.vault.v1",
                  let id = UUID(uuidString: try Self.readScalar("jot_id", parsed, lines)),
                  let library = UUID(uuidString: try Self.readScalar("jot_library_id", parsed, lines)) else { throw VaultError.invalidIdentity }
            noteID = id; libraryID = library
            for key in ["title", "areas", "pinned"] where parsed[key] == nil { throw VaultError.missingProperty(key) }
        } else { noteID = nil; libraryID = nil }
        let title = try parsed["title"].map { _ in try Self.readScalar("title", parsed, lines) } ?? ""
        let areas = try parsed["areas"].map { try Self.readAreas($0, lines) } ?? []
        let pin = try parsed["pinned"].map { p -> Bool in
            try Self.noChildren(p, lines)
            guard p.value == "true" || p.value == "false" else { throw VaultError.invalidValue("pinned") }
            return p.value == "true"
        } ?? false
        fields = VaultFields(title: title, body: lines.dropFirst(end + 1).joined(), areas: areas, pinned: pin)
    }

    /// Returns proposed bytes only. Identity changes on managed documents are refused.
    func updating(_ next: VaultFields, assigning identity: (note: UUID, library: UUID)? = nil) throws -> Data {
        if let identity, let noteID {
            guard identity.note == noteID, identity.library == libraryID else { throw VaultError.invalidIdentity }
        }
        if next == fields && (identity == nil || noteID != nil) { return bytes }
        var replacements: [String: String] = [:]
        if !next.title.utf8.elementsEqual(fields.title.utf8) || properties["title"] == nil { replacements["title"] = try Self.quote(next.title) }
        if !next.areas.elementsEqual(fields.areas, by: { $0.utf8.elementsEqual($1.utf8) }) || properties["areas"] == nil {
            replacements["areas"] = "[" + (try next.areas.map(Self.quote)).joined(separator: ", ") + "]"
        }
        if next.pinned != fields.pinned || properties["pinned"] == nil { replacements["pinned"] = next.pinned ? "true" : "false" }
        if let identity, noteID == nil {
            replacements["jot_format"] = "jot.vault.v1"
            replacements["jot_id"] = identity.note.uuidString.lowercased()
            replacements["jot_library_id"] = identity.library.uuidString.lowercased()
        }
        var output = headerEnd == nil ? ["---" + ending] : Array(lines.prefix(headerEnd!))
        for (key, property) in properties {
            guard let value = replacements.removeValue(forKey: key) else { continue }
            let line = Self.content(lines[property.start])
            let comment = Self.valueAndComment(String(line[line.index(after: property.colon)...])).1
            output[property.start] = String(line[...property.colon]) + " " + value + (comment.map { " " + $0 } ?? "") + Self.newline(lines[property.start])
            for index in (property.start + 1)..<property.end {
                let line = Self.content(lines[index])
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("#") || trimmed.isEmpty { continue }
                // Preserve comments from replaced list items in their original order.
                let comment = Self.valueAndComment(line).1
                output[index] = comment.map { "  " + $0 + Self.newline(lines[index]) } ?? ""
            }
        }
        for key in replacements.keys.sorted() { output.append(key + ": " + replacements[key]! + ending) }
        output.append("---" + (headerEnd.map { Self.newline(lines[$0]) } ?? ending))
        // A closing delimiter without a newline needs one before a newly supplied body.
        if !next.body.isEmpty && Self.newline(output.last ?? "").isEmpty { output.append(ending) }
        output.append(next.body)
        let data = Data(output.joined().utf8)
        let check = try VaultDocument(data)
        guard check.fields == next else { throw VaultError.frontmatter }
        return data
    }

    private static func readScalar(_ key: String, _ properties: [String: Property], _ lines: [String]) throws -> String {
        guard let p = properties[key] else { throw VaultError.missingProperty(key) }
        try noChildren(p, lines)
        return try scalar(p.value)
    }

    private static func noChildren(_ p: Property, _ lines: [String]) throws {
        for line in lines[(p.start + 1)..<p.end] {
            let value = content(line).trimmingCharacters(in: .whitespaces)
            guard value.isEmpty || value.hasPrefix("#") else { throw VaultError.frontmatter }
        }
    }

    private static func readAreas(_ p: Property, _ lines: [String]) throws -> [String] {
        var values: [String] = []
        if p.value.hasPrefix("[") {
            try noChildren(p, lines)
            guard p.value.hasSuffix("]") else { throw VaultError.invalidValue("areas") }
            let inside = String(p.value.dropFirst().dropLast())
            if !inside.trimmingCharacters(in: .whitespaces).isEmpty {
                var remainder = inside
                while let comma = delimiter(",", in: remainder) {
                    values.append(try scalar(String(remainder[..<comma])))
                    remainder = String(remainder[remainder.index(after: comma)...])
                }
                if !remainder.trimmingCharacters(in: .whitespaces).isEmpty { values.append(try scalar(remainder)) }
            }
        } else {
            guard p.value.isEmpty else { throw VaultError.invalidValue("areas") }
            var indentation: Int?
            for raw in lines[(p.start + 1)..<p.end] {
                let line = content(raw), trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
                let depth = line.prefix(while: { $0 == " " }).count
                guard indentation == nil || indentation == depth, trimmed.hasPrefix("- ") else { throw VaultError.invalidValue("areas") }
                indentation = depth
                values.append(try scalar(valueAndComment(String(trimmed.dropFirst(2))).0))
            }
        }
        guard values.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              Set(values).count == values.count else { throw VaultError.invalidValue("areas") }
        return values
    }

    private static func quote(_ value: String) throws -> String {
        // JSON double-quoted strings are emitted with a conservative common YAML escape subset.
        guard !value.contains(where: { $0 == "\0" || $0 == "\u{85}" || $0 == "\u{2028}" || $0 == "\u{2029}" }) else { throw VaultError.frontmatter }
        let data = try JSONEncoder().encode(value)
        return String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\\/", with: "/")
    }

    private static func scalar(_ input: String) throws -> String {
        let text = input.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("\"") {
            // Common YAML double-quote escapes, including YAML's escaped slash.
            guard let data = text.data(using: .utf8), let value = try? JSONDecoder().decode(String.self, from: data) else { throw VaultError.frontmatter }
            return value
        }
        if text.hasPrefix("'") {
            guard text.count >= 2, text.hasSuffix("'") else { throw VaultError.frontmatter }
            let inner = String(text.dropFirst().dropLast())
            guard !inner.replacingOccurrences(of: "''", with: "").contains("'") else { throw VaultError.frontmatter }
            return inner.replacingOccurrences(of: "''", with: "'")
        }
        guard !text.isEmpty, !text.contains(": "), !text.contains("\t"),
              !text.contains(where: { "[]{}\"".contains($0) }),
              !"&*!|>@`%,?-".contains(text.first!), !["null", "~", "true", "false"].contains(text.lowercased()),
              Double(text) == nil else { throw VaultError.frontmatter }
        return text
    }

    private static func delimiter(_ character: Character, in text: String) -> String.Index? {
        var quote: Character?, escaped = false
        var index = text.startIndex
        while index < text.endIndex {
            let c = text[index]
            if escaped { escaped = false }
            else if quote == "\"" && c == "\\" { escaped = true }
            else if let active = quote {
                if c == active {
                    let next = text.index(after: index)
                    if active == "'", next < text.endIndex, text[next] == "'" { index = next }
                    else { quote = nil }
                }
            } else if c == "\"" || c == "'" {
                let prefix = text[..<index].trimmingCharacters(in: .whitespaces)
                if prefix.isEmpty || prefix == "-" || prefix.last == "[" || prefix.last == "," { quote = c }
            }
            else if c == character, character != "#" || index == text.startIndex || text[text.index(before: index)].isWhitespace { return index }
            index = text.index(after: index)
        }
        return nil
    }

    private static func valueAndComment(_ value: String) -> (String, String?) {
        // A # starts a YAML comment only after whitespace (or at the value start).
        if let hash = delimiter("#", in: value) {
            return (String(value[..<hash]).trimmingCharacters(in: .whitespaces), String(value[hash...]))
        }
        return (value.trimmingCharacters(in: .whitespaces), nil)
    }

    private static func split(_ text: String) -> [String] {
        let parts = text.components(separatedBy: "\n")
        var result = parts.dropLast().map { $0 + "\n" }
        if let last = parts.last, !last.isEmpty { result.append(last) }
        return result
    }
    private static func content(_ line: String) -> String { String(line.dropLast(newline(line).count)) }
    private static func newline(_ line: String) -> String { line.hasSuffix("\r\n") ? "\r\n" : (line.hasSuffix("\n") ? "\n" : "") }
}

enum VaultDigest {
    static func bytes(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    static func value<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Foundation's encoding of these finite, string/bool/array DTOs cannot fail.
        return bytes(try! encoder.encode(value))
    }
}
