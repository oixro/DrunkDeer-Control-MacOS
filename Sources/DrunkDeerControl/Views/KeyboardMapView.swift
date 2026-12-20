import SwiftUI
import DrunkDeerKit

struct KeyboardMapView: View {
    let selectedSlot: Int?
    /// Additional keys selected via ⌥-click (primary `selectedSlot` is rendered stronger).
    var multiSelectedSlots: Set<Int> = []
    var highlightedSlots: Set<Int> = []
    var disabledSlots: Set<Int> = []
    /// Live key-travel percentages (0…100 per slot); nil disables the live overlay.
    var liveDepths: [Double]? = nil
    var height: CGFloat = 170
    let onSelect: (Int) -> Void

    private let gap: CGFloat = 4

    private func liveDepth(for slot: Int) -> Double {
        guard let liveDepths, liveDepths.indices.contains(slot) else { return 0 }
        return min(100, max(0, liveDepths[slot]))
    }

    var body: some View {
        GeometryReader { geometry in
            let keyHeight = (height - gap * 5) / 6
            VStack(spacing: gap) {
                ForEach(Array(KeyboardLayout.rows.enumerated()), id: \.offset) { _, row in
                    let unit = (geometry.size.width - CGFloat(row.count - 1) * gap) / 16.0
                    HStack(alignment: .top, spacing: gap) {
                        ForEach(row, id: \.slot) { key in
                            keyButton(key, width: unit * CGFloat(key.width), height: keyHeight)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(height: height)
    }

    private func keyButton(_ key: KeyboardLayout.LayoutKey, width: CGFloat, height: CGFloat) -> some View {
        let primary = selectedSlot == key.slot
        let secondary = !primary && multiSelectedSlots.contains(key.slot)
        let selected = primary || secondary
        let disabled = disabledSlots.contains(key.slot)
        let marked = highlightedSlots.contains(key.slot)
        let depth = liveDepth(for: key.slot)
        let pressed = depth > 0
        let overHalf = depth > 35
        let longLabel = key.isModifier || key.label.count > 2
        let fontSize: CGFloat = key.label.count > 4 ? 7.0 : (longLabel ? 7.5 : 9.0)
        let textColor: Color = primary ? .black : (secondary ? Color.primary : (overHalf ? Color.black.opacity(0.88) : Color.primary.opacity(0.86)))
        let subColor: Color = primary ? Color.black.opacity(0.55) : (secondary ? Color.secondary : (overHalf ? Color.black.opacity(0.62) : Color.secondary))
        return Button {
            onSelect(key.slot)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        primary
                            ? AnyShapeStyle(LinearGradient(
                                colors: [Color(red: 0.98, green: 0.69, blue: 0.29), Color.deerAccent],
                                startPoint: .top,
                                endPoint: .bottom
                            ))
                            : AnyShapeStyle(secondary ? Color.deerAccent.opacity(0.30) : Color.primary.opacity(0.06))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(
                                primary
                                    ? Color.white.opacity(pressed ? 0.55 : 0.28)
                                    : (secondary || pressed ? Color.deerAccent.opacity(0.95) : Color.primary.opacity(0.07)),
                                lineWidth: (primary || secondary || pressed) ? (pressed ? 1.2 : 1.0) : 0.6
                            )
                    )
                    .shadow(
                        color: primary
                            ? Color.deerAccent.opacity(0.35)
                            : (secondary ? Color.deerAccent.opacity(0.22) : (pressed ? Color.deerAccent.opacity(0.35) : .clear)),
                        radius: pressed ? 5 : (secondary ? 4 : 6),
                        y: 1
                    )
                if pressed {
                    GeometryReader { proxy in
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            LinearGradient(
                                colors: primary || secondary
                                    ? (primary ? [Color.white.opacity(0.10), Color.white.opacity(0.52)]
                                               : [Color.white.opacity(0.08), Color.white.opacity(0.36)])
                                    : [Color.deerAccent.opacity(0.34), Color.deerAccent.opacity(0.80)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: max(2, proxy.size.height * CGFloat(depth / 100)))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .allowsHitTesting(false)
                }
                if width >= 24, let sub = key.sub {
                    Text(sub)
                        .font(.system(size: 6, weight: .medium))
                        .foregroundStyle(subColor)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.top, 2)
                        .padding(.trailing, 3)
                }
                Text(displayLabel(key))
                    .font(.system(size: fontSize, weight: selected ? .bold : .semibold))
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 1)
                    .offset(y: pressed ? -0.6 : 0)
                if marked && !selected {
                    Circle()
                        .fill(overHalf ? Color.black.opacity(0.55) : Color.deerAccent)
                        .frame(width: 5, height: 5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(3)
                }
            }
            .frame(width: width, height: height)
            .opacity(disabled ? 0.3 : 1)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(pressed ? "\(key.label) · \(Int(depth.rounded()))%" : key.label)
        .accessibilityLabel(Text(key.label))
        .accessibilityValue(Text(pressed ? "\(Int(depth.rounded()))%" : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func displayLabel(_ key: KeyboardLayout.LayoutKey) -> String {
        if key.code == "space" { return "Space" }
        return key.label
    }
}
