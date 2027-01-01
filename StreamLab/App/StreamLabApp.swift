import SwiftUI

@main
struct StreamLabApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        WindowGroup { HomeView() }
    }
}

/// SwiftUI has no hook for finished background downloads (lesson 6) that also
/// hands over the completion handler, so this small delegate receives it.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        DownloadManager.shared.backgroundEventsCompletion = completionHandler
        // iOS delivers the results only once the download session exists again.
        Task { await DownloadManager.shared.reconnect() }
    }
}
