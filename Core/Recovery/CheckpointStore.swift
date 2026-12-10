import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

public enum CheckpointError: Error, Equatable {
    case invalidDimensions, noValidGeneration, emptyStack, staleGeneration, invalidStagingEntry
}

/// One serial owner per app-private session directory. Keep user exports elsewhere.
/// v1 stores only dimensions, accepted count and monochrome sums (little endian).
public struct CheckpointStore: Sendable {
    private let directory: URL
    private let dimensions: ImageDimensions
    private static let magic: UInt64 = 0x0000_0001_5241_5453
    private static let chunkPixels = 8_192
    private static let headerBytes = 32
    private static let checksumBytes = 8

    public init(directory: URL, dimensions: ImageDimensions) throws {
        let maxPixels = (Int.max - Self.headerBytes - Self.checksumBytes) / 8
        guard dimensions.pixelCount <= maxPixels else { throw CheckpointError.invalidDimensions }
        self.directory = directory
        self.dimensions = dimensions
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public var generationBytes: Int {
        Self.headerBytes + dimensions.pixelCount * 8 + Self.checksumBytes
    }

    private var slots: [URL] {
        ["checkpoint-a.stack", "checkpoint-b.stack"].map { directory.appendingPathComponent($0) }
    }

    public func save(_ stack: LinearStack) throws {
        _ = try saveGeneration(stack)
    }

    func saveGeneration(_ stack: LinearStack) throws -> CaptureCheckpointReference.Generation {
        guard stack.dimensions == dimensions else { throw CheckpointError.invalidDimensions }
        guard stack.acceptedFrames > 0 else { throw CheckpointError.emptyStack }
        let newest = try validGenerations().first
        if let newest, newest.count >= stack.acceptedFrames {
            throw CheckpointError.staleGeneration
        }
        let choices = slots
        let target = newest?.url == choices[0] ? choices[1] : choices[0]
        let pending = directory.appendingPathComponent("checkpoint.pending")
        // A previous interrupted save may have left this owned staging file.
        if let kind = try fileKind(at: pending) {
            guard kind == mode_t(S_IFREG) else { throw CheckpointError.invalidStagingEntry }
            try FileManager.default.removeItem(at: pending)
        }
        try Data().write(to: pending, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: pending) }
        let handle = try FileHandle(forWritingTo: pending)
        defer { try? handle.close() }
        var checksum = StackChecksum()
        var header = Data()
        for word in [Self.magic, UInt64(dimensions.width), UInt64(dimensions.height), stack.acceptedFrames] {
            header.appendWord(word)
        }
        try handle.write(contentsOf: header)
        checksum.update(header)
        var chunk = Data(count: Self.chunkPixels * 8)
        for start in stride(from: 0, to: dimensions.pixelCount, by: Self.chunkPixels) {
            let pixels = min(Self.chunkPixels, dimensions.pixelCount - start)
            if chunk.count != pixels * 8 { chunk.count = pixels * 8 }
            chunk.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
                for index in 0..<pixels {
                    bytes.storeBytes(of: stack.sums[start + index].bitPattern.littleEndian,
                                     toByteOffset: index * 8, as: UInt64.self)
                }
            }
            checksum.update(chunk)
            try handle.write(contentsOf: chunk)
        }
        var footer = Data()
        footer.appendWord(checksum.value)
        try handle.write(contentsOf: footer)
        try handle.synchronize()
        _ = try read(pending, loadPixels: false)
        // POSIX rename publishes the verified sibling atomically and preserves the other slot.
        guard rename(pending.path, target.path) == 0 else {
            let code = errno
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        }
        return target == choices[0] ? .a : .b
    }

    public func restore() throws -> LinearStack? {
        try restoreGeneration()?.stack
    }

    func restoreGeneration() throws -> (stack: LinearStack, slot: CaptureCheckpointReference.Generation)? {
        guard let newest = try validGenerations().first else { return nil }
        guard let stack = try read(newest.url, loadPixels: true).stack else { throw CheckpointError.noValidGeneration }
        return (stack, newest.url == slots[0] ? .a : .b)
    }

    private func validGenerations() throws -> [(url: URL, count: UInt64)] {
        let existing = try slots.filter { try fileKind(at: $0) != nil }
        let valid = try existing.compactMap { url -> (url: URL, count: UInt64)? in
            do {
                return (url, try read(url, loadPixels: false).count)
            } catch CheckpointError.noValidGeneration {
                return nil
            }
        }
        guard existing.isEmpty || !valid.isEmpty else { throw CheckpointError.noValidGeneration }
        return valid.sorted { $0.count > $1.count }
    }

    private func fileKind(at url: URL) throws -> mode_t? {
        var metadata = stat()
        guard lstat(url.path, &metadata) == 0 else {
            let code = errno
            if code == ENOENT { return nil }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        }
        return metadata.st_mode & mode_t(S_IFMT)
    }

    private func read(_ url: URL, loadPixels: Bool) throws -> (count: UInt64, stack: LinearStack?) {
        guard try fileKind(at: url) == mode_t(S_IFREG) else {
            throw CheckpointError.noValidGeneration
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard try handle.seekToEnd() == UInt64(generationBytes) else {
            throw CheckpointError.noValidGeneration
        }
        try handle.seek(toOffset: 0)
        var checksum = StackChecksum()
        let header = try handle.readExactly(Self.headerBytes)
        let count = header.word(at: 24)
        guard header.word(at: 0) == Self.magic,
              header.word(at: 8) == UInt64(dimensions.width),
              header.word(at: 16) == UInt64(dimensions.height),
              count > 0, count <= 1 << 53 else { throw CheckpointError.noValidGeneration }
        checksum.update(header)
        var stack = loadPixels ? LinearStack(dimensions: dimensions) : nil
        for start in stride(from: 0, to: dimensions.pixelCount, by: Self.chunkPixels) {
            let pixels = min(Self.chunkPixels, dimensions.pixelCount - start)
            let chunk = try handle.readExactly(pixels * 8)
            checksum.update(chunk)
            try chunk.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                for index in 0..<pixels {
                    let bits = bytes.loadUnaligned(fromByteOffset: index * 8, as: UInt64.self)
                    let sum = Double(bitPattern: UInt64(littleEndian: bits))
                    guard sum.isFinite, sum >= 0, sum <= Double(count) else {
                        throw CheckpointError.noValidGeneration
                    }
                    if loadPixels { stack?.sums[start + index] = sum }
                }
            }
        }
        let footer = try handle.readExactly(Self.checksumBytes)
        guard checksum.value == footer.word(at: 0) else { throw CheckpointError.noValidGeneration }
        stack?.acceptedFrames = count
        return (count, stack)
    }
}

// FNV-1a detects accidental corruption. It does not authenticate untrusted data.
private struct StackChecksum {
    private(set) var value: UInt64 = 14_695_981_039_346_656_037

    mutating func update(_ data: Data) {
        data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            for byte in bytes {
                value = (value ^ UInt64(byte)) &* 1_099_511_628_211
            }
        }
    }
}

private extension Data {
    mutating func appendWord(_ word: UInt64) {
        var encoded = word.littleEndian
        Swift.withUnsafeBytes(of: &encoded) { append(contentsOf: $0) }
    }

    func word(at offset: Int) -> UInt64 {
        withUnsafeBytes { UInt64(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt64.self)) }
    }
}

private extension FileHandle {
    func readExactly(_ count: Int) throws -> Data {
        guard let bytes = try read(upToCount: count), bytes.count == count else {
            throw CheckpointError.noValidGeneration
        }
        return bytes
    }
}
