import SwiftUI
import StarryCore

private let scrollSpace = "starry.navigation.viewport"

private struct ScrollAnchors: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

extension View {
    func navigationAnchor(_ id: String) -> some View {
        self.id(id)
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(key: ScrollAnchors.self,
                                           value: [id: geometry.frame(in: .named(scrollSpace))])
                }
            }
    }
}

struct NavigationViewport<Content: View>: View {
    @ObservedObject var navigation: NavigationCoordinator
    let screen: NavigationScreen
    @ViewBuilder var content: Content
    @State private var loaded = false

    var body: some View {
        ScrollViewReader { reader in
            ScrollView { content.frame(maxWidth: .infinity, alignment: .topLeading) }
                .coordinateSpace(name: scrollSpace)
                .accessibilityIdentifier(navigation.state.screen == screen ? "page.content" : "page.inactiveContent")
                .task(id: navigation.state.screen == screen) {
                    guard navigation.state.screen == screen else { return }
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    navigation.appeared(screen)
                    guard !loaded else { return }
                    let anchor = navigation.state.state(for: screen).scrollAnchor
                    if let anchor {
                        reader.scrollTo(anchor, anchor: .top)
                        await Task.yield()
                    }
                    loaded = true
                }
                .onPreferenceChange(ScrollAnchors.self) { rects in
                    guard loaded, let visible = rects.filter({ $0.value.maxY > 1 })
                        .min(by: { $0.value.minY < $1.value.minY }) else { return }
                    Task { @MainActor in
                        navigation.updateScreen(screen) { $0.scrollAnchor = visible.key }
                    }
                }
        }
    }
}
