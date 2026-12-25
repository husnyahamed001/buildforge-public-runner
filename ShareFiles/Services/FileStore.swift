import Foundation
import Photos
import SwiftUI

@MainActor
final class FileStore: ObservableObject {
    @Published var outgoingFiles: [SharedFile] = []
    @Published var receivedFiles: [SharedFile] = []
    @Published var statusBanner: String?

    private let fm = FileManager.default

    var outgoingDirectory: URL {
        let dir = fm.temporaryDirectory.appendingPathComponent("OutgoingQueue", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Stored in Documents/Received so all received files appear in the iOS Files app.
    var receivedDirectory: URL {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Received", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    init() {
        refreshReceivedFiles()
        refreshOutgoingFiles()
    }

    func refreshOutgoingFiles() {
        outgoingFiles = loadFiles(in: outgoingDirectory)
    }

    func refreshReceivedFiles() {
        receivedFiles = loadFiles(in: receivedDirectory)
    }

    private func loadFiles(in directory: URL) -> [SharedFile] {
        guard let urls = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .creationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .creationDateKey, .isDirectoryKey]),
                  values.isDirectory != true else {
                return nil
            }
            let size = Int64(values.fileSize ?? 0)
            let date = values.creationDate ?? Date()
            return SharedFile(
                id: url.lastPathComponent,
                name: url.lastPathComponent,
                url: url,
                size: size,
                dateAdded: date
            )
        }
        .sorted { $0.dateAdded > $1.dateAdded }
    }

    func addOutgoingFile(from sourceURL: URL, securityScoped: Bool = false) {
        let accessed = securityScoped ? sourceURL.startAccessingSecurityScopedResource() : false
        defer {
            if accessed { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let cleanName = sanitizeFilename(sourceURL.lastPathComponent)
        let dest = uniqueURL(in: outgoingDirectory, filename: cleanName)

        do {
            try fm.copyItem(at: sourceURL, to: dest)
            refreshOutgoingFiles()
        } catch {
            showBanner("Could not add \(cleanName): \(error.localizedDescription)")
        }
    }

    @discardableResult
    func importSharedURL(_ sourceURL: URL) -> Bool {
        guard sourceURL.isFileURL else { return false }
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { sourceURL.stopAccessingSecurityScopedResource() }
        }
        let cleanName = sanitizeFilename(sourceURL.lastPathComponent)
        let dest = uniqueURL(in: outgoingDirectory, filename: cleanName)
        do {
            try fm.copyItem(at: sourceURL, to: dest)
            refreshOutgoingFiles()
            showBanner("Added \(cleanName) to Share Queue")
            return true
        } catch {
            showBanner("Could not import \(cleanName): \(error.localizedDescription)")
            return false
        }
    }

    func removeOutgoingFile(_ file: SharedFile) {
        try? fm.removeItem(at: file.url)
        refreshOutgoingFiles()
    }

    func clearOutgoingFiles() {
        for file in outgoingFiles {
            try? fm.removeItem(at: file.url)
        }
        refreshOutgoingFiles()
    }

    func removeReceivedFile(_ file: SharedFile) {
        try? fm.removeItem(at: file.url)
        refreshReceivedFiles()
    }

    nonisolated func prepareDestinationForUpload(filename: String) -> URL {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Received", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let clean = Self.sanitizeFilenameStatic(filename)
        return Self.uniqueURLStatic(in: dir, filename: clean)
    }

    func saveToPhotos(_ file: SharedFile) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in
                    self.showBanner("Allow Photos access in Settings to save media.")
                }
                return
            }

            PHPhotoLibrary.shared().performChanges({
                if file.isVideo {
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: file.url)
                } else {
                    PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: file.url)
                }
            }) { success, error in
                Task { @MainActor in
                    if success {
                        self.showBanner("Saved \(file.name) to Photos.")
                    } else {
                        self.showBanner("Save failed: \(error?.localizedDescription ?? "Unknown error")")
                    }
                }
            }
        }
    }

    func showBanner(_ message: String) {
        statusBanner = message
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if statusBanner == message {
                statusBanner = nil
            }
        }
    }

    private func sanitizeFilename(_ name: String) -> String {
        Self.sanitizeFilenameStatic(name)
    }

    private func uniqueURL(in directory: URL, filename: String) -> URL {
        Self.uniqueURLStatic(in: directory, filename: filename)
    }

    nonisolated static func sanitizeFilenameStatic(_ raw: String) -> String {
        let base = URL(fileURLWithPath: raw).lastPathComponent
        let replaced = base
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: "..", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return replaced.isEmpty ? "file_\(Int(Date().timeIntervalSince1970))" : replaced
    }

    nonisolated static func uniqueURLStatic(in directory: URL, filename: String) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent(filename)
        if !fm.fileExists(atPath: candidate.path) { return candidate }

        let ext = candidate.pathExtension
        let stem = candidate.deletingPathExtension().lastPathComponent
        var counter = 1
        while fm.fileExists(atPath: candidate.path) {
            let nextName = ext.isEmpty ? "\(stem) (\(counter))" : "\(stem) (\(counter)).\(ext)"
            candidate = directory.appendingPathComponent(nextName)
            counter += 1
        }
        return candidate
    }
}
