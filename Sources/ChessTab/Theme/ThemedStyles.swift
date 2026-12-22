import SwiftUI

/// Temalı kart zemini.
@MainActor
struct CardBackground: ViewModifier {
    @Environment(\.boardTheme) private var theme

    func body(content: Content) -> some View {
        content.background { CardShape(theme: theme) }
    }
}

private struct CardShape: View {
    let theme: BoardTheme

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(theme.surface)
            .shadow(color: Color.black.opacity(theme.isDark ? 0.28 : 0.09), radius: 3, x: 0, y: 1)
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(theme.text.opacity(theme.isDark ? 0.10 : 0.09), lineWidth: 1)
            }
    }
}

extension View {
    @MainActor func card() -> some View { modifier(CardBackground()) }
}

/// Uygulamanın düğmesi. `prominent`: ekranın tek asıl eylemi.
@MainActor
struct ThemedButtonStyle: ButtonStyle {
    private let prominent: Bool

    init(prominent: Bool = false) { self.prominent = prominent }

    func makeBody(configuration: Configuration) -> some View {
        ThemedButtonBody(label: configuration.label, isPressed: configuration.isPressed, prominent: prominent)
    }
}

private struct ThemedButtonBody<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let prominent: Bool
    @Environment(\.boardTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    init(label: Label, isPressed: Bool, prominent: Bool) {
        self.label = label
        self.isPressed = isPressed
        self.prominent = prominent
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 7, style: .continuous) }

    var body: some View {
        label
            .font(.system(size: 12.5, weight: prominent ? .semibold : .medium))
            .foregroundStyle(prominent ? theme.onAccent : theme.text)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background { fill }
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(isPressed && !reduceMotion ? 0.975 : 1)
            .animation(.easeOut(duration: 0.12), value: isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovering)
            .onHover { isHovering = $0 }
    }

    private var fill: some View {
        shape
            .fill(prominent ? theme.accent : theme.text.opacity(plainOpacity))
            .overlay { shape.fill(Color.white.opacity(prominent && highlighted && !isPressed ? 0.12 : 0)) }
            .overlay { shape.fill(Color.black.opacity(prominent && isPressed ? 0.14 : 0)) }
            .overlay { shape.strokeBorder(theme.text.opacity(prominent ? 0 : 0.14), lineWidth: 1) }
    }

    private var highlighted: Bool { isHovering && isEnabled }

    private var plainOpacity: Double {
        if isPressed { return 0.18 }
        return highlighted ? 0.12 : 0.06
    }
}
