import StarryCore
import SwiftUI

@MainActor @Observable
final class SearchFavorites {
    private var opening: Task<UserStorage, Error>?
    private var openGeneration = 0
    private(set) var revision = 0
    private(set) var pending: Set<NavigationID> = []

    func database() async throws -> UserStorage {
        if let opening { return try await opening.value }
        openGeneration += 1
        let generation = openGeneration
        let task = Task {
            #if DEBUG
            if let key = ProcessInfo.processInfo.environment["STARRY_SEARCH_TEST_KEY"],
               let id = UUID(uuidString: key) {
                return try await Task.detached {
                    let root = FileManager.default.temporaryDirectory.appendingPathComponent("DEV08-Fixture-" + id.uuidString)
                    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                    return try UserStorage(locations: StorageLocations(support: root, caches: root, temporary: root))
                }.value
            }
            #endif
            return try await UserStorage.openApplication()
        }
        opening = task
        do { return try await task.value }
        catch {
            if openGeneration == generation { opening = nil }
            throw error
        }
    }

    func toggle(_ id: NavigationID, label: String) async throws {
        guard pending.insert(id).inserted else { return }
        defer { pending.remove(id) }
        let store = try await database()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--dev08-favorite-error") { throw StorageError.full }
        #endif
        try await store.toggleFavorite(id, label: label, at: Date())
        revision += 1
    }
}

struct FavoriteControl: View {
    let id: NavigationID
    let name: String
    let language: AppLanguage
    var favorites: SearchFavorites

    @State private var saved: Bool?
    @State private var failed = false

    var body: some View {
        let action = language.text(saved == true ? .searchRemoveFavorite : .searchAddFavorite)
        DesignIconButton(title: action + ", " + name, symbol: saved == true ? "star.fill" : "star") {
            Task {
                do {
                    try await favorites.toggle(id, label: name)
                    failed = false
                    await read()
                } catch {
                    failed = true
                }
            }
        }
        .accessibilityValue(language.text(saved == true ? .searchSaved : .searchUnsaved))
        .accessibilityAddTraits(saved == true ? .isSelected : [])
        .accessibilityIdentifier("search.favorite." + id.value)
        .disabled(favorites.pending.contains(id))
        .task(id: favorites.revision) { await read() }
        .alert(language.text(.searchFavoriteError), isPresented: $failed) {
            Button(language.text(.commonClose), role: .cancel) {}
        }
    }

    private func read() async {
        do {
            let store = try await favorites.database()
            let current = try await store.isFavorite(id)
            try Task.checkCancellation()
            saved = current
        } catch {
            if !Task.isCancelled { saved = nil }
        }
    }
}

struct CelestialSearchScreen: View {
    let language: AppLanguage
    let engine: CelestialSearchEngine
    var favorites: SearchFavorites
    let favoritesOnly: Bool
    let active: Bool
    let observer: ObserverLocation?
    let initial: NavigationScreenState
    let save: (String, CelestialCategory) -> Void
    let open: (NavigationID) -> Void

    @AppStorage("starry.sky.time") private var savedTime = 0.0
    @Environment(\.designColors) private var colors
    @Environment(\.designHitTarget) private var hitTarget
    @Environment(\.designTheme) private var theme
    @FocusState private var typing: Bool
    @State private var query = ""
    @State private var category = CelestialCategory.all
    @State private var loaded = false
    @State private var page: CelestialPage?
    @State private var records: [FavoriteRow] = []
    @State private var nextFavorite: NavigationID?
    @State private var cursor: SearchCursor?
    @State private var favoriteCursor: NavigationID?
    @State private var retry = 0
    @State private var loading = true
    @State private var displayedRequest: Request?
    @State private var failure: MessageKey?
    @State private var observationService = SearchObservationService()
    @State private var observations: [SolarSystemBody: SearchObservation] = [:]

    private struct FavoriteRow: Identifiable {
        let record: FavoriteRecord
        let hit: CelestialHit?
        var id: NavigationID { record.id }
    }

    private struct Request: Equatable {
        let text: String
        let category: CelestialCategory
        let locale: String
        let cursor: SearchCursor?
        let favoriteCursor: NavigationID?
        let revision: Int?
        let retry: Int
    }

    private struct ObservationRequest: Equatable {
        let bodies: Set<SolarSystemBody>
        let observer: ObserverLocation?
        let fixedTime: Date?
        let powerSaving: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            if !favoritesOnly { filters }
            if let failure, displayedRequest == request {
                DesignCard {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        DesignStatePanel(status: .error, title: language.text(failure))
                            .accessibilityIdentifier("search.error")
                        Button(language.text(.searchRetry)) { retry += 1 }
                            .buttonStyle(DesignActionStyle())
                    }
                }
            } else if loading || displayedRequest != request {
                DesignCard {
                    DesignStatePanel(status: .loading, title: language.text(.searchLoading))
                        .accessibilityIdentifier("search.loading")
                }
            } else {
                if !favoritesOnly { searchStatus }
                results
                paging
            }
        }
        .onAppear {
            guard !loaded else { return }
            query = initial.query
            category = initial.filters.first.flatMap { CelestialCategory(rawValue: $0.value) } ?? .all
            loaded = true
        }
        .task(id: request) {
            guard let request else { return }
            await update(request)
        }
        .task(id: observationRequest) {
            guard let context = observationRequest else { return }
            await observe(context)
        }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            DesignCard {
                HStack(spacing: DesignTokens.Spacing.sm) {
                    DesignIcon("magnifyingglass").foregroundStyle(colors.textSecondary)
                    TextField(language.text(.searchPrompt), text: $query)
                        .focused($typing)
                        .submitLabel(.search)
                        .onSubmit { typing = false }
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .designFont(.body)
                        .frame(minHeight: hitTarget)
                        .accessibilityIdentifier("search.query")
                    if !query.isEmpty {
                        DesignIconButton(title: language.text(.searchClear), symbol: "xmark") { query = "" }
                            .accessibilityIdentifier("search.clear")
                    }
                }
            }
            Menu {
                Picker(language.text(.searchCategory), selection: $category) {
                    ForEach(CelestialCategory.allCases, id: \.self) { category in
                        Text(language.text(category.searchTitle)).tag(category)
                    }
                }
            } label: {
                Label(language.text(category.searchTitle), systemImage: "line.3.horizontal.decrease")
                    .frame(minHeight: hitTarget)
            }
            .buttonStyle(DesignActionStyle(kind: .chip))
            .accessibilityLabel(language.text(.searchCategory))
            .accessibilityValue(language.text(category.searchTitle))
            .accessibilityIdentifier("search.category")
        }
        .onChange(of: query) { _, _ in
            guard loaded else { return }
            cursor = nil
            save(query, category)
        }
        .onChange(of: language) { _, _ in cursor = nil }
        .onChange(of: category) { _, _ in
            guard loaded else { return }
            cursor = nil
            save(query, category)
        }
    }

    @ViewBuilder private var searchStatus: some View {
        if category != .solarSystem, page?.catalogAvailable == false {
            DesignCard {
                DesignStatePanel(status: .unavailable, title: language.text(.skyCatalogUnavailable))
                    .accessibilityIdentifier("search.unavailable")
            }
        }
        if page?.identity == .ambiguous {
            DesignCard { DesignStatePanel(status: .warning, title: language.text(.searchAmbiguous)) }
        }
    }

    private var results: some View {
        LazyVStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            if favoritesOnly {
                if records.isEmpty {
                    DesignCard { DesignStatePanel(status: .empty, title: language.text(.searchNoFavorites)) }
                }
                ForEach(records) { row in
                    let name = row.hit.map(title) ?? row.record.label ?? row.record.id.value
                    result(id: row.id, title: name, hit: row.hit)
                }
            } else if let page {
                if page.hits.isEmpty && (page.catalogAvailable || category == .solarSystem || category == .all) {
                    DesignCard {
                        DesignStatePanel(status: .empty, title: language.text(.searchEmpty))
                            .accessibilityIdentifier("search.empty")
                    }
                }
                ForEach(page.hits) { hit in result(id: hit.id, title: title(hit), hit: hit) }
            }
        }
    }

    private func title(_ hit: CelestialHit) -> String {
        hit.body.map { language.text($0.message) } ?? hit.name
    }

    private func result(id: NavigationID, title: String, hit: CelestialHit?) -> some View {
        DesignCard {
            HStack(alignment: .top, spacing: DesignTokens.Spacing.sm) {
                Button {
                    typing = false
                    open(id)
                } label: {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                        DesignListRow(title: title,
                                      detail: hit.map { language.text($0.category.searchTitle) } ?? language.text(.searchMissingFavorite),
                                      symbol: hit?.body == .sun ? "sun.max" : hit?.body == .moon ? "moon" : "sparkle",
                                      accessory: "chevron.forward")
                        if let designation = hit?.designation {
                            Text(verbatim: designation).environment(\.layoutDirection, .leftToRight)
                                .designFont(.secondary)
                        }
                        if let hit {
                            let observation = hit.body.flatMap { observations[$0] }
                            if let observation {
                                Text(language.text(observation.horizon.searchTitle))
                                    .designFont(.secondary)
                                    .foregroundStyle(colors.textSecondary)
                                if observation.solarSafety == .requiresSolarReview {
                                    Text(language.text(.searchSolarReview)).designFont(.caption)
                                        .foregroundStyle(colors.warning)
                                }
                            } else if hit.body == nil {
                                Text(language.text(.searchNoCalculation)).designFont(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("search.result." + id.value)
                FavoriteControl(id: id, name: title, language: language, favorites: favorites)
            }
        }
    }

    @ViewBuilder private var paging: some View {
        if cursor != nil || favoriteCursor != nil {
            Button(language.text(.searchFirstPage)) { cursor = nil; favoriteCursor = nil }
                .buttonStyle(DesignActionStyle())
        }
        if let next = page?.next, !favoritesOnly {
            Button(language.text(.searchNextPage)) { cursor = next }
                .buttonStyle(DesignActionStyle())
        }
        if let nextFavorite, favoritesOnly {
            Button(language.text(.searchNextPage)) { favoriteCursor = nextFavorite }
                .buttonStyle(DesignActionStyle())
        }
    }

    private var request: Request? {
        guard loaded, active else { return nil }
        return Request(text: query, category: category, locale: language.rawValue, cursor: cursor,
                       favoriteCursor: favoriteCursor, revision: favoritesOnly ? favorites.revision : nil, retry: retry)
    }

    private func update(_ requested: Request) async {
        loading = true
        failure = nil
        observations = [:]
        do {
            if favoritesOnly {
                let store = try await favorites.database()
                let page = try await store.favorites(after: requested.favoriteCursor)
                var resolved: [FavoriteRow] = []
                for favorite in page.records {
                    try Task.checkCancellation()
                    let hit = try await engine.object(favorite.id, locale: requested.locale)
                    resolved.append(FavoriteRow(record: favorite, hit: hit))
                }
                guard request == requested else { return }
                records = resolved
                nextFavorite = page.next
            } else {
                if !requested.text.isEmpty { try await Task.sleep(for: .milliseconds(160)) }
                let query = try CelestialQuery(requested.text, locale: requested.locale, category: requested.category)
                let result = try await engine.search(query, after: requested.cursor)
                try Task.checkCancellation()
                guard request == requested else { return }
                page = result
            }
            displayedRequest = requested
            loading = false
        } catch {
            guard !Task.isCancelled, request == requested else { return }
            displayedRequest = requested
            failure = error as? CelestialSearchError == .invalidQuery ? .searchInvalid : .searchFailed
            loading = false
        }
    }

    private var observationRequest: ObservationRequest? {
        guard active, !loading, displayedRequest == request, failure == nil else { return nil }
        let hits = favoritesOnly ? records.compactMap(\.hit) : page?.hits ?? []
        return ObservationRequest(bodies: Set(hits.compactMap(\.body)), observer: observer,
                                  fixedTime: SkyMapScreen.observationTime(savedTime), powerSaving: theme == .powerSaving)
    }

    private func observe(_ context: ObservationRequest) async {
        guard !context.bodies.isEmpty else { return }
        let interval: Double = context.powerSaving ? 60 : 30
        loop: repeat {
            let now = Date()
            let instant = context.fixedTime ?? Date(timeIntervalSince1970: floor(now.timeIntervalSince1970 / interval) * interval)
            do {
                let result = try await observationService.observations(for: context.bodies, observer: context.observer,
                                                                      at: instant, now: now)
                try Task.checkCancellation()
                guard observationRequest == context else { return }
                observations = result
                guard context.fixedTime == nil || context.observer?.measuredAt != nil else { break loop }
                try await Task.sleep(for: .seconds(interval))
            } catch { return }
        } while !Task.isCancelled
    }
}

extension CelestialCategory {
    var searchTitle: MessageKey {
        switch self {
        case .all: .searchAll
        case .solarSystem: .searchSolarSystem
        case .star: .skyStars
        case .constellation: .skyConstellations
        case .galaxy: .searchGalaxies
        case .nebula: .searchNebulae
        case .cluster: .searchClusters
        case .deepSky: .skyDeepSky
        case .meteorShower: .searchMeteors
        case .comet: .searchComets
        case .minorPlanet: .searchMinorPlanets
        case .artificialSatellite: .searchArtificialSatellites
        case .naturalSatellite: .searchNaturalSatellites
        case .phenomenon: .searchPhenomena
        }
    }
}

private extension SearchHorizon {
    var searchTitle: MessageKey {
        switch self {
        case .above: .skyAboveStatus
        case .below: .skyBelowStatus
        case .onHorizon: .searchOnHorizon
        case .locationRequired: .skyLocationRequired
        case .modelOutOfRange: .skyTimeUnavailable
        case .stale: .searchStale
        case .unavailable: .searchNoCalculation
        }
    }
}
