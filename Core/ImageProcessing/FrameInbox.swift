import Foundation

/// The producer calls offer synchronously before dispatching processing work.
/// The consumer owns at most one additional in-flight frame.
public final class FrameInbox: @unchecked Sendable {
    private let lock = NSLock()
    private var pending: [Float]?

    public init() {}

    @discardableResult
    public func offer(_ frame: [Float]) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard pending == nil else { return false }
        pending = frame
        return true
    }

    public func take() -> [Float]? {
        lock.lock()
        defer { lock.unlock() }
        let frame = pending
        pending = nil
        return frame
    }
}
