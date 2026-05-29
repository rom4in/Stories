import SwiftUI

private struct ShimmerModifier: ViewModifier {
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { proxy in
                    let size = proxy.size

                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.25),
                            .init(color: .white.opacity(0.6), location: 0.5),
                            .init(color: .clear, location: 0.75)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: size.width * 2, height: size.height * 2)
                    .offset(x: phase * size.width * 2)
                    .animation(
                        .linear(duration: 1.3)
                        .repeatForever(autoreverses: false),
                        value: phase
                    )
                }
                .mask(content)
            }
            .onAppear {
                phase = 1
            }
    }
}

extension View {
    func shimmer() -> some View {
        modifier(ShimmerModifier())
    }
}
