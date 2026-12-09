import Foundation

extension ObservationNavigation {
    private struct Checkpoint: Codable {
        let version: Int
        let selected: String?
        let paths: [String: [String]]?
        let anchors: [String: String]?
    }

    private static let schemaVersion = 1
    private static let maximumCheckpointBytes = 16 * 1024

    public func checkpointData() -> Data? {
        var safePaths: [String: [String]] = [:]
        var anchors: [String: String] = [:]
        for tab in RootTab.allCases {
            let safe = Array(path(for: tab).prefix(while: \.canRestore))
            if !safe.isEmpty { safePaths[tab.rawValue] = safe.map(\.kind.rawValue) }
            for screen in [NavigationScreen(tab: tab)] + safe.map({ NavigationScreen(tab: tab, route: $0) }) {
                if let key = screen.restorationKey, let anchor = state(for: screen).scrollAnchor {
                    anchors[key] = anchor
                }
            }
        }
        let checkpoint = Checkpoint(version: Self.schemaVersion, selected: selected.rawValue,
                                    paths: safePaths, anchors: anchors)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(checkpoint)
    }

    public static func restoring(_ data: Data?, allowPreviews: Bool = false) -> ObservationNavigation {
        var navigation = ObservationNavigation(allowPreviews: allowPreviews)
        guard let data, data.count <= maximumCheckpointBytes,
              let checkpoint = try? JSONDecoder().decode(Checkpoint.self, from: data),
              checkpoint.version == schemaVersion else { return navigation }
        if let selected = checkpoint.selected.flatMap(RootTab.init(rawValue:)) {
            navigation.request(.select(selected))
        }
        for tab in RootTab.allCases {
            var path: [ObservationRoute] = []
            for rawKind in (checkpoint.paths?[tab.rawValue] ?? []).prefix(maximumDepth) {
                guard let kind = RouteKind(rawValue: rawKind), kind.tab == tab,
                      let route = ObservationRoute(kind), route.canRestore,
                      !path.contains(route), route.mayPush(after: path.last) else { break }
                path.append(route)
            }
            navigation.paths[tab] = path
            for screen in [NavigationScreen(tab: tab)] + path.map({ NavigationScreen(tab: tab, route: $0) }) {
                if let key = screen.restorationKey, let anchor = checkpoint.anchors?[key] {
                    var state = NavigationScreenState()
                    state.scrollAnchor = anchor
                    navigation.updateState(for: screen, state)
                }
            }
        }
        return navigation
    }
}
