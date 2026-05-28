//
//  StoriesApp.swift
//  Stories
//
//  Created by Romain Derrien on 28/05/2026.
//

import SwiftUI
import SwiftData

@main
struct StoriesApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [ViewedStoryRecord.self, LikedStoryRecord.self])
    }
}
