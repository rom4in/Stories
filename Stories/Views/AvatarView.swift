import SwiftUI

struct AvatarView: View {
    
    var unseen = Bool.random()
    
    var body: some View {
        VStack(spacing: .md) {
            ZStack {
                avatarImage
                ringView
            }
            Text("username")
                .font(.caption2)
                .foregroundStyle(.textPrimary)
        }
    }
    
    private var avatarImage: some View {
        Circle()
            .frame(width: 80, height: 80)
            .foregroundStyle(.backgroundSecondary)
            .overlay(
                Circle()
                    .stroke(.borderSecondary,
                            lineWidth: 0.5)
            )
    }
    
    private var ringView: some View {
        Circle()
            .stroke(strokeColor,
                    lineWidth: 4)
            .frame(width: 90, height: 90)
            .rotationEffect(.degrees(45))
    }
    
    
    private var strokeColor: AnyShapeStyle {
        unseen ? AnyShapeStyle(gradient) : AnyShapeStyle(Color.borderSecondary)
    }
    
    // colours are doubled up so we can start and end with
    // the same and keep the gradient continuous.
    private let colors : [Color] = [.red,
                                    .cyan,
                                    .cyan,
                                    .green,
                                    .green,
                                    .yellow,
                                    .yellow,
                                    .red]

    private var gradient: AngularGradient {
        AngularGradient(colors: colors,
                        center: .center,
                        angle: .degrees(360))
    }
}
