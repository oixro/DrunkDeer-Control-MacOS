import SwiftUI

struct FlashOverlayView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 40, weight: .regular))
                    .foregroundStyle(Color.deerAccent)
                Text("Обновление прошивки")
                    .font(.title3.bold())
                Text(model.flashPhase)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                ProgressView(value: model.flashProgress)
                    .progressViewStyle(.linear)
                    .tint(.deerAccent)
                    .frame(width: 280)
                Text("\(Int((model.flashProgress * 100).rounded()))%")
                    .font(.callout.monospacedDigit())
                Text("Не отключайте клавиатуру и кабель")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(28)
            .frame(width: 340)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .shadow(color: Color.black.opacity(0.28), radius: 30, y: 14)
        }
        .transition(.opacity)
    }
}
