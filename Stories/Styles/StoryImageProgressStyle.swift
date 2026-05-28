import SwiftUI

struct StoryImageProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        let fractionCompleted = configuration.fractionCompleted ?? 0

        return ZStack {
            Color.white.opacity(0.3)
            Color.white
                .scaleEffect(x: fractionCompleted, anchor: .leading)
                .foregroundStyle(.white)
                .cornerRadius(2)
        }
        .frame(height: 2)
        .clipShape(RoundedRectangle(cornerRadius: 2))
    }
}
