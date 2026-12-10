import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

struct FileSize: Equatable, Sendable {
    let logical: Int64
    let allocated: Int64

    init(_ info: stat) throws {
        let (allocated, overflow) = Int64(info.st_blocks).multipliedReportingOverflow(by: 512)
        guard info.st_size >= 0, allocated >= 0, !overflow else { throw StorageError.overflow }
        logical = Int64(info.st_size)
        self.allocated = allocated
    }
}

func fileSystemError(_ code: Int32 = errno) -> StorageError {
    switch code {
    case ENOENT: .missing
    case EEXIST: .collision
    case ELOOP, ENOTDIR, EISDIR: .unsafeEntry
    case ENOSPC, EDQUOT: .full
    case EROFS, EACCES, EPERM: .readOnly
    default: .io
    }
}

/// The base is an OS-provided, app-private container, or an exclusively owned test directory.
/// The immutable descriptor anchors independent POSIX calls. The storage actor owns mutations.
final class SafeDirectory: Sendable {
    let url: URL
    private let descriptor: Int32

    init(trustedBase url: URL) throws {
        guard url.isFileURL else { throw StorageError.invalidInput }
        self.url = url.resolvingSymlinksInPath()
        descriptor = open(self.url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw fileSystemError() }
    }

    private init(url: URL, descriptor: Int32) {
        self.url = url
        self.descriptor = descriptor
    }

    deinit { close(descriptor) }

    private func validate(_ name: String) throws {
        guard (1...160).contains(name.utf8.count), name != ".", name != "..",
              name.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) ||
                  (97...122).contains($0) || $0 == 45 || $0 == 46 || $0 == 95 }) else {
            throw StorageError.invalidInput
        }
    }

    func folder(_ name: String, create: Bool = false) throws -> SafeDirectory {
        try validate(name)
        if create {
            if mkdirat(descriptor, name, 0o700) == 0 {
                try synchronize()
            } else if errno != EEXIST {
                throw fileSystemError()
            }
        }
        let fd = openat(descriptor, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw fileSystemError() }
        return SafeDirectory(url: url.appendingPathComponent(name, isDirectory: true), descriptor: fd)
    }

    func size(_ name: String) throws -> FileSize? {
        guard let info = try regularEntry(name) else { return nil }
        return try FileSize(info)
    }

    func regularEntry(_ name: String) throws -> stat? {
        try validate(name)
        var info = stat()
        if fstatat(descriptor, name, &info, AT_SYMLINK_NOFOLLOW) != 0 {
            if errno == ENOENT { return nil }
            throw fileSystemError()
        }
        guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), info.st_nlink == 1 else {
            throw StorageError.unsafeEntry
        }
        return info
    }

    func openRead(_ name: String) throws -> FileHandle {
        try validate(name)
        let fd = openat(descriptor, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw fileSystemError() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), info.st_nlink == 1 else {
            close(fd)
            throw StorageError.unsafeEntry
        }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    func createFile(_ name: String) throws -> FileHandle {
        try validate(name)
        let fd = openat(descriptor, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw fileSystemError() }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    /// Publish once without replacing any destination. Both names reside on the same filesystem.
    func publish(_ staging: String, as name: String) throws {
        try validate(name)
        guard try regularEntry(staging) != nil else { throw StorageError.missing }
        #if canImport(Darwin)
        guard renameatx_np(descriptor, staging, descriptor, name, UInt32(RENAME_EXCL)) == 0 else {
            throw fileSystemError()
        }
        #else
        guard linkat(descriptor, staging, descriptor, name, 0) == 0 else { throw fileSystemError() }
        guard unlinkat(descriptor, staging, 0) == 0 else { throw fileSystemError() }
        #endif
        try synchronize()
    }

    /// The caller has verified the previous managed backup and the complete replacement.
    func replaceManagedFile(_ staging: String, as name: String) throws {
        guard try regularEntry(staging) != nil, try regularEntry(name) != nil else { throw StorageError.missing }
        guard renameat(descriptor, staging, descriptor, name) == 0 else { throw fileSystemError() }
        try synchronize()
    }

    /// On Linux, an interruption between link and unlink can leave two names for the staged inode.
    func finishInterruptedLink(_ staging: String, as name: String) throws {
        #if os(Linux)
        try validate(staging)
        try validate(name)
        var source = stat()
        var target = stat()
        guard fstatat(descriptor, staging, &source, AT_SYMLINK_NOFOLLOW) == 0,
              fstatat(descriptor, name, &target, AT_SYMLINK_NOFOLLOW) == 0,
              source.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
              source.st_nlink == 2, target.st_nlink == 2,
              source.st_dev == target.st_dev, source.st_ino == target.st_ino else { return }
        guard unlinkat(descriptor, staging, 0) == 0 else { throw fileSystemError() }
        try synchronize()
        #endif
    }

    func removeFile(_ name: String) throws {
        guard try regularEntry(name) != nil else { return }
        guard unlinkat(descriptor, name, 0) == 0 else { throw fileSystemError() }
        try synchronize()
    }

    func synchronize() throws {
        guard fsync(descriptor) == 0 else { throw fileSystemError() }
    }

    func scan(_ visit: (String) throws -> Void) throws {
        let fd = openat(descriptor, ".", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw fileSystemError() }
        guard let directory = fdopendir(fd) else {
            let error = fileSystemError()
            close(fd)
            throw error
        }
        defer { closedir(directory) }
        while true {
            errno = 0
            guard let entry = readdir(directory) else {
                if errno != 0 { throw fileSystemError() }
                return
            }
            let capacity = MemoryLayout.size(ofValue: entry.pointee.d_name)
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: capacity) { String(validatingCString: $0) }
            }
            if let name, name != ".", name != ".." { try visit(name) }
        }
    }

    func availableBytes() throws -> Int64 {
        var space = statvfs()
        guard fstatvfs(descriptor, &space) == 0 else { throw fileSystemError() }
        let (count, overflow) = UInt64(space.f_bavail).multipliedReportingOverflow(by: UInt64(space.f_frsize))
        guard !overflow, let result = Int64(exactly: count) else { throw StorageError.overflow }
        return result
    }
}
