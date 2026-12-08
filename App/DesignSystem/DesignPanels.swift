import SwiftUI

struct DesignCard<Content: View>: View {
    var emphasized = false
    @ViewBuilder let content: Content

    @Environment(\.designTheme) private var theme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let colors = theme.palette
        let shape = RoundedRectangle(cornerRadius: DesignTokens.Radius.card)
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DesignTokens.Spacing.md)
            .foregroundStyle(colors.text)
            .background {
                if emphasized && theme != .powerSaving {
                    shape.fill(LinearGradient(colors: [colors.elevated, colors.card, colors.surface],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                } else {
                    shape.fill(colors.card)
                }
            }
            .overlay {
                shape.strokeBorder(emphasized || contrast == .increased ? colors.selectedObject : colors.border,
                                   lineWidth: DesignTokens.Controls.borderWidth)
            }
    }
}

struct DesignSectionHeader: View {
    let title: String
    var symbol: String? = nil

    @Environment(\.designColors) private var colors

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            if let symbol { DesignIcon(symbol, size: DesignTokens.Typography.section).foregroundStyle(colors.selectedObject) }
            Text(title).designFont(.section)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

enum DesignStatus {
    case loading, empty, error, permissionDenied, offline, unavailable, warning, info, success

    var symbol: String {
        switch self {
        case .loading: "hourglass"
        case .empty: "tray"
        case .error: "xmark.octagon"
        case .permissionDenied: "lock.shield"
        case .offline: "wifi.slash"
        case .unavailable: "minus.circle"
        case .warning: "exclamationmark.triangle"
        case .info: "info.circle"
        case .success: "checkmark.circle"
        }
    }

    func ink(_ colors: DesignPalette) -> Color {
        switch self {
        case .error, .permissionDenied: colors.error
        case .warning: colors.warning
        case .success: colors.success
        default: colors.info
        }
    }
}

struct DesignStatusBadge: View {
    let status: DesignStatus
    let title: String
    @Environment(\.designColors) private var colors

    var body: some View {
        Label(title, systemImage: status.symbol)
            .designFont(.caption, weight: .semibold)
            .foregroundStyle(status.ink(colors))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DesignTokens.Spacing.sm)
            .padding(.vertical, DesignTokens.Spacing.xs)
            .background(colors.surface, in: Capsule())
    }
}

/// Shared loading, empty, error, permission, offline, unavailable and feedback content.
struct DesignStatePanel: View {
    let status: DesignStatus
    let title: String
    var detail: String? = nil
    @Environment(\.designColors) private var colors

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.sm) {
            if status == .loading {
                DesignProgress(title: title, amount: nil)
            } else {
                DesignIcon(status.symbol, size: DesignTokens.Typography.section)
                    .foregroundStyle(status.ink(colors))
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    Text(title).designFont(.body, weight: .semibold)
                    if let detail { Text(detail).designFont(.secondary).foregroundStyle(colors.textSecondary) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct DesignProgress: View {
    let title: String
    /// Nil is an indeterminate operation, including any open-ended capture.
    var amount: Double?

    @Environment(\.designColors) private var colors

    var body: some View {
        Group {
            if let amount, amount.isFinite {
                ProgressView(value: min(1, max(0, amount))) { Text(title).designFont(.secondary) }
            } else {
                HStack(spacing: DesignTokens.Spacing.sm) {
                    ProgressView().accessibilityHidden(true)
                    Text(title).designFont(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .tint(colors.selectedObject)
    }
}

extension View {
    func designConfirmation(
        _ title: String, explanation: String, confirm: String, cancel: String,
        isPresented: Binding<Bool>, destructive: Bool = false, action: @escaping () -> Void
    ) -> some View {
        confirmationDialog(Text(title), isPresented: isPresented, titleVisibility: .visible) {
            Button(confirm, role: destructive ? .destructive : nil, action: action)
            Button(cancel, role: .cancel) {}
        } message: {
            Text(explanation)
        }
    }
}

enum ObservationCardKind {
    case object, recommendation, record, equipment

    var symbol: String {
        switch self {
        case .object: "sparkle.magnifyingglass"
        case .recommendation: "star.fill"
        case .record: "clock.arrow.circlepath"
        case .equipment: "scope"
        }
    }
}

struct ObservationCard<Content: View>: View {
    let kind: ObservationCardKind
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        DesignCard(emphasized: kind == .recommendation) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                DesignSectionHeader(title: title, symbol: kind.symbol)
                content
            }
        }
    }
}

struct ObservationMetric: View {
    let title: String
    let value: String
    @Environment(\.designColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(title).designFont(.caption).foregroundStyle(colors.textSecondary)
            Text(value).designFont(.metric)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

struct CoordinateDisplay: View {
    var azimuth: ObservationMetric
    var altitude: ObservationMetric

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DesignTokens.Spacing.lg) {
                azimuth.fixedSize(horizontal: true, vertical: false)
                altitude.fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading) { azimuth; altitude }
        }
    }
}

struct CaptureStatusPanel: View {
    let elapsed: String
    let elapsedTitle: String
    let progressTitle: String
    var completion: Double?

    var body: some View {
        DesignCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                ObservationMetric(title: elapsedTitle, value: elapsed)
                DesignProgress(title: progressTitle, amount: completion)
            }
        }
    }
}

struct DesignShutterButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.designColors) private var colors
    @Environment(\.designHitTarget) private var hitTarget
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let diameter = max(hitTarget, DesignTokens.Controls.shutterDiameter)
        Button(action: action) {
            Circle().fill(enabled ? colors.onPrimaryButton : colors.textMuted)
                .padding(DesignTokens.Spacing.sm)
                .frame(width: diameter, height: diameter)
                .background(colors.primaryButton, in: Circle())
                .overlay { Circle().strokeBorder(colors.selectedObject, lineWidth: DesignTokens.Controls.borderWidth) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
    }
}

struct DesignCaptureControls: View {
    let title: String
    let shutter: () -> Void

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.xs) {
            DesignShutterButton(title: title, action: shutter)
            Text(title).designFont(.caption).accessibilityHidden(true)
        }
    }
}

struct StorageUsageDisplay: View {
    let title: String
    let summary: String
    var fraction: Double?

    var body: some View {
        DesignCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                ObservationMetric(title: title, value: summary)
                if let fraction, fraction.isFinite {
                    DesignProgress(title: title, amount: fraction)
                }
            }
        }
    }
}

struct ObservationImage: View {
    let image: Image?
    let accessibilityTitle: String
    enum Presentation { case thumbnail, preview }
    var presentation: Presentation

    @Environment(\.designColors) private var colors

    var body: some View {
        Group {
            if let image {
                if presentation == .thumbnail {
                    image.resizable().scaledToFill().frame(width: thumbnail, height: thumbnail).clipped()
                } else {
                    image.resizable().scaledToFit()
                }
            } else {
                DesignIcon("photo")
                    .frame(minWidth: thumbnail, minHeight: thumbnail)
                    .frame(maxWidth: presentation == .preview ? .infinity : thumbnail)
                    .foregroundStyle(colors.textSecondary)
                    .background(colors.surface)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.control))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityTitle))
    }

    private var thumbnail: CGFloat { DesignTokens.Controls.gloveModeMinimumHitTarget }
}
