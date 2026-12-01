//
//  Playlist.swift
//  BigNote
//

import Foundation
import SwiftData

@Model
final class Playlist {
    var id: UUID
    var name: String
    var createdAt: Date
    var iconName: String

    @Relationship(deleteRule: .nullify, inverse: \Song.playlists)
    var songs: [Song] = []

    init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        iconName: String = "music.note.list"
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.iconName = iconName
    }
}
