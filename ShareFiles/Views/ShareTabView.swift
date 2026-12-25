import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

enum QRShareProfile: String, CaseIterable, Identifiable {
    case laptop = "My Laptop"
    case friend = "Friend"

    var id: String { rawValue }
}

struct ShareTabView: View {
    @EnvironmentObject var store: FileStore
    @EnvironmentObject var photoService: PhotoLibraryService
    @EnvironmentObject var server: LocalHTTPServer

    @Binding var isDimmed: Bool

    @State private var qrProfile: QRShareProfile = .laptop
    @State private var showQuickPairQR = false
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var showFileImporter = false
    @State private var isImportingMedia = false

    private var activePIN: String {
        qrProfile == .laptop ? server.sessionPIN : server.friendPIN
    }

    private var quickPairCode: String {
        let encodedURL = server.serverURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? server.serverURL
        return "sharefiles://pair?url=\(encodedURL)&pin=\(server.sessionPIN)"
    }

    var body: some View {
        NavigationStack {
            List {
                // MARK: - Hero Status Card
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(server.isRunning ? Color.green : Color.secondary.opacity(0.5))
                                    .frame(width: 10, height: 10)
                                Text(server.isRunning ? "Server Online" : "Server Offline")
                                    .font(.headline)
                            }
                            Spacer()
                            if server.bonjourActive {
                                Text("Auto-Discover On")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(.green)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.green.opacity(0.14))
                                    .clipShape(Capsule())
                            }
                            if server.isRunning {
                                Button {
                                    isDimmed = true
                                } label: {
                                    Label("Dim", systemImage: "moon.fill")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(server.endpoints) { ep in
                                    HStack(spacing: 5) {
                                        Image(systemName: iconForKind(ep.kind))
                                            .font(.caption2)
                                        Text(ep.label)
                                            .font(.caption2.weight(.semibold))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.accentColor.opacity(0.14))
                                    .foregroundColor(.accentColor)
                                    .clipShape(Capsule())
                                }
                            }
                        }

                        if let transfer = server.activeTransfer {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("\(transfer.direction): \(transfer.filename)")
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(transfer.progressText)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                ProgressView(value: transfer.progress)
                                    .tint(.green)
                            }
                            .padding(10)
                            .background(Color.secondary.opacity(0.1))
                            .cornerRadius(10)
                        }

                        Button {
                            let generator = UIImpactFeedbackGenerator(style: .medium)
                            generator.impactOccurred()
                            server.toggle()
                        } label: {
                            HStack {
                                Image(systemName: server.isRunning ? "stop.circle.fill" : "play.circle.fill")
                                Text(server.isRunning ? "Stop Transfer Server" : "Start Transfer Server")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(server.isRunning ? .red : .accentColor)

                        if let error = server.lastError {
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                    }
                    .padding(.vertical, 6)
                }

                // MARK: - Dual QR Switcher
                if server.isRunning, !server.serverURL.isEmpty {
                    Section("Connect Device") {
                        VStack(spacing: 14) {
                            Picker("Access Profile", selection: $qrProfile) {
                                ForEach(QRShareProfile.allCases) { profile in
                                    Text(profile.rawValue).tag(profile)
                                }
                            }
                            .pickerStyle(.segmented)

                            Text(qrProfile == .laptop
                                 ? "Full Photos Library import, queued files, upload, and Text Beam."
                                 : "Queued files and upload dropzone only. Your Photos library stays hidden.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)

                            let qrPayload = (qrProfile == .laptop && showQuickPairQR) ? quickPairCode : server.serverURL
                            if let qr = NetworkUtils.generateQRCode(from: qrPayload) {
                                Image(uiImage: qr)
                                    .interpolation(.none)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 176, height: 176)
                                    .padding(10)
                                    .background(Color.white)
                                    .cornerRadius(14)
                                    .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                            }

                            if qrProfile == .laptop {
                                HStack(spacing: 10) {
                                    Button {
                                        showQuickPairQR.toggle()
                                    } label: {
                                        Label(showQuickPairQR ? "Show Web URL QR" : "Show Quick-Pair QR", systemImage: "qrcode")
                                            .font(.caption.weight(.semibold))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Button {
                                        UIPasteboard.general.string = quickPairCode
                                        store.showBanner("Copied Quick-Pair code for Windows")
                                    } label: {
                                        Label("Copy Pair Code", systemImage: "link.badge.plus")
                                            .font(.caption.weight(.semibold))
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                }
                            }

                            if server.pinEnabled {
                                HStack(spacing: 10) {
                                    Text(qrProfile == .laptop ? "Laptop PIN:" : "Friend PIN:")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                    Text(activePIN)
                                        .font(.system(.title3, design: .monospaced).bold())
                                    Button {
                                        if qrProfile == .laptop {
                                            server.regeneratePIN()
                                        } else {
                                            server.regenerateFriendPIN()
                                        }
                                    } label: {
                                        Image(systemName: "arrow.clockwise")
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }

                            Divider()

                            VStack(spacing: 8) {
                                ForEach(server.endpoints) { ep in
                                    HStack {
                                        Label(ep.label, systemImage: iconForKind(ep.kind))
                                            .font(.caption.weight(.medium))
                                            .foregroundColor(.secondary)
                                        Spacer()
                                        Text(ep.url)
                                            .font(.system(.caption, design: .monospaced))
                                        Button {
                                            UIPasteboard.general.string = ep.url
                                            store.showBanner("Copied \(ep.label) address")
                                        } label: {
                                            Image(systemName: "doc.on.doc")
                                                .font(.caption)
                                        }
                                        .buttonStyle(.borderless)
                                    }
                                }
                            }

                            Button("Refresh Network Addresses") {
                                server.refreshEndpoints()
                            }
                            .font(.caption.weight(.medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                }

                if !photoService.isAuthorized {
                    Section("Full Photos & Videos Backup") {
                        Button {
                            Task { _ = await photoService.requestAccess() }
                        } label: {
                            Label("Grant Full Photos Access for Laptop Import", systemImage: "photo.stack")
                        }
                    }
                }

                Section {
                    HStack(spacing: 10) {
                        PhotosPicker(
                            selection: $selectedPhotoItems,
                            matching: .any(of: [.images, .videos])
                        ) {
                            Label("Photos / Videos", systemImage: "photo.on.rectangle.angled")
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            showFileImporter = true
                        } label: {
                            Label("Documents", systemImage: "doc.badge.plus")
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))

                    if isImportingMedia {
                        HStack {
                            ProgressView()
                            Text("Preparing selected media...")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    HStack {
                        Text("Files Ready to Send (\(store.outgoingFiles.count))")
                        Spacer()
                        if !store.outgoingFiles.isEmpty {
                            Button("Clear All") {
                                store.clearOutgoingFiles()
                            }
                            .font(.caption)
                        }
                    }
                }

                if store.outgoingFiles.isEmpty {
                    Text("Pick photos, videos, or documents to share with friends or your laptop.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(store.outgoingFiles) { file in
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
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            store.removeOutgoingFile(store.outgoingFiles[index])
                        }
                    }
                }
            }
            .navigationTitle("ShareFiles")
            .onChange(of: selectedPhotoItems) { newItems in
                guard !newItems.isEmpty else { return }
                isImportingMedia = true
                Task {
                    for item in newItems {
                        if let media = try? await item.loadTransferable(type: PickedMediaFile.self) {
                            store.addOutgoingFile(from: media.url, securityScoped: false)
                        }
                    }
                    selectedPhotoItems = []
                    isImportingMedia = false
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.item],
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result {
                    for url in urls {
                        store.addOutgoingFile(from: url, securityScoped: true)
                    }
                }
            }
        }
    }

    private func iconForKind(_ kind: String) -> String {
        switch kind {
        case "wifi": return "wifi"
        case "hotspot": return "personalhotspot"
        default: return "cable.connector"
        }
    }
}
