import Foundation
import Photos
import AVFoundation
import CryptoKit
import UIKit

struct PhotoAlbumItem: Codable, Identifiable {
    let id: String
    let title: String
    let count: Int
    let kind: String // "smart" or "user"
}

struct PhotoAssetItem: Codable, Identifiable {
    let id: String
    let filename: String
    let mediaType: String // "image" or "video"
    let width: Int
    let height: Int
    let duration: Double
    let creationDate: String
    let creationTimestamp: Double
    let year: Int
    let month: Int
    let isFavorite: Bool
    let size: Int64
    let sizeFormatted: String
    let isCloudOnly: Bool
    let isLivePhoto: Bool
    let isScreenshot: Bool
    let albumName: String
}

struct PhotoPageResponse: Codable {
    let total: Int
    let offset: Int
    let limit: Int
    let items: [PhotoAssetItem]
}

enum ExportedAssetPayload {
    case memory(data: Data, filename: String, contentType: String, sha256: String?)
    case file(url: URL, filename: String, contentType: String, sha256: String?)
}

enum PhotoLibraryError: Error, LocalizedError {
    case unauthorized
    case assetNotFound
    case resourceNotFound
    case exportFailed(String)

    var errorDescription: String? {
        switch self {
        case .unauthorized: return "Photos library access not granted."
        case .assetNotFound: return "Photo or video not found."
        case .resourceNotFound: return "Media resource unavailable."
        case .exportFailed(let reason): return "Export failed: \(reason)"
        }
    }
}

final class PhotoLibraryService: ObservableObject {
    @Published @MainActor var authorizationStatus: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published @MainActor var stagedCleanupItems: [PhotoAssetItem] = []

    private let imageManager = PHCachingImageManager()
    private let thumbCache: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.countLimit = 300
        cache.totalCostLimit = 40 * 1024 * 1024
        return cache
    }()

    private let isoFormatter: ISO8601DateFormatter = {
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime]
        return fmt
    }()

    var isAuthorized: Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        return status == .authorized || status == .limited
    }

    @MainActor
    func refreshAuthorizationStatus() {
        authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    func requestAccess() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        await MainActor.run {
            self.authorizationStatus = status
        }
        return status == .authorized || status == .limited
    }

    func fetchAlbums() -> [PhotoAlbumItem] {
        guard isAuthorized else { return [] }

        var albums: [PhotoAlbumItem] = []

        let allCount = PHAsset.fetchAssets(with: defaultFetchOptions()).count
        albums.append(PhotoAlbumItem(id: "all", title: "All Photos & Videos", count: allCount, kind: "smart"))

        let smartSubtypes: [PHAssetCollectionSubtype] = [
            .smartAlbumFavorites,
            .smartAlbumVideos,
            .smartAlbumScreenshots,
            .smartAlbumSelfPortraits,
            .smartAlbumLivePhotos
        ]
        for subtype in smartSubtypes {
            let collections = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: subtype, options: nil)
            collections.enumerateObjects { collection, _, _ in
                let count = PHAsset.fetchAssets(in: collection, options: self.defaultFetchOptions()).count
                if count > 0 {
                    albums.append(PhotoAlbumItem(
                        id: collection.localIdentifier,
                        title: collection.localizedTitle ?? "Album",
                        count: count,
                        kind: "smart"
                    ))
                }
            }
        }

        let userAlbums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        userAlbums.enumerateObjects { collection, _, _ in
            let count = PHAsset.fetchAssets(in: collection, options: self.defaultFetchOptions()).count
            if count > 0 {
                albums.append(PhotoAlbumItem(
                    id: collection.localIdentifier,
                    title: collection.localizedTitle ?? "Untitled Album",
                    count: count,
                    kind: "user"
                ))
            }
        }

        return albums
    }

    func fetchAssets(albumID: String?, mediaType: String?, offset: Int, limit: Int) -> PhotoPageResponse {
        guard isAuthorized else {
            return PhotoPageResponse(total: 0, offset: offset, limit: limit, items: [])
        }

        let safeOffset = max(0, offset)
        let safeLimit = max(1, min(limit, 200))
        let options = defaultFetchOptions()

        var predicates: [NSPredicate] = []
        switch mediaType?.lowercased() {
        case "image", "photos":
            predicates.append(NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue))
        case "video", "videos":
            predicates.append(NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue))
        case "favorites":
            predicates.append(NSPredicate(format: "isFavorite == YES"))
        case "screenshots":
            predicates.append(NSPredicate(format: "(mediaSubtypes & %d) != 0", PHAssetMediaSubtype.photoScreenshot.rawValue))
        default:
            break
        }

        if !predicates.isEmpty {
            options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        }

        let fetchResult: PHFetchResult<PHAsset>
        var forcedAlbumTitle: String? = nil
        if let albumID, !albumID.isEmpty, albumID != "all",
           let collection = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albumID], options: nil).firstObject {
            fetchResult = PHAsset.fetchAssets(in: collection, options: options)
            forcedAlbumTitle = collection.localizedTitle
        } else {
            fetchResult = PHAsset.fetchAssets(with: options)
        }

        let total = fetchResult.count
        guard safeOffset < total else {
            return PhotoPageResponse(total: total, offset: safeOffset, limit: safeLimit, items: [])
        }

        let userAlbumMap: [String: String] = forcedAlbumTitle == nil ? buildUserAlbumMap() : [:]
        let end = min(total, safeOffset + safeLimit)
        let calendar = Calendar.current
        var items: [PhotoAssetItem] = []
        items.reserveCapacity(end - safeOffset)

        for idx in safeOffset..<end {
            let asset = fetchResult.object(at: idx)
            let created = asset.creationDate ?? Date()
            let comps = calendar.dateComponents([.year, .month], from: created)

            let resources = PHAssetResource.assetResources(for: asset)
            let primary = pickPrimaryResource(from: resources, for: asset)
            let filename = resolvedFilename(from: resources, primary: primary, for: asset)
            let size = resourceFileSize(primary)
            let isCloudOnly = !(resourceIsLocallyAvailable(primary))
            let hasPairedVideo = pickPairedLiveVideo(from: resources) != nil
            let isLivePhoto = asset.mediaSubtypes.contains(.photoLive) && hasPairedVideo
            let isScreenshot = asset.mediaSubtypes.contains(.photoScreenshot)
            let resolvedAlbum = forcedAlbumTitle
                ?? userAlbumMap[asset.localIdentifier]
                ?? (isScreenshot ? "Screenshots" : "Camera Roll")

            items.append(PhotoAssetItem(
                id: asset.localIdentifier,
                filename: filename,
                mediaType: asset.mediaType == .video ? "video" : "image",
                width: asset.pixelWidth,
                height: asset.pixelHeight,
                duration: asset.duration,
                creationDate: isoFormatter.string(from: created),
                creationTimestamp: created.timeIntervalSince1970,
                year: comps.year ?? 2026,
                month: comps.month ?? 1,
                isFavorite: asset.isFavorite,
                size: size,
                sizeFormatted: ByteCountFormatter.string(fromByteCount: size, countStyle: .file),
                isCloudOnly: isCloudOnly,
                isLivePhoto: isLivePhoto,
                isScreenshot: isScreenshot,
                albumName: resolvedAlbum
            ))
        }

        return PhotoPageResponse(total: total, offset: safeOffset, limit: safeLimit, items: items)
    }

    private func buildUserAlbumMap() -> [String: String] {
        var map: [String: String] = [:]
        let userAlbums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        userAlbums.enumerateObjects { collection, _, _ in
            let title = (collection.localizedTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return }
            let assets = PHAsset.fetchAssets(in: collection, options: nil)
            assets.enumerateObjects { asset, _, _ in
                if map[asset.localIdentifier] == nil {
                    map[asset.localIdentifier] = title
                }
            }
        }
        return map
    }

    func fetchThumbnailData(assetID: String, maxSize: CGFloat = 320) async -> Data? {
        guard isAuthorized else { return nil }

        let cacheKey = "\(assetID)_\(Int(maxSize))" as NSString
        if let cached = thumbCache.object(forKey: cacheKey) {
            return cached as Data
        }

        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [assetID], options: nil).firstObject else {
            return nil
        }

        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        options.isSynchronous = false

        let targetSize = CGSize(width: maxSize, height: maxSize)

        return await withCheckedContinuation { continuation in
            var resumed = false
            imageManager.requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFill,
                options: options
            ) { image, info in
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if isDegraded { return }
                guard !resumed else { return }
                resumed = true

                if let image, let data = image.jpegData(compressionQuality: 0.72) {
                    self.thumbCache.setObject(data as NSData, forKey: cacheKey, cost: data.count)
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    func exportAssetToTempFile(assetID: String, compatible: Bool) async throws -> (url: URL, filename: String, contentType: String) {
        guard isAuthorized else { throw PhotoLibraryError.unauthorized }
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [assetID], options: nil).firstObject else {
            throw PhotoLibraryError.assetNotFound
        }

        let resources = PHAssetResource.assetResources(for: asset)
        guard let primary = pickPrimaryResource(from: resources, for: asset) else {
            throw PhotoLibraryError.resourceNotFound
        }

        let originalName = resolvedFilename(from: resources, primary: primary, for: asset)
        let ext = (originalName as NSString).pathExtension.lowercased()

        if compatible {
            if asset.mediaType == .image && ["heic", "heif", "dng", "tiff"].contains(ext) {
                return try await exportCompatibleJPEG(asset: asset, originalName: originalName)
            }
            if asset.mediaType == .video && ext != "mp4" {
                return try await exportCompatibleMP4(asset: asset, originalName: originalName)
            }
        }

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("PhotoStreamTemp", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let dest = tempDir.appendingPathComponent("\(UUID().uuidString)_\(FileStore.sanitizeFilenameStatic(originalName))")

        let reqOptions = PHAssetResourceRequestOptions()
        reqOptions.isNetworkAccessAllowed = true

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHAssetResourceManager.default().writeData(for: primary, toFile: dest, options: reqOptions) { error in
                if let error {
                    try? FileManager.default.removeItem(at: dest)
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }

        return (dest, originalName, mimeType(forExtension: ext))
    }

    /// Fast export: streams photos <= 25 MB directly from RAM (zero flash temp-file writes) and optionally computes SHA-256 once.
    func exportAssetFast(assetID: String, compatible: Bool, includeSHA256: Bool) async throws -> ExportedAssetPayload {
        guard isAuthorized else { throw PhotoLibraryError.unauthorized }
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [assetID], options: nil).firstObject else {
            throw PhotoLibraryError.assetNotFound
        }
        let resources = PHAssetResource.assetResources(for: asset)
        guard let primary = pickPrimaryResource(from: resources, for: asset) else {
            throw PhotoLibraryError.resourceNotFound
        }

        let originalName = resolvedFilename(from: resources, primary: primary, for: asset)
        let ext = (originalName as NSString).pathExtension.lowercased()
        let knownSize = resourceFileSize(primary)
        let needsConversion = compatible && (
            (asset.mediaType == .image && ["heic", "heif", "dng", "tiff"].contains(ext)) ||
            (asset.mediaType == .video && ext != "mp4")
        )

        if !needsConversion && asset.mediaType == .image && knownSize > 0 && knownSize <= 25_000_000 {
            let reqOptions = PHAssetResourceRequestOptions()
            reqOptions.isNetworkAccessAllowed = true
            let data: Data = try await withCheckedThrowingContinuation { continuation in
                var buffer = Data()
                buffer.reserveCapacity(Int(knownSize))
                PHAssetResourceManager.default().requestData(for: primary, options: reqOptions, dataReceivedHandler: { chunk in
                    buffer.append(chunk)
                }, completionHandler: { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: buffer)
                    }
                })
            }
            let digest = includeSHA256 ? Self.sha256Hex(forData: data) : nil
            return .memory(data: data, filename: originalName, contentType: mimeType(forExtension: ext), sha256: digest)
        }

        let exported = try await exportAssetToTempFile(assetID: assetID, compatible: compatible)
        let digest = includeSHA256 ? (try? Self.sha256Hex(forFileAt: exported.url)) : nil
        return .file(url: exported.url, filename: exported.filename, contentType: exported.contentType, sha256: digest)
    }

    static func sha256Hex(forData data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Exports the paired MOV video clip for a Live Photo using the same base stem as the photo.
    func exportLivePhotoVideoToTempFile(assetID: String) async throws -> (url: URL, filename: String, contentType: String) {
        guard isAuthorized else { throw PhotoLibraryError.unauthorized }
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [assetID], options: nil).firstObject else {
            throw PhotoLibraryError.assetNotFound
        }
        let resources = PHAssetResource.assetResources(for: asset)
        guard let paired = pickPairedLiveVideo(from: resources) else {
            throw PhotoLibraryError.resourceNotFound
        }
        let primary = pickPrimaryResource(from: resources, for: asset)
        let photoName = resolvedFilename(from: resources, primary: primary, for: asset)
        let stem = (photoName as NSString).deletingPathExtension
        let outName = "\(stem).MOV"

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("PhotoStreamTemp", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let dest = tempDir.appendingPathComponent("\(UUID().uuidString)_\(FileStore.sanitizeFilenameStatic(outName))")

        let reqOptions = PHAssetResourceRequestOptions()
        reqOptions.isNetworkAccessAllowed = true

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHAssetResourceManager.default().writeData(for: paired, toFile: dest, options: reqOptions) { error in
                if let error {
                    try? FileManager.default.removeItem(at: dest)
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }

        return (dest, outName, "video/quicktime")
    }

    private func pickPairedLiveVideo(from resources: [PHAssetResource]) -> PHAssetResource? {
        return resources.first(where: { $0.type == .fullSizePairedVideo })
            ?? resources.first(where: { $0.type == .pairedVideo })
    }

    /// Computes SHA-256 hex digest of a file on disk using streaming chunks (low RAM).
    static func sha256Hex(forFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 524_288), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func exportCompatibleJPEG(asset: PHAsset, originalName: String) async throws -> (url: URL, filename: String, contentType: String) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        options.isSynchronous = false

        let jpegData: Data = try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                guard let data, let image = UIImage(data: data), let converted = image.jpegData(compressionQuality: 0.92) else {
                    continuation.resume(throwing: PhotoLibraryError.exportFailed("Could not convert image to JPEG"))
                    return
                }
                continuation.resume(returning: converted)
            }
        }

        let stem = (originalName as NSString).deletingPathExtension
        let outName = "\(stem).jpg"
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("PhotoStreamTemp", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let dest = tempDir.appendingPathComponent("\(UUID().uuidString)_\(FileStore.sanitizeFilenameStatic(outName))")
        try jpegData.write(to: dest)

        return (dest, outName, "image/jpeg")
    }

    private func exportCompatibleMP4(asset: PHAsset, originalName: String) async throws -> (url: URL, filename: String, contentType: String) {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat

        let avAsset: AVAsset = try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { resultAsset, _, _ in
                if let resultAsset {
                    continuation.resume(returning: resultAsset)
                } else {
                    continuation.resume(throwing: PhotoLibraryError.exportFailed("Could not load video asset"))
                }
            }
        }

        guard let exportSession = AVAssetExportSession(asset: avAsset, presetName: AVAssetExportPresetHighestQuality) else {
            throw PhotoLibraryError.exportFailed("Could not create MP4 export session")
        }

        let stem = (originalName as NSString).deletingPathExtension
        let outName = "\(stem).mp4"
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("PhotoStreamTemp", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let dest = tempDir.appendingPathComponent("\(UUID().uuidString)_\(FileStore.sanitizeFilenameStatic(outName))")

        exportSession.outputURL = dest
        exportSession.outputFileType = .mp4
        exportSession.shouldOptimizeForNetworkUse = true

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            exportSession.exportAsynchronously {
                continuation.resume()
            }
        }

        guard exportSession.status == .completed else {
            try? FileManager.default.removeItem(at: dest)
            throw PhotoLibraryError.exportFailed(exportSession.error?.localizedDescription ?? "MP4 export failed")
        }

        return (dest, outName, "video/mp4")
    }

    private func defaultFetchOptions() -> PHFetchOptions {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        return options
    }

    private func pickPrimaryResource(from resources: [PHAssetResource], for asset: PHAsset) -> PHAssetResource? {
        if asset.mediaType == .video {
            return resources.first(where: { $0.type == .fullSizeVideo })
                ?? resources.first(where: { $0.type == .video })
                ?? resources.first
        } else {
            return resources.first(where: { $0.type == .fullSizePhoto })
                ?? resources.first(where: { $0.type == .photo })
                ?? resources.first
        }
    }

    /// Returns exact iPhone filename; for edited renders (FullSizeRender.*), uses `<OriginalStem>_edited.<ext>`.
    private func resolvedFilename(from resources: [PHAssetResource], primary: PHAssetResource?, for asset: PHAsset) -> String {
        let primaryName = primary?.originalFilename ?? defaultFilename(for: asset)
        let isEditedRender = (primary?.type == .fullSizePhoto || primary?.type == .fullSizeVideo)
            || primaryName.lowercased().hasPrefix("fullsizerender")

        if isEditedRender {
            let baseResource: PHAssetResource?
            if asset.mediaType == .video {
                baseResource = resources.first(where: { $0.type == .video })
            } else {
                baseResource = resources.first(where: { $0.type == .photo })
            }
            if let baseName = baseResource?.originalFilename, !baseName.isEmpty {
                let baseStem = (baseName as NSString).deletingPathExtension
                let renderExt = (primaryName as NSString).pathExtension
                let ext = renderExt.isEmpty ? (baseName as NSString).pathExtension : renderExt
                if !baseStem.isEmpty && !ext.isEmpty {
                    return "\(baseStem)_edited.\(ext)"
                }
            }
        }
        return primaryName
    }

    private func resourceFileSize(_ resource: PHAssetResource?) -> Int64 {
        guard let resource else { return 0 }
        if let value = resource.value(forKey: "fileSize") as? Int64 {
            return value
        }
        if let value = resource.value(forKey: "fileSize") as? CLong {
            return Int64(value)
        }
        return 0
    }

    private func resourceIsLocallyAvailable(_ resource: PHAssetResource?) -> Bool {
        guard let resource else { return true }
        if let available = resource.value(forKey: "locallyAvailable") as? Bool {
            return available
        }
        return true
    }

    private func defaultFilename(for asset: PHAsset) -> String {
        let prefix = asset.mediaType == .video ? "VID" : "IMG"
        let ext = asset.mediaType == .video ? "mov" : "jpg"
        return "\(prefix)_\(asset.localIdentifier.prefix(8)).\(ext)"
    }

    private func mimeType(forExtension ext: String) -> String {
        switch ext {
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "heic", "heif": return "image/heic"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "mp4": return "video/mp4"
        case "mov": return "video/quicktime"
        case "m4v": return "video/x-m4v"
        default: return "application/octet-stream"
        }
    }

    /// Stages verified backed-up asset IDs for safe user-confirmed cleanup on iPhone (largest first).
    func stageCleanupCandidates(ids: [String]) async -> Int {
        guard isAuthorized, !ids.isEmpty else { return 0 }
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        let calendar = Calendar.current
        var staged: [PhotoAssetItem] = []
        fetchResult.enumerateObjects { asset, _, _ in
            let created = asset.creationDate ?? Date()
            let comps = calendar.dateComponents([.year, .month], from: created)
            let resources = PHAssetResource.assetResources(for: asset)
            let primary = self.pickPrimaryResource(from: resources, for: asset)
            let filename = self.resolvedFilename(from: resources, primary: primary, for: asset)
            let size = self.resourceFileSize(primary)
            let isLivePhoto = asset.mediaSubtypes.contains(.photoLive) && (self.pickPairedLiveVideo(from: resources) != nil)
            staged.append(PhotoAssetItem(
                id: asset.localIdentifier,
                filename: filename,
                mediaType: asset.mediaType == .video ? "video" : "image",
                width: asset.pixelWidth,
                height: asset.pixelHeight,
                duration: asset.duration,
                creationDate: self.isoFormatter.string(from: created),
                creationTimestamp: created.timeIntervalSince1970,
                year: comps.year ?? 2026,
                month: comps.month ?? 1,
                isFavorite: asset.isFavorite,
                size: size,
                sizeFormatted: ByteCountFormatter.string(fromByteCount: size, countStyle: .file),
                isCloudOnly: !(self.resourceIsLocallyAvailable(primary)),
                isLivePhoto: isLivePhoto,
                isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot),
                albumName: asset.mediaSubtypes.contains(.photoScreenshot) ? "Screenshots" : "Camera Roll"
            ))
        }
        staged.sort { $0.size > $1.size }
        await MainActor.run {
            self.stagedCleanupItems = staged
        }
        return staged.count
    }

    /// Saves an uploaded image or video file directly into the iPhone Photos library.
    func saveFileToPhotosLibrary(url: URL) async -> Bool {
        guard isAuthorized else { return false }
        let ext = url.pathExtension.lowercased()
        let imageExts: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "gif", "webp"]
        let videoExts: Set<String> = ["mov", "mp4", "m4v"]
        let isImage = imageExts.contains(ext)
        let isVideo = videoExts.contains(ext)
        guard isImage || isVideo else { return false }

        return await withCheckedContinuation { continuation in
            PHPhotoLibrary.shared().performChanges({
                if isVideo {
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
                } else {
                    PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url)
                }
            }) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }

    /// Triggers Apple's native confirmation sheet to move backed-up assets to Recently Deleted.
    func deleteStagedAssets(ids: [String]) async throws -> Int {
        guard isAuthorized else { throw PhotoLibraryError.unauthorized }
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        let count = fetchResult.count
        guard count > 0 else { return 0 }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(fetchResult)
            }) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: PhotoLibraryError.exportFailed("Deletion cancelled"))
                }
            }
        }

        let deletedSet = Set(ids)
        await MainActor.run {
            self.stagedCleanupItems.removeAll { deletedSet.contains($0.id) }
        }
        return count
    }

    @MainActor
    func clearStagedCleanup() {
        stagedCleanupItems.removeAll()
    }
}
