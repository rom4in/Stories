import SwiftUI

struct ContentView: View {
    
    var body: some View {
        
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack {
                    storiesView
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
    }
    
    private var storiesView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: .twoXl) {
                ForEach(0..<100) { _ in
                    ZStack {
                        NavigationLink {
                            StoryView()
                        } label: {
                            AvatarView()
                        }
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
}

#Preview {
    ContentView()
}
