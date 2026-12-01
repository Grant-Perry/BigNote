//
//  WaveformScrubberView.swift
//  BigNote
//

import SwiftUI

struct WaveformScrubberView: View {
    let samples: [Float]
    let currentTime: Double
    let duration: Double
    let loopStart: Double?
    let loopEnd: Double?
    let isLoopEnabled: Bool
    var accent: Color = .bigNoteCyan
    var onSeek: (Double) -> Void

    @State private var isDragging = false
    @State private var dragProgress: Double = 0

    private var displayedProgress: Double {
        if isDragging { return dragProgress }
        guard duration > 0 else { return 0 }
        return max(0, min(1, currentTime / duration))
    }

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let height = geo.size.height

                ZStack(alignment: .leading) {
                    // Loop highlight bracket.
                    if isLoopEnabled, let start = loopStart, let end = loopEnd, duration > 0 {
                        let x1 = CGFloat(start / duration) * width
                        let x2 = CGFloat(end / duration) * width
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.bigNoteGold.opacity(0.18))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.bigNoteGold.opacity(0.75), lineWidth: 1.5)
                            }
                            .frame(width: max(6, x2 - x1), height: height)
                            .offset(x: x1)
                    }

                    // Waveform bars.
                    Canvas { ctx, size in
                        let bars = samples.isEmpty ? Array(repeating: Float(0.35), count: 72) : samples
                        let count = bars.count
                        let step = size.width / CGFloat(max(1, count))
                        let barWidth = max(1.8, step * 0.58)
                        let midY = size.height / 2

                        for i in 0..<count {
                            let frac = Double(i) / Double(max(1, count - 1))
                            let barH = max(5, CGFloat(bars[i]) * (size.height - 8))
                            let rect = CGRect(
                                x: CGFloat(i) * step,
                                y: midY - barH / 2,
                                width: barWidth,
                                height: barH
                            )
                            let path = Path(roundedRect: rect, cornerRadius: barWidth / 2)
                            let color: Color = frac <= displayedProgress ? accent : Color.white.opacity(0.24)
                            ctx.fill(path, with: .color(color))
                        }
                    }

                    // Playhead needle.
                    Capsule()
                        .fill(Color.white)
                        .frame(width: 2.5, height: height)
                        .shadow(color: accent.opacity(0.9), radius: 5)
                        .offset(x: max(0, min(width - 2.5, CGFloat(displayedProgress) * width)))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDragging = true
                            dragProgress = max(0, min(1, Double(value.location.x / width)))
                        }
                        .onEnded { value in
                            let finalProgress = max(0, min(1, Double(value.location.x / width)))
                            isDragging = false
                            onSeek(finalProgress * duration)
                        }
                )
            }
            .frame(height: 52)

            HStack {
                Text(formatTime(isDragging ? dragProgress * duration : currentTime))
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                if isLoopEnabled, let a = loopStart, let b = loopEnd {
                    Label("\(formatTime(a)) – \(formatTime(b))", systemImage: "repeat")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.bigNoteGold)
                    Spacer()
                }
                Text(formatTime(duration))
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .shadedGlass(cornerRadius: 18, accent: accent)
    }

    private func formatTime(_ seconds: Double) -> String {
        let clamped = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", clamped / 60, clamped % 60)
    }
}
