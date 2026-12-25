import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct SharedFile: Identifiable, Hashable {
    let id: String
    let name: String
    let url: URL
    let size: Int64
    let dateAdded: Date

    var sizeFormatted: String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    var fileExtension: String {
        url.pathExtension.lowercased()
    }

    var isImage: Bool {
        ["jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "bmp"].contains(fileExtension)
    }

    var isVideo: Bool {
        ["mp4", "mov", "m4v", "avi", "mkv"].contains(fileExtension)
    }

    var isMedia: Bool {
        isImage || isVideo
    }

    var iconName: String {
        if isImage { return "photo" }
        if isVideo { return "video" }
        if fileExtension == "pdf" { return "doc.richtext" }
        if ["zip", "rar", "7z", "tar", "gz"].contains(fileExtension) { return "doc.zipper" }
        return "doc"
    }
}

struct PickedMediaFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            try copyToTemp(received.file, defaultExt: "mov")
        }
        FileRepresentation(importedContentType: .image) { received in
            try copyToTemp(received.file, defaultExt: "jpg")
        }
        FileRepresentation(importedContentType: .data) { received in
            try copyToTemp(received.file, defaultExt: "bin")
        }
    }

    private static func copyToTemp(_ source: URL, defaultExt: String) throws -> PickedMediaFile {
        let ext = source.pathExtension.isEmpty ? defaultExt : source.pathExtension
        let baseName = source.deletingPathExtension().lastPathComponent
        let cleanBase = baseName.isEmpty ? "Media" : baseName
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(cleanBase)_\(UUID().uuidString.prefix(6))")
            .appendingPathExtension(ext)
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.copyItem(at: source, to: dest)
        return PickedMediaFile(url: dest)
    }
}
