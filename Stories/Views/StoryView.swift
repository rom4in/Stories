import Combine
import SwiftUI
import SwiftData
import Kingfisher

struct StoryView: View {

    let user: User
    
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var message = ""
    @State private var currentStoryIndex = 0
    @State private var progress = 0.0

    private let storyDuration = 5.0

    private var currentStory: Story {
        user.stories[currentStoryIndex]
    }
    
    var body: some View {
        if user.stories.isEmpty {
            emptyStoryView
        } else {
            populatedStoryView
        }
    }

    private var populatedStoryView: some View {
        ZStack(alignment: .top) {
            Color.backgroundPrimary
                .ignoresSafeArea()
            VStack(spacing: .zero) {
                storyCard
                messageUI
            }
        }
        .colorScheme(.dark)
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .task(id: currentStory.id) {
            progress = 0
            ViewedStoryStore.markViewed(currentStory, in: modelContext)
        }
        .onReceive(timer) { _ in
            advanceProgress()
        }
    }

    private var emptyStoryView: some View {
        ZStack {
            Color.backgroundPrimary
                .ignoresSafeArea()
            Text("No stories")
                .font(.footnote)
                .foregroundStyle(.textSecondary)
        }
        .colorScheme(.dark)
    }

    private let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private var storyCard: some View {
        ZStack(alignment: .top) {
            imageView
            contrastGradient
            storyTapZones
            storyContentView
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
    
    private var imageView: some View {
        KFImage.url(currentStory.imageURL)
            .placeholder {
                ZStack {
                    Color.backgroundSecondary
                    ProgressView()
                        .tint(.textPrimary)
                }
            }
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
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
                KFImage.url(user.avatarImageURL)
                    .placeholder {
                        Circle()
                            .foregroundStyle(.backgroundSecondary)
                    }
                    .resizable()
                    .scaledToFill()
                    .frame(width: 30, height: 30)
                    .clipShape(Circle())
                VStack(spacing: .xs) {
                    HStack(spacing: .sm) {
                        Text(user.username)
                        Image(systemName: "checkmark.seal.fill")
                        Text(currentStory.createdAt, style: .relative)
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.headline)
                        }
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
            TextField("Send message...", text: $message)
                .textFieldStyle(.plain)
                .padding(.horizontal, .xl)
                .frame(height: 54)
                .overlay {
                    Capsule()
                        .stroke(.textPrimary.opacity(0.5), lineWidth: 1)
                }
                .submitLabel(.send)
                .disabled(true)

            Button {
                // Likes are intentionally out of scope for this iteration.
            } label: {
                Image(systemName: "heart")
            }

            Button {
                // Sharing is a visual placeholder for the assignment UI.
            } label: {
                Image(systemName: "paperplane")
            }
        }
        .frame(height: 90)
        .foregroundStyle(.textPrimary)
        .padding(.horizontal, .lg)
    }

    private var storyTapZones: some View {
        HStack(spacing: .zero) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    showPreviousStory()
                }
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    showNextStory()
                }
        }
    }

    private var postsTimelineView: some View {
        HStack(spacing: .sm) {
            ForEach(user.stories.indices, id: \.self) { index in
                imageProgressView(for: index)
            }
        }
        .frame(height: 3)
    }
    
    private func imageProgressView(for index: Int) -> some View {
        ProgressView(value: progressValue(for: index), total: 1)
            .progressViewStyle(StoryImageProgressStyle())
    }

    private func progressValue(for index: Int) -> Double {
        if index < currentStoryIndex { return 1 }
        if index > currentStoryIndex { return 0 }
        return progress
    }

    private func advanceProgress() {
        guard !user.stories.isEmpty else { return }

        let step = 0.05 / storyDuration
        let nextProgress = progress + step

        if nextProgress >= 1 {
            showNextStory()
        } else {
            progress = nextProgress
        }
    }

    private func showPreviousStory() {
        if currentStoryIndex > 0 {
            currentStoryIndex -= 1
        } else {
            progress = 0
        }
    }

    private func showNextStory() {
        if currentStoryIndex < user.stories.count - 1 {
            currentStoryIndex += 1
        } else {
            dismiss()
        }
    }
}


#Preview {
    StoryView(
        user: User(
            id: "preview-user",
            username: "username",
            displayName: "Username",
            avatarImageURL: URL(string: "https://picsum.photos/id/64/200/200")!,
            stories: [
                Story(
                    id: "preview-story-1",
                    imageURL: URL(string: "https://picsum.photos/id/102/900/1600")!,
                    createdAt: .now.addingTimeInterval(-3600)
                ),
                Story(
                    id: "preview-story-2",
                    imageURL: URL(string: "https://picsum.photos/id/103/900/1600")!,
                    createdAt: .now.addingTimeInterval(-1800)
                )
            ]
        )
    )
    .modelContainer(for: ViewedStoryRecord.self, inMemory: true)
}
