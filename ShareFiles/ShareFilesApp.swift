import SwiftUI

@main
struct ShareFilesApp: App {
    @StateObject private var store = FileStore()
    @StateObject private var photoService = PhotoLibraryService()
    @StateObject private var pairingStore = PairingStore()
    @StateObject private var server = LocalHTTPServer()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(photoService)
                .environmentObject(pairingStore)
                .environmentObject(server)
                .onAppear {
                    server.attach(store: store, photoService: photoService, pairingStore: pairingStore)
                    photoService.refreshAuthorizationStatus()
                }
                .onOpenURL { url in
                    if url.isFileURL {
                        let imported = store.importSharedURL(url)
                        if imported && !server.isRunning {
                            server.start()
                        }
                    }
                }
        }
    }
}
