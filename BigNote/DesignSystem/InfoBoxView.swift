//
//  InfoBoxView.swift
//  BigNote
//

import SwiftUI

struct InfoBoxView: View {
    let title: String
    let bodyText: String
    var width: CGFloat = 290
    var maxBodyHeight: CGFloat = 340
    var titleIcon: String?
    var titleIconColor: Color = .bigNoteCyan
    var onClose: (() -> Void)?

    var body: some View {
        InfoPanelChrome {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    if let titleIcon {
                        Image(systemName: titleIcon)
                            .font(.headline)
                            .foregroundStyle(titleIconColor)
                    }
                    Text(title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                    Spacer(minLength: 8)
                    if let onClose {
                        Button("Close", systemImage: "xmark.circle.fill", action: onClose)
                            .labelStyle(.iconOnly)
                            .font(.title3)
                            .foregroundStyle(.white.opacity(0.65))
                            .buttonStyle(.plain)
                    }
                }

                ScrollView {
                    InfoBoxMarkdown(text: bodyText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: maxBodyHeight)
            }
            .padding(18)
        }
        .frame(width: width)
    }
}
