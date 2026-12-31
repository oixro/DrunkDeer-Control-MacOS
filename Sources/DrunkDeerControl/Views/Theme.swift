import AppKit
import Combine
import DrunkDeerKit
import SwiftUI

/// Lightweight hover flag used by glass controls (kept as an ObservableObject so the hover
/// transition works without `@State` macros).
final class DeerHoverState: ObservableObject {
    @Published var hovering = false
}

extension Color {
    /// Amber brand accent (#F2A33A).
    static let deerAccent = Color(red: 0.949, green: 0.639, blue: 0.227)
}

/// SwiftUI colour for an RRGGBB hex string. The hex is normalised with
/// `EqualizerLayout.normalizedSolidColorHex` (`#`/whitespace stripped, uppercased, invalid or
/// missing → `00FF00`), so swatches, the ColorPicker and the keyboard all agree.
func colorFromHex(_ hex: String) -> Color {
    let normalized = EqualizerLayout.normalizedSolidColorHex(hex)
    guard let value = UInt32(normalized, radix: 16) else {
        return Color(red: 0, green: 1, blue: 0)
    }
    return Color(
        red: Double((value >> 16) & 0xFF) / 255.0,
        green: Double((value >> 8) & 0xFF) / 255.0,
        blue: Double(value & 0xFF) / 255.0
    )
}

/// RRGGBB hex string for a SwiftUI colour converted to sRGB (nil when conversion fails).
func hexString(from color: Color) -> String? {
    guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
    let r = Int((min(max(rgb.redComponent, 0), 1) * 255).rounded())
    let g = Int((min(max(rgb.greenComponent, 0), 1) * 255).rounded())
    let b = Int((min(max(rgb.blueComponent, 0), 1) * 255).rounded())
    return String(format: "%02X%02X%02X", r, g, b)
}

/// The seven palette colours of the A75 lighting settings, shared by the Lighting tab and the
/// status-bar popover quick controls.
enum LightingPalette {
    /// RRGGBB hex values of the seven palette colours, shared by custom lighting and the
    /// equalizer colour controls (both in the Lighting tab and in the menu bar popover).
    static let hexColors = ["FF0000", "00FF00", "0000FF", "FFFF00", "FF00FF", "00FFFF", "FFFFFF"]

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

/// Height of a glass control for the current `controlSize` (compact 32, regular 40, large 48).
func deerControlHeight(for controlSize: ControlSize) -> CGFloat {
    switch controlSize {
    case .mini: return 28
    case .small: return 32
    case .large: return 48
    default: return 40
    }
}

extension View {
    /// Plain content surface: a thin tinted fill and hairline border. Large panels and cards stay
    /// non-glass; glass is reserved for controls (buttons, tabs, menus, sliders, toggles) and
    /// toasts/dialogs.
    func deerPanel(padding: CGFloat = 16, cornerRadius: CGFloat = 20) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.7)
            )
    }
}

/// Liquid Glass button. The height follows `controlSize` (`.mini` 28, `.small` 32,
/// `.regular` 40, `.large` 48). Prominent buttons are tinted with the amber accent and keep
/// black text; secondary buttons use regular glass. Hover/press have a spring scale response
/// that is disabled when Reduce Motion is on.
struct DeerGlassButtonStyle: ButtonStyle {
    var prominent: Bool = false
    var fullWidth: Bool = false

    init(prominent: Bool = false, fullWidth: Bool = false) {
        self.prominent = prominent
        self.fullWidth = fullWidth
    }

    func makeBody(configuration: Configuration) -> some View {
        DeerGlassButtonBody(
            configuration: configuration,
            prominent: prominent,
            fullWidth: fullWidth
        )
    }

    private struct DeerGlassButtonBody: View {
        let configuration: Configuration
        let prominent: Bool
        let fullWidth: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var controlSize
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @StateObject private var hover = DeerHoverState()

        private var height: CGFloat { deerControlHeight(for: controlSize) }

        private var glass: Glass {
            let base: Glass = prominent && isEnabled ? .regular.tint(.deerAccent) : .regular
            return isEnabled ? base.interactive() : base
        }

        private var textColor: Color {
            if !isEnabled { return Color.secondary }
            return prominent ? Color.black : Color.primary
        }

        private var scale: CGFloat {
            guard !reduceMotion, isEnabled else { return 1 }
            if configuration.isPressed { return 0.97 }
            return hover.hovering ? 1.03 : 1
        }

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: prominent ? .semibold : .medium))
                .foregroundStyle(textColor)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .frame(
                    maxWidth: fullWidth ? .infinity : nil,
                    minHeight: height,
                    alignment: .center
                )
                .glassEffect(glass, in: Capsule())
                .contentShape(Capsule())
                .scaleEffect(scale)
                .onHover { hover.hovering = $0 }
                .animation(
                    reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72),
                    value: configuration.isPressed
                )
                .animation(
                    reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72),
                    value: hover.hovering
                )
        }
    }
}

/// A group of related actions sharing a single glass body. Use separate glass buttons with at
/// least 8 pt between them for unrelated actions; icon-only groups use the `.rounded` shape.
struct DeerGlassButtonGroup<Content: View>: View {
    enum ShapeKind {
        case capsule
        case rounded
    }

    var shape: ShapeKind = .capsule
    @ViewBuilder var content: () -> Content
    @Environment(\.isEnabled) private var isEnabled

    init(shape: ShapeKind = .capsule, @ViewBuilder content: @escaping () -> Content) {
        self.shape = shape
        self.content = content
    }

    private var clipShape: AnyShape {
        switch shape {
        case .capsule:
            return AnyShape(Capsule())
        case .rounded:
            return AnyShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            content()
        }
        .clipShape(clipShape)
        .glassEffect(isEnabled ? .regular.interactive() : .regular, in: clipShape)
    }
}

/// Plain item inside `DeerGlassButtonGroup`. Supports a titled action and an icon-only action
/// with a required help/accessibility label; height follows `controlSize`.
struct DeerGlassButtonGroupItem: View {
    private let title: String?
    private let systemImage: String?
    private let helpText: String?
    private let disabled: Bool
    private let action: () -> Void

    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var hover = DeerHoverState()

    init(
        _ title: String,
        systemImage: String? = nil,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.helpText = nil
        self.disabled = disabled
        self.action = action
    }

    init(
        systemImage: String,
        help: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = nil
        self.systemImage = systemImage
        self.helpText = help
        self.disabled = disabled
        self.action = action
    }

    private var height: CGFloat { deerControlHeight(for: controlSize) }

    @ViewBuilder
    private var itemLabel: some View {
        if let title {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(height: height)
        } else if let systemImage {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: height, height: height)
        }
    }

    var body: some View {
        let active = isEnabled && !disabled
        Button(action: action) {
            itemLabel
                .foregroundStyle(active ? Color.primary : Color.primary.opacity(0.38))
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(hover.hovering && active ? 0.08 : 0))
                        .padding(.horizontal, 2)
                        .padding(.vertical, 3)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(DeerGlassGroupItemButtonStyle(active: active))
        .deerDisabled(disabled)
        .onHover { hover.hovering = $0 }
        .animation(
            reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.75),
            value: hover.hovering
        )
        .modifier(OptionalAccessibilityModifier(helpText: helpText))
    }
}

/// Press feedback for an item inside `DeerGlassButtonGroup`; disabled when Reduce Motion is on.
private struct DeerGlassGroupItemButtonStyle: ButtonStyle {
    let active: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion || !active ? 1 : (configuration.isPressed ? 0.96 : 1))
            .animation(
                reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.75),
                value: configuration.isPressed
            )
    }
}

extension View {
    /// Applies `.disabled(true)` only when needed, so a `false` value never resets an inherited
    /// disabled environment from an enclosing group.
    @ViewBuilder
    func deerDisabled(_ disabled: Bool) -> some View {
        if disabled {
            self.disabled(true)
        } else {
            self
        }
    }
}

/// Applies `.help` and `.accessibilityLabel` only when a help string is present.
private struct OptionalAccessibilityModifier: ViewModifier {
    let helpText: String?

    func body(content: Content) -> some View {
        if let helpText {
            content
                .help(helpText)
                .accessibilityLabel(Text(helpText))
        } else {
            content
        }
    }
}

/// 1×16 pt divider between items of a `DeerGlassButtonGroup`.
struct DeerGlassButtonGroupSeparator: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.14))
            .frame(width: 1, height: 16)
            .accessibilityHidden(true)
    }
}

/// One option of `DeerGlassTabs`.
struct DeerGlassTabOption<Value: Hashable> {
    let value: Value
    let title: String
    var systemImage: String? = nil
    var badge: Int? = nil
    var disabled: Bool = false

    init(
        value: Value,
        title: String,
        systemImage: String? = nil,
        badge: Int? = nil,
        disabled: Bool = false
    ) {
        self.value = value
        self.title = title
        self.systemImage = systemImage
        self.badge = badge
        self.disabled = disabled
    }
}

/// Segmented choice with a glass lens travelling between options (`matchedGeometryEffect` +
/// spring). Horizontal or vertical; the `.plain` track keeps the sidebar chrome flat while the
/// lens still glides. Height follows `controlSize` (32/40/48).
struct DeerGlassTabs<Value: Hashable>: View {
    enum TrackStyle: Equatable {
        case glass
        case plain
    }

    private let selection: Binding<Value>
    private let options: [DeerGlassTabOption<Value>]
    private let orientation: Axis
    private let track: TrackStyle
    private let tint: Color?
    private let accessibilityTitle: String?

    @Namespace private var lensNamespace
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        selection: Binding<Value>,
        options: [DeerGlassTabOption<Value>],
        orientation: Axis = .horizontal,
        track: TrackStyle = .glass,
        tint: Color? = nil,
        accessibilityLabel: String? = nil
    ) {
        self.selection = selection
        self.options = options
        self.orientation = orientation
        self.track = track
        self.tint = tint
        self.accessibilityTitle = accessibilityLabel
    }

    private var height: CGFloat { deerControlHeight(for: controlSize) }

    private var clipShape: AnyShape {
        if orientation == .vertical {
            return AnyShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        return AnyShape(Capsule())
    }

    @ViewBuilder
    private var optionsLayout: some View {
        if orientation == .vertical {
            VStack(spacing: 2) {
                ForEach(options, id: \.value) { option in
                    tab(option)
                }
            }
        } else {
            HStack(spacing: 0) {
                ForEach(options, id: \.value) { option in
                    tab(option)
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if track == .glass {
            optionsLayout
                .glassEffect(.regular, in: clipShape)
        } else {
            optionsLayout
        }
    }

    var body: some View {
        Group {
            if let accessibilityTitle {
                content
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(accessibilityTitle))
            } else {
                content
                    .accessibilityElement(children: .contain)
            }
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.78),
            value: selection.wrappedValue
        )
    }

    private func tab(_ option: DeerGlassTabOption<Value>) -> some View {
        let active = isEnabled && !option.disabled
        let isSelected = selection.wrappedValue == option.value
        let baseLens: Glass = tint.map { Glass.regular.tint($0) } ?? .regular
        let lensGlass = active ? baseLens.interactive() : baseLens
        let inset: CGFloat = track == .glass ? 3 : 0
        let selectedText: Color = tint != nil && isSelected ? Color.black : Color.primary
        let textColor: Color = active
            ? (isSelected ? selectedText : Color.primary.opacity(0.86))
            : Color.primary.opacity(0.38)
        let badgeFill: Color = isSelected
            ? (tint != nil ? Color.black.opacity(0.16) : Color.primary.opacity(0.12))
            : Color.deerAccent.opacity(0.24)

        return Button {
            if selection.wrappedValue != option.value {
                selection.wrappedValue = option.value
            }
        } label: {
            tabContent(option, isSelected: isSelected, textColor: textColor, badgeFill: badgeFill)
                .frame(height: height)
                .frame(
                    maxWidth: orientation == .vertical ? .infinity : nil,
                    alignment: orientation == .vertical ? .leading : .center
                )
                .contentShape(Rectangle())
                .background {
                    if isSelected {
                        clipShape
                            .glassEffect(lensGlass, in: clipShape)
                            .padding(inset)
                            .opacity(active ? 1 : 0.55)
                            .matchedGeometryEffect(id: "deerGlassTabLens", in: lensNamespace)
                    }
                }
        }
        .buttonStyle(.plain)
        // Suppress the system focus ring: the first tab would otherwise get a blue rectangle
        // when the window opens, which clashes with the plain track and the amber lens.
        .focusEffectDisabled()
        .deerDisabled(option.disabled)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func tabContent(
        _ option: DeerGlassTabOption<Value>,
        isSelected: Bool,
        textColor: Color,
        badgeFill: Color
    ) -> some View {
        if orientation == .vertical {
            HStack(spacing: 10) {
                if let systemImage = option.systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 20)
                }
                Text(option.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Spacer(minLength: 0)
                if let badge = option.badge {
                    badgeView(badge, fill: badgeFill, color: textColor)
                }
            }
            .padding(.horizontal, 12)
            .foregroundStyle(textColor)
        } else {
            HStack(spacing: 6) {
                if let systemImage = option.systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(option.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                if let badge = option.badge {
                    badgeView(badge, fill: badgeFill, color: textColor)
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .foregroundStyle(textColor)
        }
    }

    private func badgeView(_ count: Int, fill: Color, color: Color) -> some View {
        Text("\(count)")
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(fill))
    }
}

/// Glass menu/select button: a glass capsule with an optional icon, the current value and a
/// chevron that opens the native menu. Height follows `controlSize` (32/40/48).
struct DeerGlassMenuButton<Content: View>: View {
    private let title: String
    private let systemImage: String?
    private let width: CGFloat?
    private let minWidth: CGFloat?
    private let accessibilityTitle: String?
    private let accessibilityValueText: String?
    private let content: () -> Content

    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var hover = DeerHoverState()

    init(
        _ title: String,
        systemImage: String? = nil,
        width: CGFloat? = nil,
        minWidth: CGFloat? = nil,
        accessibilityLabel: String? = nil,
        accessibilityValue: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.width = width
        self.minWidth = minWidth
        self.accessibilityTitle = accessibilityLabel
        self.accessibilityValueText = accessibilityValue
        self.content = content
    }

    private var height: CGFloat { deerControlHeight(for: controlSize) }

    private var glass: Glass {
        isEnabled ? .regular.interactive() : .regular
    }

    var body: some View {
        Menu {
            content()
        } label: {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(isEnabled ? Color.primary : Color.primary.opacity(0.45))
            .padding(.horizontal, 12)
            .frame(minWidth: minWidth ?? 0, minHeight: height)
            .frame(width: width)
            .glassEffect(glass, in: Capsule())
            .contentShape(Capsule())
            .scaleEffect(reduceMotion ? 1 : (hover.hovering && isEnabled ? 1.02 : 1))
            .animation(
                reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72),
                value: hover.hovering
            )
            .onHover { hover.hovering = $0 }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(accessibilityTitle ?? title)
        .accessibilityLabel(Text(accessibilityTitle ?? title))
        .accessibilityValue(Text(accessibilityValueText ?? title))
    }
}

/// Ambient background behind the glass controls. Keeps enough colour and depth for Liquid
/// Glass to refract, in both dark and light appearances.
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

/// Status pill with text: a plain tinted capsule (fill + border), never glass.
struct PillLabel: View {
    let text: String
    var color: Color = .deerAccent

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.16)))
            .overlay(Capsule().strokeBorder(color.opacity(0.35), lineWidth: 0.7))
            .foregroundStyle(color)
    }
}
