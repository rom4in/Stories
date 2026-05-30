//
//  StoriesApp.swift
//  Stories
//
//  Created by Romain Derrien on 28/05/2026.
//

import SwiftUI

@main
struct StoriesApp: App {
    @StateObject private var storyState = StoryStateStore.persistent()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(storyState)
        }
    }
}
