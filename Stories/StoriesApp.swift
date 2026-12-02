//
//  StoriesApp.swift
//  Stories
//
//  Created by Romain Derrien on 28/05/2026.
//

import SwiftUI

@main
struct StoriesApp: App {
    @State private var storyState = StoryStateStore.persistent()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(storyState)
        }
    }
}
