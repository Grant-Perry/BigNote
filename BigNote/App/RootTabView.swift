//
//  RootTabView.swift
//  BigNote
//

import SwiftUI

enum BigNoteTab: Hashable {
    case library
    case scores
    case liveMic
    case browse
    case studio
}

struct RootTabView: View {
    @State private var selectedTab: BigNoteTab = .library
    @State private var selectedSong: Song?
    @State private var preferredInitialDeckTab: StudioDeckTab = .stage

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Library", systemImage: "music.note.house.fill", value: .library) {
                LibraryView(
                    selectedSong: $selectedSong,
                    preferredInitialDeckTab: $preferredInitialDeckTab
                ) { targetTab in
                    selectedTab = targetTab
                }
            }

            Tab("Scores", systemImage: "music.pages.fill", value: .scores) {
                ScoreLibraryView { scoreSong in
                    preferredInitialDeckTab = .score
                    selectedSong = scoreSong
                    selectedTab = .library
                }
            }

            Tab("Live Mic", systemImage: "waveform.and.mic", value: .liveMic) {
                LiveMicView { savedSong in
                    preferredInitialDeckTab = .stage
                    selectedSong = savedSong
                    selectedTab = .library
                }
            }

            Tab("Browse", systemImage: "globe", value: .browse) {
                OnlineBrowseView { analyzedSong in
                    preferredInitialDeckTab = .stage
                    selectedSong = analyzedSong
                    selectedTab = .library
                }
            }

            Tab("Studio", systemImage: "slider.horizontal.3", value: .studio) {
                StudioSettingsView()
            }
        }
        .tint(.bigNoteGold)
        .preferredColorScheme(.dark)
    }
}
