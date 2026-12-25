import Foundation
import Network
import UIKit

enum ClientAccessLevel: String {
    case none
    case friend
    case laptop
}

struct ActiveTransferState: Equatable {
    let direction: String // "Sending" or "Receiving"
    let filename: String
    let bytesTransferred: Int64
    let totalBytes: Int64

    var progress: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(bytesTransferred) / Double(totalBytes)))
    }

    var progressText: String {
        let done = ByteCountFormatter.string(fromByteCount: bytesTransferred, countStyle: .file)
        let total = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
        return "\(done) / \(total)"
    }
}

@MainActor
final class LocalHTTPServer: ObservableObject {
    @Published var isRunning = false
    @Published var serverURL: String = ""
    @Published var endpoints: [NetworkEndpoint] = []
    @Published var pinEnabled = true
    @Published var sessionPIN: String = NetworkUtils.generatePIN()
    @Published var friendPIN: String = NetworkUtils.generatePIN()
    @Published var allowPhotoLibraryAccess = true
    @Published var usbSkipPIN = true
    @Published var keepScreenAwake = true {
        didSet {
            UIApplication.shared.isIdleTimerDisabled = isRunning && keepScreenAwake
        }
    }
    @Published var bonjourActive = false
    @Published var sharedClipboardText: String = ""
    @Published var clipboardVersion: Int = 0
    @Published var activeTransfer: ActiveTransferState?
    @Published var lastError: String?

    let port: UInt16 = 8080

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.husny.sharefiles.http", qos: .userInitiated)
    private weak var store: FileStore?
    private weak var photoService: PhotoLibraryService?
    private weak var pairingStore: PairingStore?

    func attach(store: FileStore, photoService: PhotoLibraryService, pairingStore: PairingStore) {
        self.store = store
        self.photoService = photoService
        self.pairingStore = pairingStore
        UIDevice.current.isBatteryMonitoringEnabled = true
        refreshEndpoints()
    }

    func toggle() {
        if isRunning { stop() } else { start() }
    }

    func regeneratePIN() {
        sessionPIN = NetworkUtils.generatePIN()
    }

    func regenerateFriendPIN() {
        friendPIN = NetworkUtils.generatePIN()
    }

    func refreshEndpoints() {
        endpoints = NetworkUtils.activeEndpoints(port: port)
        if let primary = endpoints.first(where: { $0.kind == "wifi" || $0.kind == "hotspot" }) ?? endpoints.first {
            serverURL = primary.url
        } else {
            serverURL = "http://localhost:\(port)"
        }
    }

    func start() {
        stop()
        lastError = nil

        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            lastError = "Invalid port."
            return
        }

        do {
            let tcpOptions = NWProtocolTCP.Options()
            tcpOptions.noDelay = true
            let params = NWParameters(tls: nil, tcp: tcpOptions)
            let listener = try NWListener(using: params, on: nwPort)
            // Advertise over Bonjour/mDNS so the Windows companion app auto-discovers this iPhone
            listener.service = NWListener.Service(name: UIDevice.current.name, type: "_sharefiles._tcp")
            listener.serviceRegistrationUpdateHandler = { [weak self] change in
                Task { @MainActor in
                    switch change {
                    case .add: self?.bonjourActive = true
                    case .remove: self?.bonjourActive = false
                    @unknown default: break
                    }
                }
            }

            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.refreshEndpoints()
                        UIApplication.shared.isIdleTimerDisabled = self.keepScreenAwake
                    case .failed(let error):
                        self.lastError = error.localizedDescription
                        self.stop()
                    default:
                        break
                    }
                }
            }

            listener.newConnectionHandler = { [weak self] connection in
                self?.handleNewConnection(connection)
            }

            listener.start(queue: queue)
            self.listener = listener
        } catch {
            lastError = error.localizedDescription
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
        bonjourActive = false
        serverURL = ""
        activeTransfer = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func resolveAccessLevel(pin: String, deviceToken: String, isLoopback: Bool) -> ClientAccessLevel {
        if let _ = pairingStore?.matchingDevice(forToken: deviceToken) {
            return .laptop
        }
        if !pinEnabled {
            return .laptop
        }
        if usbSkipPIN && isLoopback {
            return .laptop
        }
        if pin == sessionPIN {
            return .laptop
        }
        if pin == friendPIN {
            return .friend
        }
        return .none
    }

    nonisolated private func isLoopbackConnection(_ connection: NWConnection) -> Bool {
        if case let .hostPort(host, _) = connection.endpoint {
            let hostStr = "\(host)"
            return hostStr == "127.0.0.1" || hostStr == "::1" || hostStr == "localhost"
        }
        return false
    }

    nonisolated private func handleNewConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        readRequestHeaders(connection: connection, buffer: Data())
    }

    nonisolated private func readRequestHeaders(connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            if error != nil {
                connection.cancel()
                return
            }

            var current = buffer
            if let data { current.append(data) }

            let separator = Data("\r\n\r\n".utf8)
            if let range = current.range(of: separator) {
                let headerData = current[..<range.lowerBound]
                let initialBody = Data(current[range.upperBound...])
                self.routeRequest(connection: connection, headerData: headerData, initialBody: initialBody)
                return
            }

            if isComplete || current.count > 65_536 {
                self.sendResponse(connection: connection, status: "400 Bad Request", contentType: "text/plain", body: Data("Bad Request".utf8))
                return
            }

            self.readRequestHeaders(connection: connection, buffer: current)
        }
    }

    nonisolated private func routeRequest(connection: NWConnection, headerData: Data, initialBody: Data) {
        guard let headerString = String(data: headerData, encoding: .utf8) else {
            sendResponse(connection: connection, status: "400 Bad Request", contentType: "text/plain", body: Data())
            return
        }

        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            sendResponse(connection: connection, status: "400 Bad Request", contentType: "text/plain", body: Data())
            return
        }

        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else {
            sendResponse(connection: connection, status: "400 Bad Request", contentType: "text/plain", body: Data())
            return
        }

        let method = String(parts[0])
        let rawTarget = String(parts[1])

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let idx = line.firstIndex(of: ":") {
                let key = line[..<idx].trimmingCharacters(in: .whitespaces).lowercased()
                let value = line[line.index(after: idx)...].trimmingCharacters(in: .whitespaces)
                headers[key] = value
            }
        }

        let components = URLComponents(string: "http://localhost" + rawTarget)
        let path = components?.path ?? "/"
        let queryItems = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        let providedPin = headers["x-pin"] ?? queryItems["pin"] ?? ""
        let providedToken = headers["x-device-token"] ?? queryItems["token"] ?? ""
        let rangeHeader = headers["range"]
        let loopback = isLoopbackConnection(connection)

        if method == "GET" && path == "/" {
            sendResponse(connection: connection, status: "200 OK", contentType: "text/html; charset=utf-8", body: Data(WebPortalHTML.page.utf8))
            return
        }

        Task { @MainActor in
            let access = self.resolveAccessLevel(pin: providedPin, deviceToken: providedToken, isLoopback: loopback)

            if method == "POST" && path == "/api/verify-pin" {
                if access != .none {
                    let body = "{\"ok\":true,\"accessLevel\":\"\(access.rawValue)\"}"
                    self.sendResponse(connection: connection, status: "200 OK", contentType: "application/json", body: Data(body.utf8))
                } else {
                    self.sendResponse(connection: connection, status: "401 Unauthorized", contentType: "application/json", body: Data("{\"ok\":false}".utf8))
                }
                return
            }

            // Trusted Laptop Pairing: requires Laptop-level access (PIN, USB localhost, or PIN disabled)
            if method == "POST" && path == "/api/pair" {
                guard access == .laptop, let pairingStore = self.pairingStore else {
                    self.sendResponse(connection: connection, status: "401 Unauthorized", contentType: "application/json", body: Data("{\"error\":\"Laptop PIN required to pair\"}".utf8))
                    return
                }
                let deviceName = queryItems["name"]?.removingPercentEncoding ?? "Windows Laptop"
                let device = pairingStore.pairDevice(name: deviceName)
                self.store?.showBanner("Paired trusted laptop: \(device.name)")
                let payload: [String: Any] = [
                    "ok": true,
                    "deviceId": device.id,
                    "deviceName": device.name,
                    "token": device.token
                ]
                let json = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data("{\"ok\":false}".utf8)
                self.sendResponse(connection: connection, status: "200 OK", contentType: "application/json", body: json)
                return
            }

            guard access != .none else {
                self.sendResponse(connection: connection, status: "401 Unauthorized", contentType: "application/json", body: Data("{\"error\":\"PIN or trusted token required\"}".utf8))
                return
            }

            if method == "GET" && path == "/api/status" {
                self.refreshEndpoints()
                let freeBytes = NetworkUtils.freeDiskSpaceBytes()
                let totalBytes = ((try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())[.systemSize]) as? NSNumber)?.int64Value ?? 0
                let rawBattery = UIDevice.current.batteryLevel
                let batteryPct = rawBattery >= 0 ? Int(round(rawBattery * 100)) : -1
                let isCharging = UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full
                let payload: [String: Any] = [
                    "appVersion": "3.6.1",
                    "deviceName": UIDevice.current.name,
                    "accessLevel": access.rawValue,
                    "bonjourActive": self.bonjourActive,
                    "photoLibraryEnabled": self.allowPhotoLibraryAccess && access == .laptop,
                    "photoLibraryAuthorized": self.photoService?.isAuthorized ?? false,
                    "freeDiskBytes": freeBytes,
                    "totalDiskBytes": totalBytes,
                    "freeDiskFormatted": ByteCountFormatter.string(fromByteCount: freeBytes, countStyle: .file),
                    "batteryLevel": batteryPct,
                    "batteryCharging": isCharging,
                    "outgoingCount": self.store?.outgoingFiles.count ?? 0,
                    "receivedCount": self.store?.receivedFiles.count ?? 0,
                    "endpoints": self.endpoints.map { ["id": $0.id, "label": $0.label, "url": $0.url, "kind": $0.kind] }
                ]
                let json = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data("{}".utf8)
                self.sendResponse(connection: connection, status: "200 OK", contentType: "application/json", body: json)
                return
            }

            if method == "GET" && path == "/api/files" {
                let items = (self.store?.outgoingFiles ?? []).map { file in
                    [
                        "id": file.id,
                        "name": file.name,
                        "size": file.size,
                        "sizeFormatted": file.sizeFormatted
                    ] as [String: Any]
                }
                let json = (try? JSONSerialization.data(withJSONObject: items)) ?? Data("[]".utf8)
                self.sendResponse(connection: connection, status: "200 OK", contentType: "application/json", body: json)
                return
            }

            if method == "GET" && path.hasPrefix("/download/") {
                let encodedID = String(path.dropFirst("/download/".count))
                let fileID = encodedID.removingPercentEncoding ?? encodedID
                if let file = self.store?.outgoingFiles.first(where: { $0.id == fileID }) {
                    self.streamFileDownload(
                        connection: connection,
                        fileURL: file.url,
                        filename: file.name,
                        contentType: "application/octet-stream",
                        rangeHeader: rangeHeader,
                        deleteAfterStreaming: false
                    )
                } else {
                    self.sendResponse(connection: connection, status: "404 Not Found", contentType: "text/plain", body: Data("File not found".utf8))
                }
                return
            }

            if method == "POST" && path == "/upload" {
                guard let contentLength = Int64(headers["content-length"] ?? ""), contentLength >= 0 else {
                    self.sendResponse(connection: connection, status: "411 Length Required", contentType: "text/plain", body: Data("Missing Content-Length".utf8))
                    return
                }
                let rawName = queryItems["name"]?.removingPercentEncoding ?? "upload.bin"
                let saveToPhotos = (queryItems["saveToPhotos"] == "1")
                guard let store = self.store else {
                    self.sendResponse(connection: connection, status: "500 Internal Server Error", contentType: "text/plain", body: Data())
                    return
                }
                let destination = store.prepareDestinationForUpload(filename: rawName)
                self.receiveUploadStream(
                    connection: connection,
                    destination: destination,
                    expectedLength: contentLength,
                    initialBody: initialBody,
                    saveToPhotos: saveToPhotos
                )
                return
            }

            if path.hasPrefix("/api/albums") || path.hasPrefix("/api/photos") || path.hasPrefix("/api/clipboard") || path.hasPrefix("/api/cleanup") {
                guard access == .laptop else {
                    self.sendResponse(connection: connection, status: "403 Forbidden", contentType: "application/json", body: Data("{\"error\":\"Laptop access required\"}".utf8))
                    return
                }

                if path == "/api/clipboard" {
                    if method == "GET" {
                        if let pb = UIPasteboard.general.string, pb != self.sharedClipboardText {
                            self.sharedClipboardText = pb
                            self.clipboardVersion += 1
                        }
                        let payload: [String: Any] = ["text": self.sharedClipboardText, "version": self.clipboardVersion]
                        let json = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data("{\"text\":\"\",\"version\":0}".utf8)
                        self.sendResponse(connection: connection, status: "200 OK", contentType: "application/json", body: json)
                        return
                    }
                    if method == "POST" {
                        let expectedLen = Int(headers["content-length"] ?? "0") ?? 0
                        self.readSmallBody(connection: connection, initialBody: initialBody, expectedLength: expectedLen) { bodyData in
                            let newText = String(data: bodyData, encoding: .utf8) ?? ""
                            Task { @MainActor in
                                if newText != self.sharedClipboardText {
                                    self.sharedClipboardText = newText
                                    self.clipboardVersion += 1
                                    UIPasteboard.general.string = newText
                                }
                                let resp = "{\"ok\":true,\"version\":\(self.clipboardVersion)}"
                                self.sendResponse(connection: connection, status: "200 OK", contentType: "application/json", body: Data(resp.utf8))
                            }
                        }
                        return
                    }
                }

                if path == "/api/cleanup/stage" && method == "POST" {
                    let expectedLen = Int(headers["content-length"] ?? "0") ?? 0
                    self.readSmallBody(connection: connection, initialBody: initialBody, expectedLength: expectedLen) { bodyData in
                        let parsed = (try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any]) ?? [:]
                        let ids = (parsed["ids"] as? [String]) ?? []
                        Task { @MainActor in
                            guard let photoService = self.photoService else {
                                self.sendResponse(connection: connection, status: "500 Internal Server Error", contentType: "application/json", body: Data("{\"ok\":false}".utf8))
                                return
                            }
                            let count = await photoService.stageCleanupCandidates(ids: ids)
                            self.store?.showBanner("\(count) backed-up item(s) ready to review in Settings")
                            let resp = "{\"ok\":true,\"stagedCount\":\(count)}"
                            self.sendResponse(connection: connection, status: "200 OK", contentType: "application/json", body: Data(resp.utf8))
                        }
                    }
                    return
                }

                guard self.allowPhotoLibraryAccess, let photoService = self.photoService else {
                    self.sendResponse(connection: connection, status: "403 Forbidden", contentType: "application/json", body: Data("{\"error\":\"Photo library sharing is turned off\"}".utf8))
                    return
                }

                if method == "GET" && path == "/api/albums" {
                    Task.detached {
                        let albums = photoService.fetchAlbums()
                        let json = (try? JSONEncoder().encode(albums)) ?? Data("[]".utf8)
                        self.sendResponse(connection: connection, status: "200 OK", contentType: "application/json", body: json)
                    }
                    return
                }

                if method == "GET" && path == "/api/photos" {
                    let albumID = queryItems["album"]
                    let mediaType = queryItems["type"]
                    let offset = Int(queryItems["offset"] ?? "0") ?? 0
                    let limit = Int(queryItems["limit"] ?? "60") ?? 60
                    Task.detached {
                        let page = photoService.fetchAssets(albumID: albumID, mediaType: mediaType, offset: offset, limit: limit)
                        let json = (try? JSONEncoder().encode(page)) ?? Data("{\"total\":0,\"offset\":0,\"limit\":60,\"items\":[]}".utf8)
                        self.sendResponse(connection: connection, status: "200 OK", contentType: "application/json", body: json)
                    }
                    return
                }

                if method == "GET" && path == "/api/photos/thumb" {
                    guard let assetID = queryItems["id"], !assetID.isEmpty else {
                        self.sendResponse(connection: connection, status: "400 Bad Request", contentType: "text/plain", body: Data("Missing id".utf8))
                        return
                    }
                    let size = CGFloat(Double(queryItems["size"] ?? "320") ?? 320)
                    Task.detached {
                        if let thumb = await photoService.fetchThumbnailData(assetID: assetID, maxSize: size) {
                            self.sendResponse(
                                connection: connection,
                                status: "200 OK",
                                contentType: "image/jpeg",
                                body: thumb,
                                extraHeaders: ["Cache-Control: public, max-age=3600"]
                            )
                        } else {
                            self.sendResponse(connection: connection, status: "404 Not Found", contentType: "text/plain", body: Data("Thumbnail not found".utf8))
                        }
                    }
                    return
                }

                if method == "GET" && path == "/api/photos/checksum" {
                    guard let assetID = queryItems["id"], !assetID.isEmpty else {
                        self.sendResponse(connection: connection, status: "400 Bad Request", contentType: "text/plain", body: Data("Missing id".utf8))
                        return
                    }
                    let compatible = (queryItems["format"]?.lowercased() == "compatible")
                    Task.detached {
                        do {
                            let exported = try await photoService.exportAssetToTempFile(assetID: assetID, compatible: compatible)
                            defer { try? FileManager.default.removeItem(at: exported.url) }
                            let digest = try PhotoLibraryService.sha256Hex(forFileAt: exported.url)
                            let attrs = try? FileManager.default.attributesOfItem(atPath: exported.url.path)
                            let size = (attrs?[.size] as? Int64) ?? 0
                            let payload: [String: Any] = ["id": assetID, "filename": exported.filename, "size": size, "sha256": digest]
                            let json = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data("{}".utf8)
                            self.sendResponse(connection: connection, status: "200 OK", contentType: "application/json", body: json)
                        } catch {
                            self.sendResponse(connection: connection, status: "500 Internal Server Error", contentType: "text/plain", body: Data(error.localizedDescription.utf8))
                        }
                    }
                    return
                }

                if method == "GET" && path == "/api/photos/file" {
                    guard let assetID = queryItems["id"], !assetID.isEmpty else {
                        self.sendResponse(connection: connection, status: "400 Bad Request", contentType: "text/plain", body: Data("Missing id".utf8))
                        return
                    }
                    let compatible = (queryItems["format"]?.lowercased() == "compatible")
                    let wantSHA = (queryItems["sha256"] == "1")
                    Task.detached {
                        do {
                            let payload = try await photoService.exportAssetFast(assetID: assetID, compatible: compatible, includeSHA256: wantSHA)
                            switch payload {
                            case .memory(let data, let filename, let contentType, let sha256):
                                self.streamMemoryDownload(
                                    connection: connection,
                                    data: data,
                                    filename: filename,
                                    contentType: contentType,
                                    rangeHeader: rangeHeader,
                                    sha256Header: sha256
                                )
                            case .file(let url, let filename, let contentType, let sha256):
                                self.streamFileDownload(
                                    connection: connection,
                                    fileURL: url,
                                    filename: filename,
                                    contentType: contentType,
                                    rangeHeader: rangeHeader,
                                    deleteAfterStreaming: true,
                                    sha256Header: sha256
                                )
                            }
                        } catch {
                            self.sendResponse(connection: connection, status: "500 Internal Server Error", contentType: "text/plain", body: Data(error.localizedDescription.utf8))
                        }
                    }
                    return
                }

                if method == "GET" && path == "/api/photos/live-video" {
                    guard let assetID = queryItems["id"], !assetID.isEmpty else {
                        self.sendResponse(connection: connection, status: "400 Bad Request", contentType: "text/plain", body: Data("Missing id".utf8))
                        return
                    }
                    Task.detached {
                        do {
                            let exported = try await photoService.exportLivePhotoVideoToTempFile(assetID: assetID)
                            self.streamFileDownload(
                                connection: connection,
                                fileURL: exported.url,
                                filename: exported.filename,
                                contentType: exported.contentType,
                                rangeHeader: rangeHeader,
                                deleteAfterStreaming: true
                            )
                        } catch {
                            self.sendResponse(connection: connection, status: "404 Not Found", contentType: "text/plain", body: Data(error.localizedDescription.utf8))
                        }
                    }
                    return
                }
            }

            self.sendResponse(connection: connection, status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8))
        }
    }

    nonisolated private func updateTransferProgress(direction: String, filename: String, transferred: Int64, total: Int64) {
        Task { @MainActor in
            self.activeTransfer = ActiveTransferState(
                direction: direction,
                filename: filename,
                bytesTransferred: transferred,
                totalBytes: total
            )
        }
    }

    nonisolated private func clearTransferProgress() {
        Task { @MainActor in
            self.activeTransfer = nil
        }
    }

    nonisolated private func readSmallBody(
        connection: NWConnection,
        initialBody: Data,
        expectedLength: Int,
        completion: @escaping (Data) -> Void
    ) {
        let clamped = min(max(0, expectedLength), 1_048_576)
        if initialBody.count >= clamped {
            completion(Data(initialBody.prefix(clamped)))
            return
        }
        readSmallBodyChunk(
            connection: connection,
            accumulated: initialBody,
            targetLength: clamped,
            completion: completion
        )
    }

    nonisolated private func readSmallBodyChunk(
        connection: NWConnection,
        accumulated: Data,
        targetLength: Int,
        completion: @escaping (Data) -> Void
    ) {
        let remaining = targetLength - accumulated.count
        connection.receive(minimumIncompleteLength: 1, maximumLength: remaining) { [weak self] data, _, isComplete, error in
            var next = accumulated
            if let data { next.append(data) }
            if next.count >= targetLength || isComplete || error != nil {
                completion(Data(next.prefix(targetLength)))
            } else {
                self?.readSmallBodyChunk(
                    connection: connection,
                    accumulated: next,
                    targetLength: targetLength,
                    completion: completion
                )
            }
        }
    }

    nonisolated private func receiveUploadStream(
        connection: NWConnection,
        destination: URL,
        expectedLength: Int64,
        initialBody: Data,
        saveToPhotos: Bool
    ) {
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        guard let handle = try? FileHandle(forWritingTo: destination) else {
            sendResponse(connection: connection, status: "500 Internal Server Error", contentType: "text/plain", body: Data("Cannot write file".utf8))
            return
        }

        var written: Int64 = 0
        if !initialBody.isEmpty {
            let chunk = initialBody.prefix(Int(min(Int64(initialBody.count), expectedLength)))
            try? handle.write(contentsOf: chunk)
            written += Int64(chunk.count)
        }

        updateTransferProgress(direction: "Receiving", filename: destination.lastPathComponent, transferred: written, total: expectedLength)

        if written >= expectedLength {
            finishUpload(connection: connection, handle: handle, destination: destination, saveToPhotos: saveToPhotos)
            return
        }

        readNextUploadChunk(
            connection: connection,
            handle: handle,
            destination: destination,
            expectedLength: expectedLength,
            written: written,
            lastReported: written,
            saveToPhotos: saveToPhotos
        )
    }

    nonisolated private func finishUpload(connection: NWConnection, handle: FileHandle, destination: URL, saveToPhotos: Bool) {
        try? handle.close()
        clearTransferProgress()
        Task { @MainActor in
            var savedToPhotos = false
            if saveToPhotos, let ps = self.photoService {
                savedToPhotos = await ps.saveFileToPhotosLibrary(url: destination)
            }
            self.store?.refreshReceivedFiles()
            if savedToPhotos {
                self.store?.showBanner("Saved \(destination.lastPathComponent) to Photos")
            } else {
                self.store?.showBanner("Received \(destination.lastPathComponent)")
            }
        }
        sendResponse(connection: connection, status: "200 OK", contentType: "application/json", body: Data("{\"ok\":true}".utf8))
    }

    nonisolated private func readNextUploadChunk(
        connection: NWConnection,
        handle: FileHandle,
        destination: URL,
        expectedLength: Int64,
        written: Int64,
        lastReported: Int64,
        saveToPhotos: Bool
    ) {
        let remaining = Int(min(expectedLength - written, 262_144))
        connection.receive(minimumIncompleteLength: 1, maximumLength: remaining) { [weak self] data, _, isComplete, error in
            guard let self else {
                try? handle.close()
                connection.cancel()
                return
            }
            if error != nil {
                try? handle.close()
                try? FileManager.default.removeItem(at: destination)
                self.clearTransferProgress()
                connection.cancel()
                return
            }
            var totalWritten = written
            if let data, !data.isEmpty {
                let slice = data.prefix(Int(min(Int64(data.count), expectedLength - totalWritten)))
                try? handle.write(contentsOf: slice)
                totalWritten += Int64(slice.count)
            }
            var nextReported = lastReported
            if totalWritten - lastReported >= 1_048_576 {
                self.updateTransferProgress(direction: "Receiving", filename: destination.lastPathComponent, transferred: totalWritten, total: expectedLength)
                nextReported = totalWritten
            }
            if totalWritten >= expectedLength {
                self.finishUpload(connection: connection, handle: handle, destination: destination, saveToPhotos: saveToPhotos)
            } else if isComplete {
                try? handle.close()
                try? FileManager.default.removeItem(at: destination)
                self.clearTransferProgress()
                self.sendResponse(connection: connection, status: "400 Bad Request", contentType: "text/plain", body: Data("Incomplete upload".utf8))
            } else {
                self.readNextUploadChunk(
                    connection: connection,
                    handle: handle,
                    destination: destination,
                    expectedLength: expectedLength,
                    written: totalWritten,
                    lastReported: nextReported,
                    saveToPhotos: saveToPhotos
                )
            }
        }
    }

    /// Parses "bytes=<start>-<end?>" for HTTP 206 Partial Content resumable downloads.
    nonisolated private func parseByteRange(_ header: String?, fileSize: Int64) -> (start: Int64, end: Int64)? {
        guard let header = header?.trimmingCharacters(in: .whitespaces),
              header.lowercased().hasPrefix("bytes="),
              fileSize > 0 else { return nil }
        let spec = String(header.dropFirst(6)).split(separator: ",").first.map(String.init) ?? ""
        let bounds = spec.split(separator: "-", omittingEmptySubsequences: false)
        guard bounds.count == 2 else { return nil }

        let startStr = String(bounds[0]).trimmingCharacters(in: .whitespaces)
        let endStr = String(bounds[1]).trimmingCharacters(in: .whitespaces)

        guard let start = Int64(startStr), start >= 0, start < fileSize else { return nil }
        let end: Int64
        if endStr.isEmpty {
            end = fileSize - 1
        } else if let parsedEnd = Int64(endStr) {
            end = min(parsedEnd, fileSize - 1)
        } else {
            return nil
        }
        guard end >= start else { return nil }
        return (start, end)
    }

    nonisolated private func streamMemoryDownload(
        connection: NWConnection,
        data: Data,
        filename: String,
        contentType: String,
        rangeHeader: String?,
        sha256Header: String? = nil
    ) {
        let totalSize = Int64(data.count)
        let safeName = filename.replacingOccurrences(of: "\"", with: "'")
        var statusLine = "HTTP/1.1 200 OK"
        var extraHeaders = ["Accept-Ranges: bytes"]
        if let sha = sha256Header, !sha.isEmpty {
            extraHeaders.append("X-File-SHA256: \(sha)")
        }
        var slice = data
        if let range = parseByteRange(rangeHeader, fileSize: totalSize) {
            statusLine = "HTTP/1.1 206 Partial Content"
            extraHeaders.append("Content-Range: bytes \(range.start)-\(range.end)/\(totalSize)")
            slice = data.subdata(in: Int(range.start)..<(Int(range.end) + 1))
        }
        var headerLines = [
            statusLine,
            "Content-Type: \(contentType)",
            "Content-Length: \(slice.count)",
            "Content-Disposition: attachment; filename=\"\(safeName)\"",
            "Connection: close"
        ]
        headerLines.append(contentsOf: extraHeaders)
        headerLines.append("")
        headerLines.append("")
        var packet = Data(headerLines.joined(separator: "\r\n").utf8)
        packet.append(slice)
        connection.send(content: packet, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    nonisolated private func streamFileDownload(
        connection: NWConnection,
        fileURL: URL,
        filename: String,
        contentType: String,
        rangeHeader: String?,
        deleteAfterStreaming: Bool,
        sha256Header: String? = nil
    ) {
        guard let handle = try? FileHandle(forReadingFrom: fileURL),
              let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let fileSize = attrs[.size] as? Int64 else {
            if deleteAfterStreaming { try? FileManager.default.removeItem(at: fileURL) }
            sendResponse(connection: connection, status: "500 Internal Server Error", contentType: "text/plain", body: Data("Cannot read file".utf8))
            return
        }

        let safeName = filename.replacingOccurrences(of: "\"", with: "'")
        var startOffset: Int64 = 0
        var bytesToSend: Int64 = fileSize
        var statusLine = "HTTP/1.1 200 OK"
        var extraHeaders = ["Accept-Ranges: bytes"]
        if let sha = sha256Header, !sha.isEmpty {
            extraHeaders.append("X-File-SHA256: \(sha)")
        }

        if let range = parseByteRange(rangeHeader, fileSize: fileSize) {
            startOffset = range.start
            bytesToSend = range.end - range.start + 1
            statusLine = "HTTP/1.1 206 Partial Content"
            extraHeaders.append("Content-Range: bytes \(range.start)-\(range.end)/\(fileSize)")
            do {
                try handle.seek(toOffset: UInt64(startOffset))
            } catch {
                try? handle.close()
                if deleteAfterStreaming { try? FileManager.default.removeItem(at: fileURL) }
                sendResponse(connection: connection, status: "500 Internal Server Error", contentType: "text/plain", body: Data("Seek failed".utf8))
                return
            }
        }

        var headerLines = [
            statusLine,
            "Content-Type: \(contentType)",
            "Content-Length: \(bytesToSend)",
            "Content-Disposition: attachment; filename=\"\(safeName)\"",
            "Connection: close"
        ]
        headerLines.append(contentsOf: extraHeaders)
        headerLines.append("")
        headerLines.append("")
        let header = headerLines.joined(separator: "\r\n")

        updateTransferProgress(direction: "Sending", filename: filename, transferred: startOffset, total: fileSize)

        connection.send(content: Data(header.utf8), completion: .contentProcessed { [weak self] error in
            if error != nil {
                try? handle.close()
                if deleteAfterStreaming { try? FileManager.default.removeItem(at: fileURL) }
                self?.clearTransferProgress()
                connection.cancel()
                return
            }
            self?.sendNextDownloadChunk(
                connection: connection,
                handle: handle,
                fileURL: fileURL,
                filename: filename,
                fileSize: fileSize,
                remainingBytes: bytesToSend,
                sentOffset: startOffset,
                lastReported: startOffset,
                deleteAfterStreaming: deleteAfterStreaming
            )
        })
    }

    nonisolated private func sendNextDownloadChunk(
        connection: NWConnection,
        handle: FileHandle,
        fileURL: URL,
        filename: String,
        fileSize: Int64,
        remainingBytes: Int64,
        sentOffset: Int64,
        lastReported: Int64,
        deleteAfterStreaming: Bool
    ) {
        if remainingBytes <= 0 {
            try? handle.close()
            if deleteAfterStreaming { try? FileManager.default.removeItem(at: fileURL) }
            clearTransferProgress()
            connection.cancel()
            return
        }

        let readSize = Int(min(remainingBytes, 1_048_576))
        let chunk = (try? handle.read(upToCount: readSize)) ?? nil
        guard let data = chunk, !data.isEmpty else {
            try? handle.close()
            if deleteAfterStreaming { try? FileManager.default.removeItem(at: fileURL) }
            clearTransferProgress()
            connection.cancel()
            return
        }

        let nextSent = sentOffset + Int64(data.count)
        let nextRemaining = remainingBytes - Int64(data.count)
        var nextReported = lastReported
        if nextSent - lastReported >= 1_048_576 {
            updateTransferProgress(direction: "Sending", filename: filename, transferred: nextSent, total: fileSize)
            nextReported = nextSent
        }

        connection.send(content: data, completion: .contentProcessed { [weak self] sendErr in
            if sendErr != nil {
                try? handle.close()
                if deleteAfterStreaming { try? FileManager.default.removeItem(at: fileURL) }
                self?.clearTransferProgress()
                connection.cancel()
            } else {
                self?.sendNextDownloadChunk(
                    connection: connection,
                    handle: handle,
                    fileURL: fileURL,
                    filename: filename,
                    fileSize: fileSize,
                    remainingBytes: nextRemaining,
                    sentOffset: nextSent,
                    lastReported: nextReported,
                    deleteAfterStreaming: deleteAfterStreaming
                )
            }
        })
    }

    nonisolated private func sendResponse(
        connection: NWConnection,
        status: String,
        contentType: String,
        body: Data,
        extraHeaders: [String] = []
    ) {
        var lines = [
            "HTTP/1.1 \(status)",
            "Content-Type: \(contentType)",
            "Content-Length: \(body.count)",
            "Connection: close"
        ]
        lines.append(contentsOf: extraHeaders)
        lines.append("")
        lines.append("")

        var payload = Data(lines.joined(separator: "\r\n").utf8)
        payload.append(body)

        connection.send(content: payload, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}
