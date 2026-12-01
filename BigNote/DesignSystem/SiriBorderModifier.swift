//
//  SiriBorderModifier.swift
//  BigNote
//

import SwiftUI

enum SiriStyle {
    static let colors: [Color] = [
        .blue,
        .cyan,
        .green,
        .yellow,
        .orange,
        Color(red: 0.96, green: 0.45, blue: 0.68),
        .purple,
        .blue
    ]

    static let rotationDuration: Double = 3.0
}

struct SiriBorderModifier<S: Shape>: ViewModifier {
    let shape: S
    var lineWidth: CGFloat
    var glowBlur: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double = 0

    func body(content: Content) -> some View {
        let gradient = AngularGradient(
            gradient: Gradient(colors: SiriStyle.colors),
            center: .center,
            angle: .degrees(angle)
        )

        content
            .overlay {
                shape
                    .stroke(gradient, lineWidth: lineWidth)
                    .blur(radius: glowBlur)
                    .opacity(0.65)
                    .allowsHitTesting(false)
            }
            .overlay {
                shape
                    .stroke(gradient, lineWidth: lineWidth)
                    .allowsHitTesting(false)
            }
            .onAppear {
                guard !reduceMotion else { return }
                angle = 0
                withAnimation(.linear(duration: SiriStyle.rotationDuration).repeatForever(autoreverses: false)) {
                    angle = 360
                }
            }
    }
}

extension View {
    func siriBorder(
        cornerRadius: CGFloat = 22,
        lineWidth: CGFloat = 4,
        glowBlur: CGFloat = 3
    ) -> some View {
        modifier(
            SiriBorderModifier(
                shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
                lineWidth: lineWidth,
                glowBlur: glowBlur
            )
        )
    }

    func siriCircleBorder(lineWidth: CGFloat = 1.5, glowBlur: CGFloat = 2) -> some View {
        modifier(
            SiriBorderModifier(
                shape: Circle(),
                lineWidth: lineWidth,
                glowBlur: glowBlur
            )
        )
    }
}

struct SiriGlyph: View {
    let systemName: String
    var size: CGFloat = 10

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double = 0

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(
                AngularGradient(
                    gradient: Gradient(colors: SiriStyle.colors),
                    center: .center,
                    angle: .degrees(angle)
                )
            )
            .onAppear {
                guard !reduceMotion else { return }
                angle = 0
                withAnimation(.linear(duration: SiriStyle.rotationDuration).repeatForever(autoreverses: false)) {
                    angle = 360
                }
            }
    }
}
