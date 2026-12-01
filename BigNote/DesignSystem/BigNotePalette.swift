//
//  BigNotePalette.swift
//  BigNote
//

import SwiftUI

extension Color {
    static let bigNoteObsidian = Color(red: 0.035, green: 0.043, blue: 0.082)
    static let bigNoteSurfaceTop = Color(red: 0.10, green: 0.12, blue: 0.20)
    static let bigNoteSurfaceBottom = Color(red: 0.055, green: 0.068, blue: 0.125)
    static let bigNoteWellTop = Color(red: 0.045, green: 0.055, blue: 0.10)
    static let bigNoteWellBottom = Color(red: 0.085, green: 0.10, blue: 0.165)

    /// Signature brand gold for IB section headers and warm studio accents.
    static let bigNoteGold = Color(red: 0.96, green: 0.77, blue: 0.32)
    static let bigNoteCyan = Color(red: 0.22, green: 0.85, blue: 0.96)
    static let bigNoteViolet = Color(red: 0.56, green: 0.38, blue: 0.98)
    static let bigNoteCoral = Color(red: 0.98, green: 0.44, blue: 0.46)
    static let bigNoteMint = Color(red: 0.24, green: 0.88, blue: 0.66)
    static let bigNoteAmber = Color(red: 0.99, green: 0.60, blue: 0.24)
}

enum BigNotePalette {
    static func accent(forPitchClass index: Int) -> Color {
        let palette: [Color] = [
            .bigNoteCyan,
            .bigNoteViolet,
            .bigNoteGold,
            .bigNoteMint,
            .bigNoteCoral,
            .bigNoteAmber,
            Color(red: 0.36, green: 0.68, blue: 1.0),
            Color(red: 0.86, green: 0.42, blue: 0.94),
            Color(red: 0.34, green: 0.92, blue: 0.82),
            Color(red: 0.98, green: 0.72, blue: 0.28),
            Color(red: 0.96, green: 0.38, blue: 0.62),
            Color(red: 0.46, green: 0.56, blue: 0.98)
        ]
        let normalized = ((index % palette.count) + palette.count) % palette.count
        return palette[normalized]
    }

    static func songCardGradient(seed: Int) -> LinearGradient {
        let primary = accent(forPitchClass: seed)
        let secondary = accent(forPitchClass: seed + 4)
        return LinearGradient(
            colors: [
                primary.opacity(0.42),
                secondary.opacity(0.24),
                Color.bigNoteSurfaceBottom.opacity(0.92)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
