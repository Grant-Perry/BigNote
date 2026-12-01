//
//  BigNoteSceneBackground.swift
//  BigNote
//

import SwiftUI

struct BigNoteSceneBackground: View {
    var accent: Color = .bigNoteCyan
    var secondaryAccent: Color = .bigNoteViolet

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.bigNoteObsidian,
                    Color(red: 0.045, green: 0.055, blue: 0.11),
                    Color(red: 0.025, green: 0.032, blue: 0.068)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [accent.opacity(0.22), .clear],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 360
            )

            RadialGradient(
                colors: [secondaryAccent.opacity(0.18), .clear],
                center: .bottomLeading,
                startRadius: 30,
                endRadius: 400
            )
        }
        .ignoresSafeArea()
    }
}
