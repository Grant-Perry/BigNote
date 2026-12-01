//
//  BigNoteGlassCard.swift
//  BigNote
//

import SwiftUI

struct BigNoteGlassCardModifier: ViewModifier {
    var accent: Color?
    var cornerRadius: CGFloat
    var padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.bigNoteSurfaceTop.opacity(0.86),
                                Color.bigNoteSurfaceBottom.opacity(0.92)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(alignment: .top) {
                        if let accent {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [accent.opacity(0.22), .clear],
                                        startPoint: .top,
                                        endPoint: .center
                                    )
                                )
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.22),
                                        (accent ?? Color.white).opacity(0.10),
                                        Color.white.opacity(0.05)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                    }
            }
            .shadow(color: Color.black.opacity(0.32), radius: 16, y: 8)
    }
}

extension View {
    /// Gradient-wash grouped content pane (never Material scroll loops).
    func glassCard(
        accent: Color? = nil,
        cornerRadius: CGFloat = 24,
        padding: CGFloat = 18
    ) -> some View {
        modifier(BigNoteGlassCardModifier(accent: accent, cornerRadius: cornerRadius, padding: padding))
    }

    /// Native iOS 26 Liquid Glass for small floating chrome controls (pills, chips, transport).
    func liquidGlassChrome<S: Shape>(in shape: S = Capsule(), interactive: Bool = true) -> some View {
        self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
    }
}
