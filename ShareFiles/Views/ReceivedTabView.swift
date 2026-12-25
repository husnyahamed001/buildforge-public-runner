import SwiftUI
import UIKit

struct ReceivedTabView: View {
    @EnvironmentObject var store: FileStore

    var body: some View {
        NavigationStack {
            List {
                if store.receivedFiles.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "tray.and.arrow.down")
                            .font(.largeTitle)
                            .foregroundColor(.secondary)
                        Text("No received files yet")
                            .font(.headline)
                        Text("Files sent from your laptop or a friend's phone appear here and inside the iOS Files app (On My iPhone → ShareFiles → Received).")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                } else {
                    ForEach(store.receivedFiles) { file in
                        HStack(spacing: 12) {
                            FileThumbnailView(file: file)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(file.name)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                Text(file.sizeFormatted)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Spacer()

                            if file.isMedia {
                                Button {
                                    let gen = UINotificationFeedbackGenerator()
                                    gen.notificationOccurred(.success)
                                    store.saveToPhotos(file)
                                } label: {
                                    Image(systemName: "square.and.arrow.down")
                                }
                                .buttonStyle(.borderless)
                                .help("Save to Photos")
                            }

                            ShareLink(item: file.url) {
                                Image(systemName: "square.and.arrow.up")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            store.removeReceivedFile(store.receivedFiles[index])
                        }
                    }
                }
            }
            .navigationTitle("Received")
            .refreshable {
                store.refreshReceivedFiles()
            }
        }
    }
}
