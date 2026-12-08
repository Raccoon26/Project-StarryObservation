import SwiftUI

struct DesignActionStyle: ButtonStyle {
    enum Kind { case primary, secondary, destructive, chip }
    var kind: Kind = .secondary

    @Environment(\.designTheme) private var theme
    @Environment(\.designColors) private var colors
    @Environment(\.designHitTarget) private var hitTarget
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        let strong = kind == .primary
        let fill = strong && enabled ? colors.primaryButton : colors.surface
        let ink = strong && enabled ? colors.onPrimaryButton : (kind == .destructive ? colors.error : colors.text)
        let border = contrast == .increased || kind == .chip ? colors.selectedObject : colors.border
        configuration.label
            .designFont(kind == .chip ? .secondary : .body, weight: .semibold)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DesignTokens.Spacing.md)
            .padding(.vertical, DesignTokens.Spacing.sm)
            .frame(minWidth: hitTarget,
                   minHeight: strong ? max(hitTarget, DesignTokens.Controls.primaryButtonMinHeight) : hitTarget)
            .foregroundStyle(enabled ? ink : colors.textMuted)
            .background {
                if strong && enabled && theme == .standard {
                    outline.fill(LinearGradient(colors: [fill, colors.elevated], startPoint: .topLeading,
                                                endPoint: .bottomTrailing))
                } else {
                    outline.fill(fill)
                }
            }
            .overlay { outline.strokeBorder(configuration.isPressed ? colors.selectedObject : border,
                                            lineWidth: DesignTokens.Controls.borderWidth) }
            .contentShape(outline)
    }

    private var outline: RoundedRectangle {
        RoundedRectangle(cornerRadius: kind == .chip ? DesignTokens.Radius.pill : DesignTokens.Radius.control)
    }
}

struct DesignIconButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    @Environment(\.designColors) private var colors
    @Environment(\.designHitTarget) private var hitTarget

    var body: some View {
        Button(action: action) {
            DesignIcon(symbol)
                .frame(width: hitTarget, height: hitTarget)
                .foregroundStyle(colors.text)
                .background(colors.surface, in: Circle())
                .overlay { Circle().strokeBorder(colors.border, lineWidth: DesignTokens.Controls.borderWidth) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
    }
}

struct DesignIcon: View {
    let name: String
    var size: CGFloat = DesignTokens.Controls.standardIcon

    init(_ name: String, size: CGFloat = DesignTokens.Controls.standardIcon) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size, weight: .medium))
            .accessibilityHidden(true)
    }
}

struct DesignDivider: View {
    @Environment(\.designColors) private var colors
    var body: some View {
        Rectangle().fill(colors.border)
            .frame(height: DesignTokens.Controls.borderWidth)
            .accessibilityHidden(true)
    }
}

struct DesignListRow: View {
    let title: String
    var detail: String? = nil
    var symbol: String? = nil
    var accessory: String? = nil

    @Environment(\.designHitTarget) private var hitTarget
    @Environment(\.designColors) private var colors

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            if let symbol {
                DesignIcon(symbol)
                    .frame(width: hitTarget, height: hitTarget)
                    .foregroundStyle(colors.selectedObject)
                    .background(colors.elevated, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.small))
            }
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text(title).designFont(.body, weight: .semibold).foregroundStyle(colors.text)
                if let detail {
                    Text(detail).designFont(.secondary).foregroundStyle(colors.textSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let accessory { DesignIcon(accessory, size: DesignTokens.Typography.secondary).foregroundStyle(colors.selectedObject) }
        }
        .frame(maxWidth: .infinity, minHeight: hitTarget, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct DesignSettingsRow: View {
    let title: String
    let symbol: String
    var detail: String? = nil
    var selected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DesignListRow(title: title, detail: detail, symbol: symbol,
                          accessory: selected ? "checkmark.circle.fill" : nil)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct DesignFilterChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: selected ? "checkmark.circle.fill" : "circle")
        }
        .buttonStyle(DesignActionStyle(kind: .chip))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct DesignSegmentedControl<Option: Identifiable & Equatable>: View {
    let title: String
    let options: [Option]
    let label: (Option) -> String
    @Binding var selection: Option

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            ForEach(options) { option in
                DesignFilterChip(title: label(option), selected: option == selection) {
                    selection = option
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(title))
    }
}

struct DesignToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title).designFont(.body).fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(DesignToggleStyle())
    }
}

private struct DesignToggleStyle: ToggleStyle {
    @Environment(\.designColors) private var colors
    @Environment(\.designHitTarget) private var hitTarget

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: DesignTokens.Spacing.md) {
                configuration.label
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    if configuration.isOn { Spacer(minLength: 0) }
                    DesignIcon(configuration.isOn ? "checkmark" : "minus", size: DesignTokens.Typography.caption)
                        .foregroundStyle(colors.surface)
                        .frame(width: DesignTokens.Controls.standardIcon, height: DesignTokens.Controls.standardIcon)
                        .background(configuration.isOn ? colors.onPrimaryButton : colors.textMuted, in: Circle())
                    if !configuration.isOn { Spacer(minLength: 0) }
                }
                .padding(DesignTokens.Spacing.xs)
                .frame(width: DesignTokens.Controls.minimumHitTarget)
                .background(configuration.isOn ? colors.primaryButton : colors.elevated, in: Capsule())
                .overlay { Capsule().strokeBorder(colors.border, lineWidth: DesignTokens.Controls.borderWidth) }
            }
            .frame(minHeight: hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
        }
    }
}

struct DesignNumericInput: View {
    let title: String
    @Binding var value: Double
    @Environment(\.designHitTarget) private var hitTarget

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(title).designFont(.secondary)
            TextField(title, value: $value, format: .number)
                .keyboardType(.decimalPad)
                .designFont(.metric)
                .frame(minHeight: hitTarget)
                .accessibilityLabel(Text(title))
        }
    }
}

struct DesignSlider: View {
    let title: String
    @Binding var value: Double
    let bounds: ClosedRange<Double>
    @Environment(\.designHitTarget) private var hitTarget
    @Environment(\.designColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(title).designFont(.secondary)
            Slider(value: $value, in: bounds) { Text(title) }
                .tint(colors.selectedObject)
                .frame(minHeight: hitTarget)
        }
    }
}

struct DesignSearchField: View {
    let title: String
    @Binding var query: String
    @Environment(\.designHitTarget) private var hitTarget
    @Environment(\.designColors) private var colors

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            DesignIcon("magnifyingglass")
            TextField(title, text: $query)
                .submitLabel(.search)
                .accessibilityLabel(Text(title))
                .designFont(.body)
        }
        .padding(.horizontal, DesignTokens.Spacing.md)
        .frame(minHeight: hitTarget)
        .background(colors.surface, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.control))
        .overlay { RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
            .strokeBorder(colors.border, lineWidth: DesignTokens.Controls.borderWidth) }
    }
}
