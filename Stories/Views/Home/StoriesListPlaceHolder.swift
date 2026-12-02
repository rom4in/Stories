import SwiftUI

struct StoriesListPlaceHolder: View {

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: .twoXl) {
                ForEach(0..<6) { _ in
                    avatarItem
                }
            }
        }
        .scrollDisabled(true)
        .contentMargins(.lg)
        .frame(height: 120)
        .foregroundStyle(.backgroundSecondary)
        .shimmer()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading stories")
    }

    private var avatarItem: some View {
        VStack(spacing: .md) {
            Circle()
                .frame(width: 80, height: 80)
            Capsule()
                .frame(width: 60, height: 12)
        }
        .frame(width: 90)
    }
}

#Preview {
    StoriesListPlaceHolder()
}
