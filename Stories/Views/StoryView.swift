import SwiftUI
import Kingfisher

struct StoryView: View {
    
    let url = URL(string: "https://picsum.photos/id/102/900/1600")
    @State private var message = ""
    
    @State var datePosted = Date().addingTimeInterval(-30990)
    
    var body: some View {
        
        ZStack(alignment: .top) {
            Color.backgroundPrimary
                .ignoresSafeArea()
            VStack(spacing: .zero) {
                ZStack(alignment: .top) {
                    imageView
                    contrastGradient
                    storyContentView
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                messageUI
            }
        }
        .colorScheme(.dark)
    }
    
    private var imageView: some View {
        KFImage.url(url)
        .resizable()
    }
    
    private var contrastGradient: some View {
        LinearGradient(gradient: Gradient(stops:
                                            [.init(color: .black.opacity(0.2), location: 0),
                                             .init(color: .clear, location: 0.2),
                                             .init(color: .clear, location: 0.8),
                                             .init(color: .black.opacity(0.2), location: 1)
                                            ]), startPoint: .top, endPoint: .bottom)
    }
    
    private var storyContentView: some View {
        VStack(spacing: .sm) {
            postsTimelineView
            HStack(spacing: .sm) {
                Circle()
                    .frame(width: 30)
                    .foregroundStyle(.backgroundSecondary)
                VStack(spacing: .xs) {
                    HStack(spacing: .sm) {
                        Text("username")
                        Image(systemName: "checkmark.seal.fill")
                        Text(datePosted, style: .relative) // we want hours only
                        Spacer()
                    }
                    .font(.caption)
                }
            }
            Spacer()
        }
        .padding(.lg)
    }
    
    private var messageUI: some View {
        HStack(spacing: .xl) {
            ZStack {
                Capsule()
                    .stroke(.textPrimary.opacity(0.5), lineWidth: 1)
                Text("Send message...")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, .xl)
            }
            .frame(height: 54)
            
            Group {
                Image(systemName: "heart")
                Image(systemName: "paperplane")
            }
            .font(.title)
        }
        .frame(height: 90)
        .foregroundStyle(.textPrimary)
        .padding(.horizontal, .lg)
    }
    
    
    //this needs a lot of work (timer / numner of stories etc)
    private var postsTimelineView: some View {
        HStack(spacing: .sm) {
            imageProgressView
            imageProgressView
        }
        .frame(height: 3)
    }
    
    private var imageProgressView: some View {
        ProgressView(value: 0.4, total: 1)
            .progressViewStyle(StoryImageProgressStyle())
    }
}


#Preview {
    StoryView()
}

