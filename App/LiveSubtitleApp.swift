import SwiftUI

@main
struct LiveSubtitleApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .environmentObject(model.models)
                .environmentObject(model.pip)
                .environmentObject(model.store)
                .localTranslationHost()
        }
    }
}
