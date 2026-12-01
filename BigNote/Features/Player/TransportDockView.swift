//
//  TransportDockView.swift
//  BigNote
//

import SwiftUI

struct TransportDockView: View {
    let isPlaying: Bool
    let isLoopEnabled: Bool
    var accent: Color = .bigNoteCyan
    var onSkipBack: () -> Void
    var onTogglePlay: () -> Void
    var onSkipForward: () -> Void
    var onToggleLoop: () -> Void

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 14) {
                Button("Previous Bar", systemImage: "backward.fill", action: onSkipBack)
                    .labelStyle(.iconOnly)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .liquidGlassChrome(in: Circle())

                Button(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill", action: onTogglePlay)
                    .labelStyle(.iconOnly)
                    .font(.title2.weight(.black))
                    .foregroundStyle(Color.bigNoteObsidian)
                    .frame(width: 60, height: 60)
                    .background(Circle().fill(accent))
                    .liquidGlassChrome(in: Circle())
                    .shadow(color: accent.opacity(0.45), radius: 12, y: 4)

                Button("Next Bar", systemImage: "forward.fill", action: onSkipForward)
                    .labelStyle(.iconOnly)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .liquidGlassChrome(in: Circle())

                Button("Toggle Loop", systemImage: "repeat", action: onToggleLoop)
                    .labelStyle(.iconOnly)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(isLoopEnabled ? Color.bigNoteObsidian : .white)
                    .frame(width: 44, height: 44)
                    .background {
                        if isLoopEnabled {
                            Circle().fill(Color.bigNoteGold)
                        }
                    }
                    .liquidGlassChrome(in: Circle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .liquidGlassChrome(in: Capsule(), interactive: false)
        }
    }
}
