import Foundation

struct InfiniteStoryItem: Identifiable {
    let id: Int
    let user: User
}

enum InfiniteStoryItems {
    static func makeItems(from users: [User], repeatCount: Int = 30) -> [InfiniteStoryItem] {
        guard !users.isEmpty, repeatCount > 0 else { return [] }

        return (0..<(users.count * repeatCount)).map { index in
            InfiniteStoryItem(id: index, user: users[index % users.count])
        }
    }
}
