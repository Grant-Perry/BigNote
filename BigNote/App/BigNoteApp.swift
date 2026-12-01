//
//  BigNoteApp.swift
//  BigNote
//

import SwiftData
import SwiftUI

@main
struct BigNoteApp: App {
    private let sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Song.self,
            ChordEvent.self,
            BeatMarker.self,
            LyricLine.self,
            MidiNoteEvent.self,
            Playlist.self
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create BigNote ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootTabView()
        }
        .modelContainer(sharedModelContainer)
    }
}
