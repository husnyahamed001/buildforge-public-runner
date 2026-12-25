import SwiftUI
import UIKit

struct SettingsTabView: View {
    @EnvironmentObject var store: FileStore
    @EnvironmentObject var photoService: PhotoLibraryService
    @EnvironmentObject var pairingStore: PairingStore
    @EnvironmentObject var server: LocalHTTPServer

    @State private var freeSpaceText: String = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Security & Access") {
                    Toggle("Require 4-Digit PIN", isOn: $server.pinEnabled)

                    if server.pinEnabled {
                        HStack {
                            Text("Laptop PIN (Full Access)")
                            Spacer()
                            Text(server.sessionPIN)
                                .font(.system(.body, design: .monospaced).bold())
                            Button {
                                server.regeneratePIN()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .buttonStyle(.borderless)
                        }

                        HStack {
                            Text("Friend PIN (Send/Receive)")
                            Spacer()
                            Text(server.friendPIN)
                                .font(.system(.body, design: .monospaced).bold())
                            Button {
                                server.regenerateFriendPIN()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .buttonStyle(.borderless)
                        }

                        Toggle("Skip PIN on USB Cable (localhost)", isOn: $server.usbSkipPIN)
                    }

                    Toggle("Allow Laptop Photo Library Import", isOn: $server.allowPhotoLibraryAccess)
                    Toggle("Keep Screen Awake While Server Runs", isOn: $server.keepScreenAwake)
                }

                Section {
                    if pairingStore.trustedDevices.isEmpty {
                        Text("No paired laptops yet. Connect from ShareFiles Desktop on Windows using your Laptop PIN once to pair.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(pairingStore.trustedDevices) { device in
                            HStack {
                                Image(systemName: "laptopcomputer")
                                    .foregroundColor(.accentColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name)
                                        .font(.subheadline.weight(.medium))
                                    Text("Paired \(device.pairedAt.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                pairingStore.revoke(pairingStore.trustedDevices[index])
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Trusted Paired Laptops")
                        Spacer()
                        if !pairingStore.trustedDevices.isEmpty {
                            Button("Revoke All") {
                                pairingStore.revokeAll()
                                store.showBanner("Revoked all paired laptops")
                            }
                            .font(.caption)
                        }
                    }
                }

                                Section("Free Up Backed-Up Space") {
                    if photoService.stagedCleanupItems.isEmpty {
                        Text("After a verified backup on ShareFiles Desktop, click \"Send to iPhone Cleanup\" on your laptop to review and safely delete backed-up videos here.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        let totalBytes = photoService.stagedCleanupItems.reduce(Int64(0)) { $0 + $1.size }
                        let totalText = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(photoService.stagedCleanupItems.count) backed-up item(s)")
                                    .font(.subheadline.weight(.semibold))
                                Text("Reclaimable: \(totalText) (moves to Recently Deleted)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                        }

                        ForEach(photoService.stagedCleanupItems.prefix(6)) { item in
                            HStack {
                                Image(systemName: item.mediaType == "video" ? "video" : "photo")
                                    .foregroundColor(.accentColor)
                                Text(item.filename)
                                    .font(.caption)
                                    .lineLimit(1)
                                Spacer()
                                Text(item.sizeFormatted)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }

                        Button(role: .destructive) {
                            let ids = photoService.stagedCleanupItems.map { $0.id }
                            Task {
                                do {
                                    let deleted = try await photoService.deleteStagedAssets(ids: ids)
                                    store.showBanner("Moved \(deleted) item(s) to Recently Deleted")
                                } catch {
                                    store.showBanner("Cleanup cancelled")
                                }
                            }
                        } label: {
                            Label("Delete All Backed-Up Items (\(totalText))", systemImage: "trash")
                        }

                        Button("Dismiss List") {
                            photoService.clearStagedCleanup()
                        }
                        .font(.caption)
                    }
                }

                Section("Text & Link Beam") {
                    TextField("Shared clipboard text...", text: $server.sharedClipboardText, axis: .vertical)
                        .lineLimit(2...5)

                    HStack {
                        Button("Paste from iPhone") {
                            if let clip = UIPasteboard.general.string {
                                server.sharedClipboardText = clip
                                store.showBanner("Ready to pull from laptop")
                            }
                        }
                        Spacer()
                        Button("Copy to iPhone") {
                            UIPasteboard.general.string = server.sharedClipboardText
                            store.showBanner("Copied to iPhone clipboard")
                        }
                    }
                    .font(.subheadline)
                }

                Section("Photos Permission & Storage") {
                    HStack {
                        Text("Photos Library Access")
                        Spacer()
                        Text(photoService.isAuthorized ? "Granted" : "Not Granted")
                            .foregroundColor(photoService.isAuthorized ? .green : .orange)
                            .font(.subheadline.weight(.semibold))
                    }

                    if !photoService.isAuthorized {
                        Button("Grant Full Photos Access") {
                            Task { _ = await photoService.requestAccess() }
                        }
                    } else if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        Link("Manage in iOS Settings", destination: settingsURL)
                    }

                    HStack {
                        Text("iPhone Free Storage")
                        Spacer()
                        Text(freeSpaceText)
                            .foregroundColor(.secondary)
                    }

                    Button("Clear Temporary Stream Cache") {
                        clearTempCache()
                    }
                    .foregroundColor(.red)
                }
            }
            .navigationTitle("Settings")
            .onAppear {
                photoService.refreshAuthorizationStatus()
                let free = NetworkUtils.freeDiskSpaceBytes()
                freeSpaceText = ByteCountFormatter.string(fromByteCount: free, countStyle: .file)
            }
        }
    }

    private func clearTempCache() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("PhotoStreamTemp", isDirectory: true)
        try? FileManager.default.removeItem(at: tempDir)
        store.showBanner("Temporary cache cleared")
    }
}
