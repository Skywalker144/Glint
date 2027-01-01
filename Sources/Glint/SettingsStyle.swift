import SwiftUI
import AppKit

enum SettingsPalette {
    static let background = Design.background
    static let sidebar = Color(nsColor: .adaptive(0xf3f3f6, 0x1a1a1d))
    static let card = Design.surface
    static let control = Design.surface
    static let hover = Design.hover
    static let border = Design.border
    static let secondary = Color(nsColor: .secondaryLabelColor)
    static let focus = Design.accent
    static let shadow = Color.black.opacity(0.03)
}

struct SettingsCard<Content: View>: View {
    var padding: CGFloat = Design.cardPadding
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Design.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(SettingsPalette.card, in: shape)
            .overlay(shape.strokeBorder(SettingsPalette.border, lineWidth: 1))
    }
}

struct SettingsDivider: View {
    var body: some View {
        Rectangle().fill(Design.separator).frame(height: 1)
    }
}

struct SettingsNavigationStyle: ButtonStyle {
    let selected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState<Bool> private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Design.navRadius, style: .continuous)
        let hoverAlpha: Double = selected ? 0 : (configuration.isPressed ? 0.1 : hovering ? 0.06 : 0)
        configuration.label
            .font(.system(size: 13, weight: selected ? .semibold : .medium))
            .foregroundStyle(selected ? Color.primary : SettingsPalette.secondary)
            .padding(.horizontal, 10).frame(height: 34)
            .background {
                ZStack {
                    shape.fill(Design.accent.opacity(selected ? 0.14 : 0))
                    shape.fill(Color.primary.opacity(hoverAlpha))
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: selected)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
            }
            .overlay {
                shape.strokeBorder(Design.accent.opacity(selected ? 0.28 : 0), lineWidth: 1)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: selected)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
            .contentShape(shape)
            .onHover { hovering = $0 }
    }
}

struct GlintToggle: View {
    let title: String
    var detail = ""
    var symbol: String? = nil
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        HStack(spacing: 12) {
            if let symbol {
                let badgeShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                Image(systemName: symbol).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isOn && enabled ? Design.accent : SettingsPalette.secondary)
                    .frame(width: 28, height: 28)
                    .background(isOn && enabled ? Design.accent.opacity(0.12) : Design.subtle, in: badgeShape)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(Design.accent).controlSize(.small)
        }.frame(minHeight: 32).opacity(enabled ? 1 : 0.45)
    }
}

struct StatusPill: View {
    let text: String
    var symbol: String? = nil
    var tint: Color = Design.accent

    var body: some View {
        HStack(spacing: 5) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
            }
            Text(text).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(tint)
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background(tint.opacity(0.12), in: Capsule())
    }
}
