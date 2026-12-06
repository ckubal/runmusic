import SwiftUI

struct SpotifyConnectionBanner: View {
    enum Context {
        case generalMusic
        case powerSong
    }
    
    let context: Context
    @StateObject private var spotifyService = SpotifyService.shared
    
    var title: String {
        switch context {
        case .generalMusic:
            return spotifyService.isAuthenticated ? "spotify connected!" : "connect spotify for music data"
        case .powerSong:
            return spotifyService.isAuthenticated ? "spotify connected!" : "connect spotify for power song"
        }
    }
    
    var subtitle: String {
        switch context {
        case .generalMusic:
            return spotifyService.isAuthenticated ? "we'll automatically grab track info for your runs" : "see what songs powered your runs"
        case .powerSong:
            return spotifyService.isAuthenticated ? "we'll automatically find your power song" : "find the song that powered your run"
        }
    }
    
    var buttonText: String {
        spotifyService.isAuthenticated ? "connected" : "connect"
    }
    
    var body: some View {
        BannerView(
            icon: "music.note",
            iconColor: .green,
            title: title,
            subtitle: subtitle,
            buttonText: buttonText,
            buttonColor: .green
        ) {
            if !spotifyService.isAuthenticated {
                spotifyService.debugClearAllAuth()
                if let authURL = spotifyService.authURL {
                    UIApplication.shared.open(authURL)
                }
            }
        }
    }
}