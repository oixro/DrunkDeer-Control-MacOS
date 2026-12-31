import SwiftUI
import DrunkDeerKit

/// Publishes the equalizer colours for the in-app keyboard preview at the audio analysis rate
/// (~30 Hz) without invalidating the rest of the window.
@MainActor
final class EqualizerPreviewModel: ObservableObject {
    @Published var colors: [Int: String] = [:]
}

/// Read-only keyboard map showing how the audio equalizer lights the keys: the same 12 band
/// columns, colour theme (green→red gradient or one selected colour) and fractional top keys as
/// the real keyboard. The colours come from `EqualizerPreviewModel`: live band levels while the
/// equalizer is on (or while music is playing with the preview-only analysis) and an animated
/// demo pattern otherwise; both follow the selected `EqualizerColorTheme`.
struct EqualizerPreviewView: View {
    @ObservedObject var preview: EqualizerPreviewModel
    let live: Bool
    var height: CGFloat = 140

    private let gap: CGFloat = 4

    private var displayedColors: [Int: String] {
        preview.colors
    }

    var body: some View {
        GeometryReader { geometry in
            let keyHeight = (height - gap * 5) / 6
            VStack(spacing: gap) {
                ForEach(Array(KeyboardLayout.rows.enumerated()), id: \.offset) { _, row in
                    let unit = (geometry.size.width - CGFloat(row.count - 1) * gap) / 16.0
                    HStack(alignment: .top, spacing: gap) {
                        ForEach(row, id: \.slot) { key in
                            keyTile(key, width: unit * CGFloat(key.width), height: keyHeight)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(live
            ? L10n.t("Превью эквалайзера на клавиатуре, в реальном времени", "Equalizer keyboard preview, live")
            : L10n.t("Превью эквалайзера на клавиатуре, демо", "Equalizer keyboard preview, demo")))
    }

    private func rgb(for hex: String?) -> (r: Double, g: Double, b: Double)? {
        guard let hex else { return nil }
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).uppercased()
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return nil }
        return (
            Double((value >> 16) & 0xFF) / 255.0,
            Double((value >> 8) & 0xFF) / 255.0,
            Double(value & 0xFF) / 255.0
        )
    }

    private func keyTile(_ key: KeyboardLayout.LayoutKey, width: CGFloat, height: CGFloat) -> some View {
        let rgb = rgb(for: displayedColors[key.slot])
        let lit = rgb.map { $0.r + $0.g + $0.b > 0.02 } ?? false
        let color: Color = rgb.map { Color(red: $0.r, green: $0.g, blue: $0.b) } ?? Color.primary.opacity(0.07)
        let luminance: Double = rgb.map { 0.299 * $0.r + 0.587 * $0.g + 0.114 * $0.b } ?? 0
        let textColor: Color = !lit
            ? Color.primary.opacity(0.34)
            : (luminance > 0.62 ? Color.black.opacity(0.82) : Color.white.opacity(0.92))
        let longLabel = key.isModifier || key.label.count > 2
        let fontSize: CGFloat = key.label.count > 4 ? 7.0 : (longLabel ? 7.5 : 9.0)
        return ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(lit ? color : Color.primary.opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 0.6)
                )
                .shadow(color: lit ? color.opacity(0.5) : .clear, radius: 3, y: 0)
            Text(key.code == "space" ? "Space" : key.label)
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(textColor)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 1)
        }
        .frame(width: width, height: height)
    }
}
