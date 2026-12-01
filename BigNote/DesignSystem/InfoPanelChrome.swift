//
//  InfoPanelChrome.swift
//  BigNote
//

import SwiftUI

struct InfoPanelChrome<Content: View>: View {
    var cornerRadius: CGFloat = 22
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(Color.bigNoteObsidian.opacity(0.62))
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .siriBorder(cornerRadius: cornerRadius, lineWidth: 4, glowBlur: 3)
    }
}
