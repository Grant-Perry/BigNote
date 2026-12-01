//
//  SyncedVideoPreviewCard.swift
//  BigNote
//

import AVFoundation
import SwiftUI
import UIKit

/// Muted AVPlayer video preview synchronized to BigNote's AudioPlaybackEngine
/// so imported local video files (.mp4 / .mov) play side-by-side with the live Grand Staff & Falling Notes.
struct SyncedVideoPreviewCard: View {
    let url: URL
    let currentTime: Double
    let isPlaying: Bool
    let playbackRate: Float

    @State private var avPlayer = AVPlayer()
    @State private var isCollapsed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Label("Synced Video", systemImage: "film.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.bigNoteAmber)
                Spacer()
                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        isCollapsed.toggle()
                    }
                } label: {
                    Image(systemName: isCollapsed ? "chevron.down" : "chevron.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 26, height: 24)
                        .shadedGlass(cornerRadius: 8, accent: .bigNoteAmber)
                }
                .buttonStyle(.plain)
            }

            if !isCollapsed {
                VideoLayerRepresentable(player: avPlayer)
                    .frame(height: 156)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                    }
            }
        }
        .glassCard(accent: .bigNoteAmber, cornerRadius: 20, padding: 12)
        .onAppear {
            let item = AVPlayerItem(url: url)
            avPlayer.replaceCurrentItem(with: item)
            avPlayer.isMuted = true
            syncToPlayback(forceSeek: true)
        }
        .onDisappear {
            avPlayer.pause()
        }
        .onChange(of: isPlaying) {
            syncToPlayback(forceSeek: true)
        }
        .onChange(of: playbackRate) {
            if isPlaying {
                avPlayer.rate = playbackRate
            }
        }
        .onChange(of: currentTime) { _, newTime in
            let videoTime = avPlayer.currentTime().seconds
            if !videoTime.isFinite || abs(videoTime - newTime) > 0.28 {
                let cm = CMTime(seconds: max(0, newTime), preferredTimescale: 600)
                avPlayer.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
            }
        }
    }

    private func syncToPlayback(forceSeek: Bool) {
        if forceSeek {
            let cm = CMTime(seconds: max(0, currentTime), preferredTimescale: 600)
            avPlayer.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        if isPlaying {
            avPlayer.playImmediately(atRate: playbackRate)
        } else {
            avPlayer.pause()
        }
    }
}

private struct VideoLayerRepresentable: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerContainerUIView {
        let view = PlayerContainerUIView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PlayerContainerUIView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }

    final class PlayerContainerUIView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
