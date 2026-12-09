#if DEBUG
import SwiftUI
import StarryCore

struct NavigationFixtures: View {
    @ObservedObject var navigation: NavigationCoordinator
    let screen: NavigationScreen

    static func title(_ kind: RouteKind) -> String {
        switch kind {
        case .recommendations: "Recommendation preview"
        case .skySearch: "Sky search preview"
        case .captureSettings: "Capture settings preview"
        case .catalogObject: "Catalog object preview"
        case .relatedObjects: "Related objects preview"
        case .guidance: "Direction guidance preview"
        case .recordDetail: "Record detail preview"
        case .settings: "Settings"
        case .imagePreview: "Full-screen preview"
        case .storage: "Storage preview"
        default: "Route preview"
        }
    }

    var body: some View {
        DesignCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                DesignStatusBadge(status: .info, title: "DEV-02 · Navigation test fixture")
                if screen.route == nil {
                    routeButton(start, action: NavigationIntent.push)
                } else {
                    details
                }
            }
        }
    }

    private var start: RouteKind {
        switch screen.tab {
        case .home: .recommendations
        case .sky: .skySearch
        case .capture: .captureSettings
        case .encyclopedia: .catalogObject
        case .records: .recordDetail
        }
    }

    @ViewBuilder
    private var details: some View {
        switch screen.route?.kind {
        case .skySearch:
            DesignSearchField(title: "Fixture search", query: Binding(
                get: { navigation.state.state(for: screen).query },
                set: { query in navigation.updateScreen(screen) { $0.setQuery(query) } }
            ))
            DesignFilterChip(title: "Show test targets", selected: navigation.state.state(for: screen).expanded) {
                navigation.updateScreen(screen) { $0.expanded.toggle() }
            }
            .accessibilityIdentifier("dev02.filter")
        case .catalogObject:
            routeButton(.relatedObjects, action: NavigationIntent.push)
            routeButton(.guidance, action: NavigationIntent.open)
            routeButton(.captureSettings, action: NavigationIntent.open)
        case .recordDetail:
            routeButton(.imagePreview, action: NavigationIntent.present)
        case .captureSettings:
            Button("Simulate active work") { navigation.setWork(NavigationWork(kind: .capturing)) }
                .buttonStyle(DesignActionStyle()).accessibilityIdentifier("dev02.activeWork")
            Button("Simulate unsaved work") { navigation.setWork(NavigationWork(kind: .unsavedResult)) }
                .buttonStyle(DesignActionStyle()).accessibilityIdentifier("dev02.unsavedWork")
            if navigation.state.work != nil {
                Button("End fixture work") { navigation.setWork(nil) }
                    .buttonStyle(DesignActionStyle()).accessibilityIdentifier("dev02.endWork")
            }
        case .settings:
            routeButton(.storage, action: NavigationIntent.push)
        default: EmptyView()
        }
        if screen.route != nil {
            Button("Return to tab root") { navigation.request(.popToRoot, originatingAt: screen) }
                .buttonStyle(DesignActionStyle()).accessibilityIdentifier("dev02.root")
        }
    }

    private func routeButton(_ kind: RouteKind, action: @escaping (ObservationRoute) -> NavigationIntent) -> some View {
        let object = NavigationID("fixture:object").map(RouteReference.object)
        let record = NavigationID("fixture:record").map(RouteReference.record)
        let reference: RouteReference? = switch kind {
        case .catalogObject, .relatedObjects, .guidance: object
        case .captureSettings where screen.tab == .encyclopedia: object
        case .recordDetail, .imagePreview: record
        default: nil
        }
        return Button(Self.title(kind)) {
            if let route = ObservationRoute(kind, reference: reference) {
                navigation.request(action(route), originatingAt: screen)
            }
        }
        .buttonStyle(DesignActionStyle())
        .accessibilityIdentifier("dev02.route.\(kind.rawValue)")
    }
}
#endif
