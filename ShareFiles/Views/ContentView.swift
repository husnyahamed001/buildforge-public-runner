import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: FileStore
    @EnvironmentObject var server: LocalHTTPServer
    @State private var isDimmed = false

    var body: some View {
        ZStack(alignment: .top) {
            TabView {
                ShareTabView(isDimmed: $isDimmed)
                    .tabItem {
                        Label("Share", systemImage: "wifi")
                    }

                ReceivedTabView()
                    .tabItem {
                        Label("Received", systemImage: "tray.and.arrow.down")
                    }
                    .badge(store.receivedFiles.count)

                SettingsTabView()
                    .tabItem {
                        Label("Settings", systemImage: "gearshape")
                    }
            }

            if let message = store.statusBanner {
                Text(message)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.accentColor.cornerRadius(22))
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if isDimmed {
                ZStack {
                    Color.black.opacity(0.96)
                        .ignoresSafeArea()
                    VStack(spacing: 14) {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color.green.opacity(0.8))
                                .frame(width: 8, height: 8)
                            Text("Night Sync Active")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white.opacity(0.65))
                        }

                        if let transfer = server.activeTransfer {
                            VStack(spacing: 6) {
                                Text("\(transfer.direction): \(transfer.filename)")
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(.white.opacity(0.6))
                                    .lineLimit(1)
                                ProgressView(value: transfer.progress)
                                    .tint(.green.opacity(0.75))
                                    .frame(maxWidth: 220)
                                Text(transfer.progressText)
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.45))
                            }
                            .padding(.top, 4)
                        } else {
                            Image(systemName: "moon.zzz.fill")
                                .font(.title2)
                                .foregroundColor(.white.opacity(0.35))
                        }

                        Text("Tap anywhere to wake screen")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.35))
                            .padding(.top, 4)
                    }
                    .padding(24)
                }
                .onTapGesture {
                    isDimmed = false
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.statusBanner)
        .animation(.easeInOut(duration: 0.25), value: isDimmed)
        .onChange(of: server.isRunning) { running in
            if !running { isDimmed = false }
        }
    }
}
