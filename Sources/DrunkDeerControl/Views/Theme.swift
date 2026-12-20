import SwiftUI

extension Color {
    /// Amber brand accent (#F2A33A).
    static let deerAccent = Color(red: 0.949, green: 0.639, blue: 0.227)
}

/// The seven palette colours of the A75 lighting settings, shared by the Lighting tab and the
/// status-bar popover quick controls.
enum LightingPalette {
    static let colors: [Color] = [
        Color(red: 1.0, green: 0.0, blue: 0.0),
        Color(red: 0.0, green: 0.85, blue: 0.0),
        Color(red: 0.0, green: 0.25, blue: 1.0),
        Color(red: 1.0, green: 0.85, blue: 0.0),
        Color(red: 1.0, green: 0.0, blue: 1.0),
        Color(red: 0.0, green: 0.85, blue: 1.0),
        Color.white,
    ]
    static let names = ["Красный", "Зелёный", "Синий", "Жёлтый", "Пурпурный", "Голубой", "Белый"]

    static func color(_ index: Int) -> Color {
        colors.indices.contains(index) ? colors[index] : .clear
    }

    static func name(_ index: Int) -> String {
        names.indices.contains(index) ? L10n.catalog(names[index]) : "—"
    }
}

extension View {
    /// macOS 26/27 Liquid Glass card used for every settings surface.
    func deerCard(padding: CGFloat = 16, cornerRadius: CGFloat = 22) -> some View {
        self
            .padding(padding)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Amber-tinted Liquid Glass button. Prominent buttons keep black text for readable contrast
/// on the amber surface; secondary buttons use regular glass.
struct DeerGlassButtonStyle: ButtonStyle {
    var prominent: Bool = false
    var fullWidth: Bool = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let tint = Color.deerAccent.opacity(isEnabled ? 1.0 : 0.38)
        var glass: Glass = prominent ? .regular.tint(tint) : .regular
        glass = glass.interactive(isEnabled)
        return configuration.label
            .font(.system(size: 13, weight: prominent ? .semibold : .medium))
            .foregroundStyle(prominent && isEnabled ? Color.black : Color.primary)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 32)
            .glassEffect(glass, in: Capsule())
            .opacity(configuration.isPressed ? 0.82 : (isEnabled ? 1 : 0.6))
            .contentShape(Capsule())
    }
}

/// Ambient background behind the glass layers. Keeps enough colour and depth for Liquid Glass
/// to refract, in both dark and light appearances.
struct AppBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(red: 0.055, green: 0.065, blue: 0.105), Color(red: 0.085, green: 0.095, blue: 0.155)]
                    : [Color(red: 0.94, green: 0.945, blue: 0.975), Color(red: 0.855, green: 0.885, blue: 0.955)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color.deerAccent.opacity(colorScheme == .dark ? 0.26 : 0.32))
                .frame(width: 430, height: 430)
                .blur(radius: 95)
                .offset(x: -250, y: -240)
            Circle()
                .fill(Color(red: 0.27, green: 0.43, blue: 0.96).opacity(colorScheme == .dark ? 0.28 : 0.30))
                .frame(width: 520, height: 520)
                .blur(radius: 110)
                .offset(x: 300, y: 230)
            Circle()
                .fill(Color(red: 0.62, green: 0.34, blue: 0.90).opacity(colorScheme == .dark ? 0.18 : 0.16))
                .frame(width: 360, height: 360)
                .blur(radius: 110)
                .offset(x: 240, y: -250)
        }
        .ignoresSafeArea()
    }
}

struct SectionHeader: View {
    let title: String
    let subtitle: String

    init(_ title: String, _ subtitle: String) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 21, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }
}

struct PanelSlider: View {
    let title: String
    let valueText: String
    let range: ClosedRange<Double>
    let step: Double
    @Binding var value: Double
    var disabled: Bool = false
    var dimmed: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.callout)
                    .foregroundStyle(disabled ? .secondary : .primary)
                Spacer()
                Text(valueText)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range, step: step)
                .tint(.deerAccent)
                .disabled(disabled)
                .accessibilityLabel(Text(title))
                .accessibilityValue(Text(valueText))
        }
        .opacity(dimmed ? 0.5 : 1)
    }
}

struct PillLabel: View {
    let text: String
    var color: Color = .deerAccent

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .glassEffect(.regular.tint(color.opacity(0.38)), in: Capsule())
            .foregroundStyle(color)
    }
}
