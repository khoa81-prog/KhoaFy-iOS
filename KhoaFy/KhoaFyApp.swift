import SwiftUI

@main
struct KhoaFyApp: App {
    @State private var config: ServerConfig? = PrefsStore.shared.loadConfig()

    var body: some Scene {
        WindowGroup {
            Group {
                if let cfg = config {
                    RootShellView(client: SubsonicClient(config: cfg)) {
                        config = nil
                    }
                } else {
                    LoginView { newCfg in
                        config = newCfg
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
    }
}
