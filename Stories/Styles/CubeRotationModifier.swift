import SwiftUI

/// Places and folds a full-width page as one face of a rotating cube. `offset` is the page's
/// distance from centre measured in page-widths: 0 when centred, negative when sliding off to
/// the left, positive when entering from the right.
///
/// It conforms to `Animatable` with `offset` as its animatable data, and applies BOTH the
/// horizontal translation and the 3D rotation itself. That is essential: during a programmatic
/// `withAnimation` (auto-advance), SwiftUI interpolates `offset` and re-runs `body` every frame,
/// so the translation and rotation stay locked together — exactly as they do when a swipe drives
/// `offset` directly. Splitting them into a separate `.offset` plus a non-animatable rotation
/// desyncs the two during programmatic animation and breaks the fold.
///
/// Faces meet at a tall seam in the centre of the screen (convex cube): the page on the left
/// pivots on its trailing (right) edge, the page on the right pivots on its leading (left) edge.
///
/// With Reduce Motion on, pages slide flat instead of folding.
struct CubePage: ViewModifier, Animatable {

    var offset: Double
    let width: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: Double {
        get { offset }
        set { offset = newValue }
    }

    func body(content: Content) -> some View {
        let clamped = reduceMotion ? 0 : min(max(offset, -1), 1)

        return content
            .rotation3DEffect(
                .degrees(clamped * 90),
                axis: (x: 0, y: 1, z: 0),
                anchor: clamped < 0 ? .trailing : .leading
            )
            .offset(x: CGFloat(offset) * width)
    }
}

#Preview("Cube faces mid-rotation") {
    // Two faces frozen halfway through a turn, validating the fold direction and seam.
    GeometryReader { geo in
        let width = geo.size.width
        ZStack {
            Color.purple
                .overlay(Text("A").font(.largeTitle).foregroundStyle(.white))
                .modifier(CubePage(offset: -0.5, width: width))
            Color.teal
                .overlay(Text("B").font(.largeTitle).foregroundStyle(.white))
                .modifier(CubePage(offset: 0.5, width: width))
        }
    }
    .ignoresSafeArea()
    .background(.black)
}
