import Foundation

struct Story: Codable, Hashable, Identifiable {
    let id: String
    let imageURL: URL
    let createdAt: Date
}
