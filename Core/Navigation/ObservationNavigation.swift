import Foundation

public struct NavigationWork: Equatable, Sendable {
    public enum Kind: CaseIterable, Sendable {
        case preparingCapture, capturing, pausedCapture, unsavedResult, compositing, editing, backup, restore, exporting

        var canRequestSafeExit: Bool {
            switch self {
            case .capturing, .compositing, .backup, .restore, .exporting: false
            case .preparingCapture, .pausedCapture, .unsavedResult, .editing: true
            }
        }
    }

    public let id: UUID
    public let kind: Kind

    public init(id: UUID = UUID(), kind: Kind) {
        self.id = id
        self.kind = kind
    }
}

public enum NavigationIntent: Equatable, Sendable {
    case select(RootTab), push(ObservationRoute), open(ObservationRoute)
    case pop, popToRoot, nativePop(tab: RootTab, remaining: [ObservationRoute])
    case present(ObservationRoute), dismiss
}

public enum NavigationDecision: Equatable, Sendable {
    case changed, ignored, deferred, confirmationRequired
}

public struct NavigationExitRequest: Equatable, Sendable {
    public let id: UUID
    public let work: NavigationWork
}

/// UI-independent reducer. The work owner remains responsible for safely stopping and preserving its result.
public struct ObservationNavigation: Sendable {
    static let maximumDepth = 16
    public private(set) var selected: RootTab = .home
    public private(set) var presentation: NavigationPresentation?
    public private(set) var work: NavigationWork?
    public private(set) var pendingExit: NavigationIntent?
    public private(set) var exitRequest: NavigationExitRequest?

    var paths: [RootTab: [ObservationRoute]] = [:]
    var screenStates: [NavigationScreen: NavigationScreenState] = [:]
    private let previews: Bool

    public init(allowPreviews: Bool = false) { previews = allowPreviews }

    public func path(for tab: RootTab) -> [ObservationRoute] { paths[tab] ?? [] }
    public var screen: NavigationScreen { NavigationScreen(tab: selected, route: path(for: selected).last) }
    public var showsDock: Bool { !(screen.route?.kind.hidesDock ?? false) && presentation?.form != .fullScreen }

    public var bannerRoute: AdRoute {
        guard screen.route == nil, presentation == nil, work == nil, pendingExit == nil else { return .protected }
        switch selected {
        case .home: return .home
        case .encyclopedia: return .encyclopediaList
        case .records: return .recordsList
        case .sky, .capture: return .protected
        }
    }

    public func state(for screen: NavigationScreen) -> NavigationScreenState {
        screenStates[screen] ?? NavigationScreenState()
    }

    public mutating func updateState(for screen: NavigationScreen, _ state: NavigationScreenState) {
        guard screen.route.map({ path(for: screen.tab).contains($0) }) ?? true else { return }
        var sanitized = state
        if let anchor = state.scrollAnchor, !screen.anchors.contains(anchor) { sanitized.scrollAnchor = nil }
        screenStates[screen] = sanitized
    }

    public mutating func setWork(_ work: NavigationWork?) {
        guard exitRequest == nil, pendingExit == nil else { return }
        self.work = work
    }

    @discardableResult
    public mutating func request(_ intent: NavigationIntent) -> NavigationDecision {
        guard pendingExit == nil, exitRequest == nil, canApply(intent) else { return .ignored }
        if let work {
            guard work.kind.canRequestSafeExit else { return .deferred }
            pendingExit = intent
            return .confirmationRequired
        }
        apply(intent)
        return .changed
    }

    public mutating func cancelExit() {
        guard exitRequest == nil else { return }
        pendingExit = nil
    }

    /// The session owner validates the work and responds with this attempt's ID.
    public mutating func confirmExit() -> NavigationExitRequest? {
        guard pendingExit != nil, exitRequest == nil, let work else { return nil }
        let request = NavigationExitRequest(id: UUID(), work: work)
        exitRequest = request
        return request
    }

    @discardableResult
    public mutating func finishExit(requestID: UUID, succeeded: Bool) -> NavigationDecision {
        guard exitRequest?.id == requestID, let intent = pendingExit else { return .ignored }
        exitRequest = nil
        pendingExit = nil
        guard succeeded else { return .deferred }
        work = nil
        guard canApply(intent) else { return .ignored }
        apply(intent)
        return .changed
    }

    private func supported(_ route: ObservationRoute) -> Bool { previews || route.kind.availableInShell }

    private func canApply(_ intent: NavigationIntent) -> Bool {
        if presentation != nil {
            return intent == .dismiss
        }
        let current = path(for: selected)
        switch intent {
        case let .select(tab):
            return tab != selected
        case let .push(route):
            return supported(route) && route.kind.tab == selected && !current.contains(route) &&
                current.count < Self.maximumDepth && route.mayPush(after: current.last)
        case let .open(route):
            let target = path(for: route.kind.tab)
            guard supported(route), !(route.kind.tab == selected && target.last == route), route.form == nil else {
                return false
            }
            return target.contains(route) || (target.count < Self.maximumDepth && route.mayPush(after: target.last))
        case .pop, .popToRoot:
            return !current.isEmpty
        case let .nativePop(tab, remaining):
            return tab == selected && remaining.count < current.count && current.starts(with: remaining)
        case let .present(route):
            return supported(route) && route.mayPresent(from: selected)
        case .dismiss:
            return false
        }
    }

    private mutating func apply(_ intent: NavigationIntent) {
        var current = path(for: selected)
        switch intent {
        case let .select(tab):
            selected = tab
        case let .push(route):
            current.append(route)
            replacePath(current, for: selected)
        case let .open(route):
            selected = route.kind.tab
            var target = path(for: selected)
            if let index = target.firstIndex(of: route) {
                target = Array(target.prefix(through: index))
            } else {
                target.append(route)
            }
            replacePath(target, for: selected)
        case .pop:
            current.removeLast()
            replacePath(current, for: selected)
        case .popToRoot:
            replacePath([], for: selected)
        case let .nativePop(tab, remaining):
            replacePath(remaining, for: tab)
        case let .present(route):
            presentation = NavigationPresentation(route: route)
        case .dismiss:
            presentation = nil
        }
    }

    private mutating func replacePath(_ newPath: [ObservationRoute], for tab: RootTab) {
        for route in path(for: tab) where !newPath.contains(route) {
            screenStates.removeValue(forKey: NavigationScreen(tab: tab, route: route))
        }
        paths[tab] = newPath
    }
}
