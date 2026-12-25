import SwiftUI
import AVFoundation
import UIKit

struct FileThumbnailView: View {
    let file: SharedFile
    @State private var thumbnail: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.secondary.opacity(0.14))

            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                Image(systemName: file.iconName)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.accentColor)
            }

            if file.isVideo {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                    .shadow(radius: 2)
            }
        }
        .frame(width: 46, height: 46)
        .task(id: file.url) {
            guard file.isMedia, thumbnail == nil else { return }
            thumbnail = await loadThumbnail(for: file)
        }
    }

    private func loadThumbnail(for file: SharedFile) async -> UIImage? {
        await Task.detached(priority: .utility) {
            if file.isImage {
                guard let data = try? Data(contentsOf: file.url),
                      let image = UIImage(data: data) else { return nil }
                let maxDim: CGFloat = 120
                let scale = min(maxDim / max(image.size.width, 1), maxDim / max(image.size.height, 1), 1)
                let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                let renderer = UIGraphicsImageRenderer(size: newSize)
                return renderer.image { _ in
                    image.draw(in: CGRect(origin: .zero, size: newSize))
                }
            } else if file.isVideo {
                let asset = AVURLAsset(url: file.url)
                let generator = AVAssetImageGenerator(asset: asset)
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 120, height: 120)
                let time = CMTime(seconds: 0.5, preferredTimescale: 600)
                if let cgImage = try? generator.copyCGImage(at: time, actualTime: nil) {
                    return UIImage(cgImage: cgImage)
                }
            }
            return nil
        }.value
    }
}
