import Combine
import SwiftUI
import SwiftData
import Kingfisher

struct StoryView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @StateObject private var viewModel: StoryViewModel
    
    init(users: [User], initialUserIndex: Int, viewedStoryIDs: Set<String>) {
        _viewModel = StateObject(
            wrappedValue: StoryViewModel(
                users: users,
                initialUserIndex: initialUserIndex,
                viewedStoryIDs: viewedStoryIDs
            )
        )
    }
    
    var body: some View {
        if viewModel.hasStories {
            populatedStoryView
        } else {
            emptyStoryView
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
        .task(id: viewModel.currentStory.id) {
            viewModel.markCurrentStoryViewed(in: modelContext)
        }
        .onReceive(timer) { _ in
            if viewModel.advanceProgress() {
                dismiss()
            }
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
        KFImage.url(viewModel.currentStory.imageURL)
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
                KFImage.url(viewModel.currentUser.avatarImageURL)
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
                        Text(viewModel.currentUser.username)
                        Image(systemName: "checkmark.seal.fill")
                        Text(viewModel.currentStory.createdAt, style: .relative)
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
            TextField("Send message...", text: $viewModel.message)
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
                    viewModel.showPreviousStory()
                }
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    if viewModel.showNextStory() {
                        dismiss()
                    }
                }
        }
    }

    private var postsTimelineView: some View {
        HStack(spacing: .sm) {
            ForEach(viewModel.currentUser.stories.indices, id: \.self) { index in
                imageProgressView(for: index)
            }
        }
        .frame(height: 3)
    }
    
    private func imageProgressView(for index: Int) -> some View {
        ProgressView(value: viewModel.progressValue(for: index), total: 1)
            .progressViewStyle(StoryImageProgressStyle())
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
