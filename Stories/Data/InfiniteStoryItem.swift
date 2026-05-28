import Foundation

struct InfiniteStoryItem: Identifiable {
    let id: Int
    let user: User
}

enum InfiniteStoryItems {
    static func makePage(startIndex: Int, count: Int, from users: [User]) -> [InfiniteStoryItem] {
        guard !users.isEmpty, count > 0 else { return [] }

        return (0..<count).map { offset in
            let index = startIndex + offset
            return InfiniteStoryItem(id: index, user: users[index % users.count])
        }
    }
}
