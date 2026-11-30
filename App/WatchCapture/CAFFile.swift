import Foundation

/// Minimal reader and repairer for the Core Audio Format files the Watch records
/// (linear PCM only). Pure Foundation, so it runs on watchOS, iOS and in tests.
///
/// A CAF file is an 8-byte header followed by chunks: 4-byte type, 8-byte big-endian size, payload.
/// The `data` chunk payload starts with a 4-byte edit count, then the audio frames.
/// If recording stops abruptly, the `data` size field may be -1, 0 or out of date. When `data` is the
/// last chunk, the true size is "everything to the end of the file", which is what `repairIfNeeded` writes.
enum CAFFile {
    struct Info: Equatable {
        var sampleRate: Double
        var formatID: String
        var channels: Int
        var bitsPerChannel: Int
        var bytesPerFrame: Int
        var frameCount: Int64
        var duration: TimeInterval { sampleRate > 0 ? Double(frameCount) / sampleRate : 0 }
    }

    enum CAFError: Error, Equatable {
        case notCAF
        case missingDescription
        case missingData
        case unsupportedFormat
    }

    private struct Layout {
        var description: (offset: Int64, size: Int64)?
        var data: (offset: Int64, declaredSize: Int64)?
        var dataIsLast = false
        var fileSize: Int64
    }

    /// Reads format and length. Uses the bytes actually present when the declared size is unusable.
    static func inspect(_ url: URL) throws -> Info {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let layout = try scan(handle)
        guard let description = layout.description else { throw CAFError.missingDescription }
        guard let data = layout.data else { throw CAFError.missingData }
        try handle.seek(toOffset: UInt64(description.offset))
        let bytes = try handle.read(upToCount: 32) ?? Data()
        guard bytes.count == 32 else { throw CAFError.missingDescription }
        let rate = Double(bitPattern: bigEndian(bytes, 0, 8))
        let formatID = String(bytes: bytes[8..<12], encoding: .ascii) ?? ""
        let bytesPerPacket = Int(bigEndian(bytes, 16, 4))
        let framesPerPacket = Int(bigEndian(bytes, 20, 4))
        let channels = Int(bigEndian(bytes, 24, 4))
        let bits = Int(bigEndian(bytes, 28, 4))
        guard formatID == "lpcm", bytesPerPacket > 0, framesPerPacket == 1, rate > 0 else { throw CAFError.unsupportedFormat }
        let available = layout.fileSize - (data.offset + 4)
        let declared = data.declaredSize - 4
        let audioBytes = layout.dataIsLast ? max(0, available) : max(0, min(declared, available))
        return Info(sampleRate: rate, formatID: formatID, channels: channels, bitsPerChannel: bits,
                    bytesPerFrame: bytesPerPacket, frameCount: audioBytes / Int64(bytesPerPacket))
    }

    /// Makes an interrupted file readable: drops a trailing partial frame and writes the true `data` size.
    /// Returns true when the file was changed. Never removes whole audio frames.
    @discardableResult
    static func repairIfNeeded(_ url: URL) throws -> Bool {
        let info = try inspect(url)
        let handle = try FileHandle(forUpdating: url)
        defer { try? handle.close() }
        let layout = try scan(handle)
        guard let data = layout.data else { throw CAFError.missingData }
        let audioBytes = info.frameCount * Int64(info.bytesPerFrame)
        let correctSize = 4 + audioBytes
        let end = data.offset + correctSize
        guard data.declaredSize != correctSize || (layout.dataIsLast && layout.fileSize != end) else { return false }
        guard layout.dataIsLast else { return false } // A complete file with chunks after `data` is left alone.
        if layout.fileSize > end { try handle.truncate(atOffset: UInt64(end)) }
        try handle.seek(toOffset: UInt64(data.offset - 8))
        var size = correctSize.bigEndian
        try handle.write(contentsOf: Data(bytes: &size, count: 8))
        try handle.synchronize()
        return true
    }

    private static func scan(_ handle: FileHandle) throws -> Layout {
        let fileSize = Int64(try handle.seekToEnd())
        try handle.seek(toOffset: 0)
        guard let header = try handle.read(upToCount: 8), header.count == 8,
              String(bytes: header[0..<4], encoding: .ascii) == "caff" else { throw CAFError.notCAF }
        var layout = Layout(fileSize: fileSize)
        var position: Int64 = 8
        while position + 12 <= fileSize {
            try handle.seek(toOffset: UInt64(position))
            guard let chunk = try handle.read(upToCount: 12), chunk.count == 12 else { break }
            let type = String(bytes: chunk[0..<4], encoding: .ascii) ?? ""
            let size = Int64(bitPattern: bigEndian(chunk, 4, 8))
            let payload = position + 12
            if type == "desc" { layout.description = (payload, size) }
            if type == "data" {
                layout.data = (payload, size)
                // -1, 0 or a size running past the end all mean "to the end of the file".
                if size <= 0 || payload + size >= fileSize { layout.dataIsLast = true; break }
                // A stale, too-small size is followed by audio, not by a real chunk header.
                if !(try startsKnownChunk(handle, at: payload + size, fileSize: fileSize)) { layout.dataIsLast = true; break }
            }
            guard size >= 0, payload + size <= fileSize else { break }
            position = payload + size
        }
        return layout
    }

    private static let knownChunkTypes: Set<String> = [
        "desc", "data", "pakt", "chan", "free", "info", "kuki", "mark", "regn", "inst", "midi",
        "ovvw", "peak", "uuid", "edct", "strg", "umid", "lvdl", "ldsc", "pad ",
    ]

    private static func startsKnownChunk(_ handle: FileHandle, at offset: Int64, fileSize: Int64) throws -> Bool {
        guard offset + 12 <= fileSize else { return false }
        try handle.seek(toOffset: UInt64(offset))
        guard let header = try handle.read(upToCount: 12), header.count == 12,
              let type = String(bytes: header[header.startIndex..<header.startIndex + 4], encoding: .ascii),
              knownChunkTypes.contains(type) else { return false }
        let size = Int64(bitPattern: bigEndian(header, 4, 8))
        return size >= 0 && offset + 12 + size <= fileSize
    }

    private static func bigEndian(_ data: Data, _ offset: Int, _ count: Int) -> UInt64 {
        let start = data.startIndex + offset
        return data[start..<start + count].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    }
}
