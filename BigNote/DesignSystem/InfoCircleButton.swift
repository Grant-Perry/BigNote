//
//  InfoCircleButton.swift
//  BigNote
//

import SwiftUI

struct InfoCircleButton: View {
    let helpText: String
    var compact: Bool = true
    var topic: BigNoteInfoTopic?
    var action: (() -> Void)?

    @State private var isShowingTopicPopover = false

    init(
        action: @escaping () -> Void,
        helpText: String = "More info",
        compact: Bool = true
    ) {
        self.action = action
        self.helpText = helpText
        self.compact = compact
        self.topic = nil
    }

    init(topic: BigNoteInfoTopic, compact: Bool = true) {
        self.topic = topic
        self.helpText = "About \(topic.title)"
        self.compact = compact
        self.action = nil
    }

    private var circleSize: CGFloat { compact ? 16 : 18 }
    private var tapTarget: CGFloat { compact ? 28 : 32 }
    private var lineWidth: CGFloat { compact ? 1.25 : 1.5 }
    private var glowBlur: CGFloat { compact ? 1.5 : 2 }
    private var glyphSize: CGFloat { compact ? 9 : 10 }

    var body: some View {
        Button {
            if let action {
                action()
            } else if topic != nil {
                isShowingTopicPopover = true
            }
        } label: {
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: circleSize, height: circleSize)
                    .siriCircleBorder(lineWidth: lineWidth, glowBlur: glowBlur)

                SiriGlyph(systemName: "info", size: glyphSize)
            }
            .frame(width: tapTarget, height: tapTarget)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(helpText)
        .popover(isPresented: $isShowingTopicPopover, arrowEdge: .bottom) {
            if let topic {
                InfoBoxView(
                    title: topic.title,
                    bodyText: topic.bodyText,
                    width: 300,
                    titleIcon: topic.icon,
                    titleIconColor: topic.iconColor,
                    onClose: { isShowingTopicPopover = false }
                )
                .padding(6)
                .presentationCompactAdaptation(.popover)
            }
        }
    }
}
