import SwiftUI
import Kingfisher

struct AvatarView: View {

    let user: User
    let isUnseen: Bool
    
    var body: some View {
        VStack(spacing: .md) {
            ZStack {
                avatarImage
                ringView
            }
            Text(user.username)
                .font(.caption2)
                .foregroundStyle(.textPrimary)
                .lineLimit(1)
                .frame(width: 90)
        }
        // One element per avatar: the name, plus whether the ring means there's something new.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(user.username)
        .accessibilityValue(isUnseen ? "New story" : "Seen")
        .accessibilityHint("Opens their story.")
    }
    
    private var avatarImage: some View {
        KFImage.url(user.avatarImageURL)
            .placeholder {
                avatarPlaceHolder
            }
            .resizable()
            .scaledToFill()
            .frame(width: 80, height: 80)
            .clipShape(Circle())
            .overlay(
                Circle()
                    .stroke(.borderSecondary,
                            lineWidth: 0.5)
            )
    }
    
    private var avatarPlaceHolder: some View {
        ZStack {
            Circle()
                .foregroundStyle(.backgroundSecondary)
            Image(systemName: "photo")
                .font(.largeTitle)
                .foregroundStyle(.backgroundPrimary)
                .shimmer()
        }
    }
    
    private var ringView: some View {
        Circle()
            .stroke(strokeColor,
                    lineWidth: 4)
            .frame(width: 90, height: 90)
            .rotationEffect(.degrees(45))
    }
    
    
    private var strokeColor: AnyShapeStyle {
        isUnseen ? AnyShapeStyle(gradient) : AnyShapeStyle(Color.borderSecondary)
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

#Preview {
    AvatarView(
        user: User.preview,
        isUnseen: true
    )
}
