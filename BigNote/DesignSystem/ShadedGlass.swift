//
//  ShadedGlass.swift
//  BigNote
//

import SwiftUI

enum ShadedGlassValidation: Sendable, Equatable {
    case none
    case correct
    case incorrect
}

struct ShadedGlassModifier: ViewModifier {
    var cornerRadius: CGFloat
    var isFocused: Bool
    var accent: Color
    var borderWidth: CGFloat
    var validation: ShadedGlassValidation

    private var activeStrokeColor: Color {
        switch validation {
        case .correct:
            return .bigNoteMint
        case .incorrect:
            return .bigNoteCoral
        case .none:
            return isFocused ? accent : Color.white.opacity(0.16)
        }
    }

    private var validationWash: Color {
        switch validation {
        case .correct:
            return Color.bigNoteMint.opacity(0.14)
        case .incorrect:
            return Color.bigNoteCoral.opacity(0.14)
        case .none:
            return isFocused ? accent.opacity(0.16) : .clear
        }
    }

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.bigNoteWellTop.opacity(0.95),
                                Color.bigNoteWellBottom.opacity(0.88)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(validationWash)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(activeStrokeColor, lineWidth: isFocused ? max(borderWidth, 1.5) : borderWidth)
                    }
                    .shadow(
                        color: isFocused ? accent.opacity(0.32) : .clear,
                        radius: isFocused ? 10 : 0,
                        y: 2
                    )
            }
    }
}

extension View {
    func shadedGlass(
        cornerRadius: CGFloat = 14,
        isFocused: Bool = false,
        accent: Color = .bigNoteCyan,
        borderWidth: CGFloat = 1,
        validation: ShadedGlassValidation = .none
    ) -> some View {
        modifier(
            ShadedGlassModifier(
                cornerRadius: cornerRadius,
                isFocused: isFocused,
                accent: accent,
                borderWidth: borderWidth,
                validation: validation
            )
        )
    }
}

struct ShadedGlassButton: View {
    let title: String
    var systemImage: String?
    var isEnabled: Bool = true
    var accent: Color = .bigNoteCyan
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent)
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(isEnabled ? 0.94 : 0.45))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .shadedGlass(cornerRadius: 12, isFocused: false, accent: accent)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.6)
    }
}
