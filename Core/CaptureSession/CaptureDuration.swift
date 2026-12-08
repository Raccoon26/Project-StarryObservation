import Foundation

public enum CaptureDuration: Equatable, Sendable {
    case timed(Duration)
    case untilStopped

    // The caller measures active time with a monotonic clock, excluding pauses.
    public func remaining(after elapsed: Duration) -> Duration? {
        switch self {
        case .timed(let requested):
            let duration = max(.zero, requested)
            return duration - min(duration, max(.zero, elapsed))
        case .untilStopped: return nil
        }
    }
}
