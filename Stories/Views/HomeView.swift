import SwiftUI
import SwiftData

struct ContentView: View {

    @Query private var viewedStories: [ViewedStoryRecord]
    @Query private var likedStories: [LikedStoryRecord]
    @State private var users: [User] = []
    @State private var loadingError: String?

    private var viewedStoryIDs: Set<String> {
        Set(viewedStories.map(\.storyID))
    }

    private var likedStoryIDs: Set<String> {
        Set(likedStories.map(\.storyID))
    }

    private var storyItems: [InfiniteStoryItem] {
        InfiniteStoryItems.makeItems(from: users)
    }
    
    var body: some View {
        
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack {
                    storyListContent
                    postsView
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Image(systemName: "paperplane.fill")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Image(systemName: "bell.fill")
                    }
                    ToolbarItem(placement: .principal) {
                        Image(.appLogo)
                            .resizable()
                            .scaledToFit()
                            .frame(height: 28)
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .task {
            loadUsers()
        }
    }

    @ViewBuilder
    private var storyListContent: some View {
        if let loadingError {
            Text(loadingError)
                .font(.footnote)
                .foregroundStyle(.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 120)
                .padding(.horizontal, .lg)
        } else if users.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            storiesView
        }
    }
    
    private var storiesView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: .twoXl) {
                ForEach(storyItems) { item in
                    NavigationLink {
                        StoryView(
                            users: users,
                            initialUserIndex: item.id % users.count,
                            viewedStoryIDs: viewedStoryIDs,
                            likedStoryIDs: likedStoryIDs
                        )
                    } label: {
                        AvatarView(
                            user: item.user,
                            isUnseen: ViewedStoryStore.hasUnviewedStory(
                                for: item.user,
                                viewedStoryIDs: viewedStoryIDs
                            )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .contentMargins(.lg)
        .frame(height: 120)
    }

    private var postsView: some View {
        LazyVStack(spacing: .xl) {
            ForEach(0..<20) { _ in
                PostPlaceHolder()
            }
        }
    }

    private func loadUsers() {
        guard users.isEmpty else { return }

        do {
            users = try StoryDataSource.loadUsers()
            loadingError = nil
        } catch {
            loadingError = error.localizedDescription
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [ViewedStoryRecord.self, LikedStoryRecord.self], inMemory: true)
}
