import SwiftUI

struct ContentView: View {
    
    var body: some View {
        
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack {
                    storiesView
                    postsView
                }
            }
            .navigationTitle(Text("App Logo"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
    
    private var storiesView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: .twoXl) {
                ForEach(0..<100) { _ in
                    ZStack {
                        AvatarView()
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
