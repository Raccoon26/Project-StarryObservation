import Foundation

public struct StorageID: Hashable, Sendable {
    public let value: String

    public init?(_ value: String) {
        guard (1...64).contains(value.utf8.count),
              value.utf8.first.map({ (48...57).contains($0) || (97...122).contains($0) }) == true,
              value.utf8.allSatisfy({ (48...57).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95 })
              else { return nil }
        self.value = value
    }

    public static func fresh() -> Self { Self(UUID().uuidString.lowercased())! }

    init(stored value: String) throws {
        guard let id = Self(value) else { throw StorageError.corrupt }
        self = id
    }
}

public enum ManagedFileClass: String, CaseIterable, Sendable {
    case preserved, recovery, cache, workspace

    public var includedInBackup: Bool { self == .preserved }
    public var allowsCacheEviction: Bool { self == .cache }
}

public enum ManagedFileFormat: String, Sendable {
    case heif, jpeg, tiff, fits, raw, video, checkpoint, metadata, thumbnail, workspace
}

public struct ManagedFile: Equatable, Sendable {
    public enum State: String, Sendable {
        case pending, committed, recoverable, missing, quarantined, deleteRequested
    }

    public let id: StorageID
    public let classification: ManagedFileClass
    public let session: StorageID?
    public let format: ManagedFileFormat
    public let logicalBytes: Int64
    /// FNV-1a-64 checks accidental corruption of locally owned bytes.
    public let checksum: String
    public let state: State
}

public struct StorageLocations: Sendable {
    let support: URL
    let caches: URL
    let temporary: URL

    public static func application() throws -> Self {
        let manager = FileManager.default
        let support = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                      appropriateFor: nil, create: true)
        let caches = try manager.url(for: .cachesDirectory, in: .userDomainMask,
                                     appropriateFor: nil, create: true)
        return Self(support: support, caches: caches, temporary: manager.temporaryDirectory)
    }

    /// Fixture roots are created by their owner before opening a store.
    public init(support: URL, caches: URL, temporary: URL) {
        self.support = support
        self.caches = caches
        self.temporary = temporary
    }
}

public struct StorageUsage: Equatable, Sendable {
    public struct Bytes: Equatable, Sendable {
        public private(set) var logical: Int64 = 0
        public private(set) var allocated: Int64 = 0

        mutating func addTotals(_ other: Self) throws {
            logical = try checkedAdd(logical, other.logical)
            allocated = try checkedAdd(allocated, other.allocated)
        }

        mutating func add(_ size: FileSize) throws {
            logical = try checkedAdd(logical, size.logical)
            allocated = try checkedAdd(allocated, size.allocated)
        }
    }

    public let availableBytes: Int64
    /// Caches and the temporary directory can be on volumes different from Application Support.
    public let cacheVolumeAvailableBytes: Int64
    public let workspaceVolumeAvailableBytes: Int64
    public let classes: [ManagedFileClass: Bytes]
    public let userDatabase: Bytes
    public let catalogCopies: Bytes
    public let quarantine: Bytes
}

public struct StorageBudget: Equatable, Sendable {
    public let estimatedOutputBytes: Int64
    public let stagingBytes: Int64
    public let additionalHeadroomBytes: Int64
    public let requiredAdditionalBytes: Int64

    public init(dimensions: ImageDimensions, channels: Int, bytesPerChannel: Int,
                simultaneousStagingFiles: Int, additionalHeadroomBytes: Int64 = 0) throws {
        guard channels > 0, bytesPerChannel > 0, simultaneousStagingFiles >= 0, additionalHeadroomBytes >= 0 else {
            throw StorageError.invalidInput
        }
        let samples = try checkedMultiply(Int64(dimensions.pixelCount), Int64(channels))
        estimatedOutputBytes = try checkedMultiply(samples, Int64(bytesPerChannel))
        stagingBytes = try checkedMultiply(estimatedOutputBytes, Int64(simultaneousStagingFiles))
        self.additionalHeadroomBytes = additionalHeadroomBytes
        requiredAdditionalBytes = try checkedAdd(checkedAdd(estimatedOutputBytes, stagingBytes), additionalHeadroomBytes)
    }

    public func fits(availableBytes: Int64) -> Bool { availableBytes >= requiredAdditionalBytes }
}

private func checkedMultiply(_ lhs: Int64, _ rhs: Int64) throws -> Int64 {
    let (value, overflow) = lhs.multipliedReportingOverflow(by: rhs)
    guard !overflow else { throw StorageError.overflow }
    return value
}

func checkedAdd(_ lhs: Int64, _ rhs: Int64) throws -> Int64 {
    let (value, overflow) = lhs.addingReportingOverflow(rhs)
    guard !overflow else { throw StorageError.overflow }
    return value
}

struct FileDigest: Equatable {
    private var value: UInt64 = 14_695_981_039_346_656_037
    private(set) var size: Int64 = 0

    var hex: String { String(format: "%016llx", value) }

    mutating func update(_ data: Data) throws {
        size = try checkedAdd(size, Int64(data.count))
        for byte in data { value = (value ^ UInt64(byte)) &* 1_099_511_628_211 }
    }

    static func read(_ handle: FileHandle, limit: Int64) throws -> Self {
        var digest = Self()
        while true {
            try checkStorageCancellation()
            guard let chunk = try handle.read(upToCount: 128 * 1024), !chunk.isEmpty else { return digest }
            try digest.update(chunk)
            guard digest.size <= limit else { throw StorageError.corrupt }
        }
    }
}

func checkStorageCancellation() throws {
    if Task.isCancelled { throw StorageError.cancelled }
}
