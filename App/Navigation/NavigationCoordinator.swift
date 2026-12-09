import SwiftUI
import StarryCore

@MainActor
final class NavigationCoordinator: ObservableObject {
    enum Notice: Equatable { case working, confirm, exitFailed }

    @Published private(set) var state: ObservationNavigation
    @Published private(set) var visibleScreen: NavigationScreen?
    @Published private(set) var dismissing = false
    @Published var notice: Notice?

    let previews: Bool
    private let defaults: UserDefaults
    private let key: String?
    private var saved: Data?
    private var deferredWrite: Task<Void, Never>?

    init() {
        let process = ProcessInfo.processInfo
        let defaults = UserDefaults.standard
        var storageKey: String? = "starry.navigation"
        var allowPreviews = false
        #if DEBUG
        allowPreviews = process.arguments.contains("--dev02-routes")
        let testKey = process.environment["STARRY_NAVIGATION_TEST_KEY"]
        if let testKey, let id = UUID(uuidString: testKey) {
            let isolatedKey = "starry.navigation.test.\(id.uuidString)"
            storageKey = isolatedKey
            if let seed = process.environment["STARRY_NAVIGATION_TEST_SEED"] {
                defaults.set(Data(seed.utf8), forKey: isolatedKey)
            }
        } else if allowPreviews || process.environment["STARRY_NAVIGATION_EPHEMERAL"] == "1" {
            storageKey = nil
        }
        #endif
        let data = storageKey.flatMap { defaults.data(forKey: $0) }
        self.defaults = defaults
        key = storageKey
        saved = data
        previews = allowPreviews
        #if DEBUG
        state = ObservationNavigation.restoring(data, allowPreviews: allowPreviews || process.arguments.contains("--camera-probe"))
        #else
        state = ObservationNavigation.restoring(data)
        #endif
    }

    var adRoute: AdRoute {
        guard !dismissing, visibleScreen == state.screen, notice == nil else { return .protected }
        return state.bannerRoute
    }

    func appeared(_ screen: NavigationScreen) {
        if screen == state.screen, visibleScreen != screen { visibleScreen = screen }
    }

    func request(_ intent: NavigationIntent, originatingAt screen: NavigationScreen? = nil) {
        guard !dismissing, notice == nil, screen == nil || screen == state.screen else { return }
        var next = state
        switch next.request(intent) {
        case .ignored: break
        case .deferred: notice = .working
        case .confirmationRequired:
            state = next
            notice = .confirm
        case .changed:
            if intent == .dismiss { dismissing = true }
            apply(next)
            flush()
        }
    }

    func presentationDidDismiss() { dismissing = false }

    func updateScreen(_ screen: NavigationScreen, _ update: (inout NavigationScreenState) -> Void) {
        guard screen == state.screen else { return }
        let previous = state.state(for: screen)
        var updated = previous
        update(&updated)
        guard updated != previous else { return }
        var next = state
        next.updateState(for: screen, updated)
        guard next.state(for: screen) != previous else { return }
        state = next
        guard updated.scrollAnchor != previous.scrollAnchor, key != nil else { return }
        deferredWrite?.cancel()
        deferredWrite = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 250_000_000) } catch { return }
            self?.flush()
        }
    }

    func flush() {
        deferredWrite?.cancel()
        deferredWrite = nil
        guard let key, let bytes = state.checkpointData(), bytes != saved else { return }
        defaults.set(bytes, forKey: key)
        saved = bytes
    }

    func setWork(_ work: NavigationWork?) {
        var next = state
        next.setWork(work)
        if next.work != state.work { state = next }
    }

    func cancelExit() {
        var next = state
        next.cancelExit()
        state = next
        notice = nil
    }

    /// The feature adapter completes this request only after its own safe stop/save contract succeeds.
    func confirmExit(requestSafeExit: ((NavigationExitRequest) -> Void)?) {
        var next = state
        guard let request = next.confirmExit() else { return }
        state = next
        notice = nil
        if let requestSafeExit {
            requestSafeExit(request)
        } else {
            finishExit(requestID: request.id, succeeded: false)
        }
    }

    func finishExit(requestID: UUID, succeeded: Bool) {
        var next = state
        let closesPresentation = state.presentation != nil
        switch next.finishExit(requestID: requestID, succeeded: succeeded) {
        case .changed:
            if closesPresentation && next.presentation == nil { dismissing = true }
            apply(next)
            flush()
        case .deferred:
            state = next
            notice = .exitFailed
        default: break
        }
    }

    private func apply(_ next: ObservationNavigation) {
        if next.screen != state.screen { visibleScreen = nil }
        state = next
    }
}
