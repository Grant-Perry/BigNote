//
//  AppleMusicPickerView.swift
//  BigNote
//

import MediaPlayer
import SwiftUI

struct AppleMusicPickerView: UIViewControllerRepresentable {
    var onSelectTrack: (URL, String, String) -> Void
    var onUnavailableDRM: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> MPMediaPickerController {
        let picker = MPMediaPickerController(mediaTypes: .music)
        picker.allowsPickingMultipleItems = false
        picker.showsCloudItems = false
        picker.showsItemsWithProtectedAssets = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: MPMediaPickerController, context: Context) {}

    final class Coordinator: NSObject, MPMediaPickerControllerDelegate {
        let parent: AppleMusicPickerView

        init(parent: AppleMusicPickerView) {
            self.parent = parent
        }

        func mediaPicker(_ mediaPicker: MPMediaPickerController, didPickMediaItems mediaItemCollection: MPMediaItemCollection) {
            parent.dismiss()
            guard let item = mediaItemCollection.items.first else { return }
            let title = item.title ?? "Apple Music Track"
            let artist = item.artist ?? "Unknown Artist"

            if let assetURL = item.assetURL {
                parent.onSelectTrack(assetURL, title, artist)
            } else {
                parent.onUnavailableDRM("\"\(title)\" is DRM-protected. Try Browse → YouTube or Live Mic instead.")
            }
        }

        func mediaPickerDidCancel(_ mediaPicker: MPMediaPickerController) {
            parent.dismiss()
        }
    }
}
