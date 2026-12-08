import SwiftUI

@main
struct StarryObservationApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("--camera-probe-report") {
                NavigationStack {
                    CameraProbeView(runDeviceReport: true, testPhotos: arguments.contains("--camera-probe-test-photos"))
                }
            } else {
                ObservationTabs()
            }
            #else
            ObservationTabs()
            #endif
        }
    }
}

private struct ObservationTabs: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("starry.locale") private var language = AppLanguage.japanese
    @State private var selection = RootTab.home

    var body: some View {
        TabView(selection: $selection) {
            ForEach(RootTab.allCases) { tab in
                NavigationStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            if tab == .home {
                                if dynamicTypeSize.isAccessibilitySize {
                                    Text(language.text("product"))
                                        .font(.title)
                                        .fontWeight(.bold)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .accessibilityAddTraits(.isHeader)
                                        .accessibilityIdentifier("home.productHeading")
                                }
                                ForEach(RootTab.allCases.filter { $0 != .home }) { destination in
                                    Button {
                                        selection = destination
                                    } label: {
                                        Label(language.text(destination.rawValue), systemImage: destination.symbol)
                                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    }
                                    .padding(.horizontal, 16)
                                    .background(Color(red: 26/255, green: 35/255, blue: 56/255), in: RoundedRectangle(cornerRadius: 16))
                                }
                            } else {
                                Text(language.text("unavailable"))
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("shell.status")
                            }
                            #if DEBUG
                            if tab == .capture && ProcessInfo.processInfo.arguments.contains("--camera-probe") {
                                NavigationLink("Camera capability probe") { CameraProbeView() }
                            }
                            #endif
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                    }
                    .background(Color(red: 11/255, green: 16/255, blue: 32/255).ignoresSafeArea())
                    .navigationTitle(language.text(tab == .home && !dynamicTypeSize.isAccessibilitySize ? "product" : tab.rawValue))
                    .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .large)
                    .toolbar {
                        if tab == .home {
                            ToolbarItem(placement: .primaryAction) {
                                NavigationLink {
                                    Form {
                                        Section(language.text("language")) {
                                            ForEach(AppLanguage.allCases) { option in
                                                Button {
                                                    language = option
                                                } label: {
                                                    HStack {
                                                        Text(option.autonym)
                                                        Spacer()
                                                        if language == option {
                                                            Image(systemName: "checkmark")
                                                                .accessibilityHidden(true)
                                                        }
                                                    }
                                                }
                                                .accessibilityAddTraits(language == option ? .isSelected : [])
                                                .accessibilityIdentifier("locale.\(option.rawValue)")
                                            }
                                        }
                                    }
                                    .navigationTitle(language.text("settings"))
                                } label: {
                                    Label(language.text("settings"), systemImage: "gearshape")
                                        .frame(minWidth: 44, minHeight: 44)
                                }
                                .accessibilityIdentifier("home.settings")
                            }
                        }
                    }
                }
                .tabItem { Label(language.text(tab.rawValue), systemImage: tab.symbol) }
                .tag(tab)
            }
        }
        .tint(Color(red: 196/255, green: 167/255, blue: 1))
        .preferredColorScheme(.dark)
        .environment(\.locale, Locale(identifier: language.rawValue))
    }
}

private enum RootTab: String, CaseIterable, Identifiable {
    case home, sky, capture, encyclopedia, records

    var id: Self { self }

    var symbol: String {
        switch self {
        case .home: "house"
        case .sky: "sparkles"
        case .capture: "camera"
        case .encyclopedia: "book"
        case .records: "list.bullet.rectangle"
        }
    }
}
