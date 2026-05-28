import Combine
import SwiftUI
import SwiftData
import Kingfisher

struct StoryView: View {

    let users: [User]
    
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var message = ""
    @State private var currentUserIndex: Int
    @State private var currentStoryIndex: Int
    @State private var progress = 0.0
    @State private var viewedStoryIDs: Set<String>

    private let storyDuration = 5.0
    
    init(users: [User], initialUserIndex: Int, viewedStoryIDs: Set<String>) {
        self.users = users

        let boundedUserIndex = users.indices.contains(initialUserIndex) ? initialUserIndex : 0
        let initialStoryIndex = users.indices.contains(boundedUserIndex)
            ? Self.firstUnviewedStoryIndex(in: users[boundedUserIndex], viewedStoryIDs: viewedStoryIDs)
            : 0

        _currentUserIndex = State(initialValue: boundedUserIndex)
        _currentStoryIndex = State(initialValue: initialStoryIndex)
        _viewedStoryIDs = State(initialValue: viewedStoryIDs)
    }

    private var currentUser: User {
        users[currentUserIndex]
    }

    private var currentStory: Story {
        currentUser.stories[currentStoryIndex]
    }
    
    var body: some View {
        if users.isEmpty || currentUser.stories.isEmpty {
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
            viewedStoryIDs.insert(currentStory.id)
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
                KFImage.url(currentUser.avatarImageURL)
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
                        Text(currentUser.username)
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
            ForEach(currentUser.stories.indices, id: \.self) { index in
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
        guard !users.isEmpty, !currentUser.stories.isEmpty else { return }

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
        } else if let previousUserIndex = previousUserIndex() {
            currentUserIndex = previousUserIndex
            currentStoryIndex = users[previousUserIndex].stories.count - 1
        } else {
            progress = 0
        }
    }

    private func showNextStory() {
        if currentStoryIndex < currentUser.stories.count - 1 {
            currentStoryIndex += 1
        } else if let nextUserIndex = nextUnviewedUserIndex() {
            currentUserIndex = nextUserIndex
            currentStoryIndex = Self.firstUnviewedStoryIndex(
                in: users[nextUserIndex],
                viewedStoryIDs: viewedStoryIDs
            )
        } else {
            dismiss()
        }
    }

    private func nextUnviewedUserIndex() -> Int? {
        users.indices.dropFirst(currentUserIndex + 1).first { index in
            ViewedStoryStore.hasUnviewedStory(
                for: users[index],
                viewedStoryIDs: viewedStoryIDs
            )
        }
    }

    private func previousUserIndex() -> Int? {
        users.indices.prefix(currentUserIndex).reversed().first { index in
            !users[index].stories.isEmpty
        }
    }

    private static func firstUnviewedStoryIndex(in user: User, viewedStoryIDs: Set<String>) -> Int {
        user.stories.firstIndex { !viewedStoryIDs.contains($0.id) } ?? 0
    }
}


#Preview {
    StoryView(
        users: [
            User(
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
        ],
        initialUserIndex: 0,
        viewedStoryIDs: []
    )
    .modelContainer(for: ViewedStoryRecord.self, inMemory: true)
}
