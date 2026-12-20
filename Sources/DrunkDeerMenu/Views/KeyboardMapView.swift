import SwiftUI
import DrunkDeerKit

struct KeyboardMapView: View {
    let selectedSlot: Int?
    var highlightedSlots: Set<Int> = []
    var disabledSlots: Set<Int> = []
    var height: CGFloat = 170
    let onSelect: (Int) -> Void

    private let gap: CGFloat = 4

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
        let selected = selectedSlot == key.slot
        let disabled = disabledSlots.contains(key.slot)
        let marked = highlightedSlots.contains(key.slot)
        let longLabel = key.isModifier || key.label.count > 2
        let fontSize: CGFloat = key.label.count > 4 ? 7.0 : (longLabel ? 7.5 : 9.0)
        return Button {
            onSelect(key.slot)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        selected
                            ? AnyShapeStyle(LinearGradient(
                                colors: [Color(red: 0.98, green: 0.69, blue: 0.29), Color.deerAccent],
                                startPoint: .top,
                                endPoint: .bottom
                            ))
                            : AnyShapeStyle(Color.primary.opacity(0.06))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(
                                selected ? Color.white.opacity(0.28) : Color.primary.opacity(0.07),
                                lineWidth: 0.6
                            )
                    )
                    .shadow(color: selected ? Color.deerAccent.opacity(0.35) : .clear, radius: 6, y: 1)
                if width >= 24, let sub = key.sub {
                    Text(sub)
                        .font(.system(size: 6, weight: .medium))
                        .foregroundStyle(selected ? Color.black.opacity(0.55) : Color.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.top, 2)
                        .padding(.trailing, 3)
                }
                Text(displayLabel(key))
                    .font(.system(size: fontSize, weight: selected ? .bold : .semibold))
                    .foregroundStyle(selected ? Color.black : Color.primary.opacity(0.86))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 1)
                if marked && !selected {
                    Circle()
                        .fill(Color.deerAccent)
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
        .help(key.label)
        .accessibilityLabel(Text(key.label))
    }

    private func displayLabel(_ key: KeyboardLayout.LayoutKey) -> String {
        if key.code == "space" { return "Space" }
        return key.label
    }
}
