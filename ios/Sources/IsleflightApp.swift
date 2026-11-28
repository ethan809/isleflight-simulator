import SwiftUI

@main
struct IsleflightApp: App {
    var body: some Scene {
        WindowGroup {
            GameView()
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
        }
    }
}
