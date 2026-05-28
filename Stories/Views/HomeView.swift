import SwiftUI
import SwiftData

struct ContentView: View {

    @Query private var viewedStories: [ViewedStoryRecord]
    @Query private var likedStories: [LikedStoryRecord]
    @State private var users: [User] = []
    @State private var items: [InfiniteStoryItem] = []
    @State private var isLoadingPage = false
    @State private var loadingError: String?

    private let initialPageCount = 3
    
    var body: some View {
        let viewedStoryIDs = Set(viewedStories.map(\.storyID))
        let likedStoryIDs = Set(likedStories.map(\.storyID))
        
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack {
                    storyListContent(
                        viewedStoryIDs: viewedStoryIDs,
                        likedStoryIDs: likedStoryIDs
                    )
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
    private func storyListContent(
        viewedStoryIDs: Set<String>,
        likedStoryIDs: Set<String>
    ) -> some View {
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
            storiesView(
                viewedStoryIDs: viewedStoryIDs,
                likedStoryIDs: likedStoryIDs
            )
        }
    }
    
    private func storiesView(
        viewedStoryIDs: Set<String>,
        likedStoryIDs: Set<String>
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: .twoXl) {
                ForEach(items) { item in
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
                    .onAppear {
                        appendPageIfNeeded(after: item)
                    }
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
            let loadedUsers = try StoryDataSource.loadUsers()
            users = loadedUsers
            seedInitialItems(from: loadedUsers)
            loadingError = nil
        } catch {
            loadingError = error.localizedDescription
        }
    }

    private func seedInitialItems(from users: [User]) {
        items = InfiniteStoryItems.makePage(
            startIndex: 0,
            count: users.count * initialPageCount,
            from: users
        )
    }

    private func appendPageIfNeeded(after item: InfiniteStoryItem) {
        guard !users.isEmpty, !isLoadingPage else { return }
        guard item.id >= items.count - users.count else { return }

        isLoadingPage = true
        defer { isLoadingPage = false }

        items.append(
            contentsOf: InfiniteStoryItems.makePage(
                startIndex: items.count,
                count: users.count,
                from: users
            )
        )
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [ViewedStoryRecord.self, LikedStoryRecord.self], inMemory: true)
}
