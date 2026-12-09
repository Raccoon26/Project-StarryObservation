import SwiftUI
import StarryCore

struct DesignPalette {
    let background, surface, card, elevated: Color
    let primary, accent, primaryButton, onPrimaryButton: Color
    let text, textSecondary, textMuted, border: Color
    let success, warning, error, info: Color
    let skyGrid, constellationLine, selectedObject: Color

    static func power(background: Color, text: Color, secondary: Color, control: Color) -> Self {
        // Secondary gray is suitable on black. Controls and cards use the brighter text role.
        Self(background: background, surface: control, card: control, elevated: control,
             primary: text, accent: secondary, primaryButton: control, onPrimaryButton: text,
             text: text, textSecondary: text, textMuted: text, border: secondary,
             success: text, warning: text, error: text, info: text,
             skyGrid: secondary, constellationLine: text, selectedObject: text)
    }
}

extension Color {
    init(designRGB value: UInt32) {
        self.init(.sRGB, red: Double((value >> 16) & 255) / 255,
                  green: Double((value >> 8) & 255) / 255,
                  blue: Double(value & 255) / 255, opacity: 1)
    }
}

enum DesignTheme: String, CaseIterable, Identifiable {
    case standard, nightRed, powerSaving

    var id: Self { self }
    var titleKey: String { titleMessage.rawValue }
    var titleMessage: MessageKey {
        switch self {
        case .standard: .themeStandard
        case .nightRed: .themeNightRed
        case .powerSaving: .themePowerSaving
        }
    }

    var palette: DesignPalette {
        switch self {
        case .standard: .dark
        case .nightRed: .nightRed
        case .powerSaving: .powerSaving
        }
    }
}

private struct DesignThemeKey: EnvironmentKey {
    static let defaultValue = DesignTheme.standard
}

private struct GloveModeKey: EnvironmentKey {
    static let defaultValue = false
}

private struct DesignLanguageKey: EnvironmentKey {
    static let defaultValue = AppLanguage.japanese
}

extension EnvironmentValues {
    var designTheme: DesignTheme {
        get { self[DesignThemeKey.self] }
        set { self[DesignThemeKey.self] = newValue }
    }

    var gloveMode: Bool {
        get { self[GloveModeKey.self] }
        set { self[GloveModeKey.self] = newValue }
    }

    var designLanguage: AppLanguage {
        get { self[DesignLanguageKey.self] }
        set { self[DesignLanguageKey.self] = newValue }
    }

    var designColors: DesignPalette { designTheme.palette }
    var designHitTarget: CGFloat {
        gloveMode ? DesignTokens.Controls.gloveModeMinimumHitTarget : DesignTokens.Controls.minimumHitTarget
    }
}

enum DesignTextRole {
    case largeTitle, title, section, body, secondary, caption, metric

    var size: CGFloat {
        switch self {
        case .largeTitle: DesignTokens.Typography.largeTitle
        case .title, .metric: DesignTokens.Typography.title
        case .section: DesignTokens.Typography.section
        case .body: DesignTokens.Typography.body
        case .secondary: DesignTokens.Typography.secondary
        case .caption: DesignTokens.Typography.caption
        }
    }

    var relativeStyle: Font.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title, .metric: .title2
        case .section: .headline
        case .body: .body
        case .secondary: .subheadline
        case .caption: .caption
        }
    }

    var weight: Font.Weight {
        switch self {
        case .largeTitle: .bold
        case .title, .section, .metric: .semibold
        default: .regular
        }
    }
}

private struct DesignTypography: ViewModifier {
    @ScaledMetric private var size: CGFloat
    let role: DesignTextRole
    let weight: Font.Weight?

    init(_ role: DesignTextRole, weight: Font.Weight?) {
        self.role = role
        self.weight = weight
        _size = ScaledMetric(wrappedValue: role.size, relativeTo: role.relativeStyle)
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight ?? role.weight))
            .monospacedDigitIfMetric(role == .metric)
    }
}

extension View {
    func designFont(_ role: DesignTextRole, weight: Font.Weight? = nil) -> some View {
        modifier(DesignTypography(role, weight: weight))
    }

    @ViewBuilder fileprivate func monospacedDigitIfMetric(_ metric: Bool) -> some View {
        if metric { monospacedDigit() } else { self }
    }
}
