import SwiftUI

@main
struct PhongApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .ignoresSafeArea(.all)
                .preferredColorScheme(.dark)
                .statusBarHidden(false)
        }
    }
}
