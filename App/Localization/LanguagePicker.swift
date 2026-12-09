import SwiftUI
import StarryCore

struct LanguagePicker: View {
    @Binding var language: AppLanguage
    let back: () -> Void

    @Environment(\.designColors) private var colors
    @Environment(\.designHitTarget) private var hitTarget
    @State private var query = ""
    @FocusState private var searching: Bool

    private let registry = LocaleRegistry.standard

    var body: some View {
        let entries = registry.selectable.filter { $0.matches(query, in: language.rawValue) }
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            DesignPageHeader(title: language.text(.language), backTitle: language.text(.commonBack), back: back)
                .padding(DesignTokens.Spacing.sm)
                .background { DesignSkyBackdrop() }
            DesignStatePanel(status: .info, title: language.text(.languageOffline))

            DesignCard(emphasized: true) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    DesignSectionHeader(title: language.text(.languageInstalled), symbol: "globe")
                    HStack(spacing: DesignTokens.Spacing.sm) {
                        DesignIcon("magnifyingglass")
                            .foregroundStyle(colors.textSecondary)
                            .accessibilityHidden(true)
                        TextField("", text: $query,
                                  prompt: Text(language.text(.languageSearch)).foregroundStyle(colors.textSecondary))
                            .designFont(.body)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .submitLabel(.search)
                            .focused($searching)
                            .onSubmit { searching = false }
                            .accessibilityLabel(language.text(.languageSearch))
                            .accessibilityIdentifier("language.search")
                    }
                    .padding(.horizontal, DesignTokens.Spacing.sm)
                    .frame(minHeight: hitTarget)
                    .background(colors.elevated, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.control))

                    if entries.isEmpty {
                        DesignStatePanel(status: .empty, title: language.text(.languageNoResults))
                            .accessibilityIdentifier("language.empty")
                    } else {
                        if !LocaleSearch.normalized(query, language: language.rawValue).isEmpty {
                            Text(language.count(.languageMatches, entries.count))
                                .designFont(.secondary)
                                .foregroundStyle(colors.textSecondary)
                                .accessibilityIdentifier("language.count")
                        }
                        LazyVStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                            ForEach(entries) { entry in
                                if entry.id != entries.first?.id { DesignDivider() }
                                let localized = entry.name(in: language.rawValue)
                                DesignSettingsRow(title: entry.autonym, symbol: "globe",
                                                  detail: localized == entry.autonym ? nil : localized,
                                                  selected: language.rawValue == entry.id) {
                                    searching = false
                                    if let selected = AppLanguage(rawValue: entry.id) { language = selected }
                                }
                                .accessibilityIdentifier("language.option.\(entry.id)")
                            }
                        }
                    }
                }
            }
        }
        .padding(DesignTokens.Spacing.screenInset)
    }
}
