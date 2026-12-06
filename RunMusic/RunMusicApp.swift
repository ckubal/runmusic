import SwiftUI
import FirebaseCore
import GoogleSignIn
import BackgroundTasks

@main
struct RunMusicApp: App {
    @StateObject private var authViewModel: AuthViewModel = {
        let instance = AuthViewModel()
        // Set the shared instance so services can access it
        AuthViewModel._sharedInstance = instance
        return instance
    }()
    @StateObject private var backgroundSync = SpotifyBackgroundSync.shared
    
    init() {
        print("🚀🚀🚀 RunMusic App Initializing...")
        NSLog("🚀🚀🚀 RunMusic App Initializing (NSLog)")
        FirebaseApp.configure()
        print("🔥 Firebase configured")
        NSLog("🔥 Firebase configured (NSLog)")
        
        if let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
           let plistDict = NSDictionary(contentsOfFile: path),
           let clientId = plistDict["CLIENT_ID"] as? String {
            let config = GIDConfiguration(clientID: clientId)
            GIDSignIn.sharedInstance.configuration = config
        }
        
        // Register background task handlers
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.runmusic.spotify-sync", using: nil) { task in
            if let refreshTask = task as? BGAppRefreshTask {
                SpotifyBackgroundSync.shared.handleBackgroundAppRefresh(task: refreshTask)
            }
        }
        
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.runmusic.newrun-check", using: nil) { task in
            if let refreshTask = task as? BGAppRefreshTask {
                NewRunDetectionService.shared.handleBackgroundAppRefresh(task: refreshTask)
            }
        }
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(authViewModel)
                .onOpenURL { url in
                    GIDSignIn.sharedInstance.handle(url)
                }
                .onReceive(NotificationCenter.default.publisher(
                    for: UIApplication.didEnterBackgroundNotification
                )) { _ in
                    // Schedule background tasks when app goes to background
                    NewRunDetectionService.shared.scheduleBackgroundRefresh()
                }
        }
    }
}