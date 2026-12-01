//
//  SongSourceType.swift
//  BigNote
//

import Foundation

nonisolated enum SongSourceType: String, CaseIterable, Codable, Hashable, Sendable {
    case localFile
    case appleMusic
    case liveMic
    case youtube
    case soundCloud
    case spotifyMatch
    case studioDemo
    case midiFile
    case musicXML
    case scoreLibrary

    var displayName: String {
        switch self {
        case .localFile: "Files"
        case .appleMusic: "Apple Music"
        case .liveMic: "Live Mic"
        case .youtube: "YouTube"
        case .soundCloud: "SoundCloud"
        case .spotifyMatch: "Spotify Match"
        case .studioDemo: "Studio Demo"
        case .midiFile: "MIDI Score"
        case .musicXML: "MusicXML"
        case .scoreLibrary: "Score Library"
        }
    }

    var systemImage: String {
        switch self {
        case .localFile: "folder.fill"
        case .appleMusic: "music.note"
        case .liveMic: "waveform.and.mic"
        case .youtube: "play.rectangle.fill"
        case .soundCloud: "cloud.fill"
        case .spotifyMatch: "dot.radiowaves.left.and.right"
        case .studioDemo: "sparkles"
        case .midiFile: "pianokeys"
        case .musicXML: "doc.text.fill"
        case .scoreLibrary: "book.pages.fill"
        }
    }
}
