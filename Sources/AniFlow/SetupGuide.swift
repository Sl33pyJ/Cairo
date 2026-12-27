import SwiftUI
import AppKit

struct SetupGuide: View {
    @EnvironmentObject var look: Appearance
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0
    @State private var notice = ""
    private let pages = ["Welcome", "Library", "Connections", "Privacy"]
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Image(systemName: "play.square.stack.fill").font(.system(size: 34)).foregroundStyle(look.style.accent)
                    .shadow(color: look.style.accent.opacity(0.55), radius: 12)
                VStack(alignment: .leading) {
                    Text("Cairo setup").font(.title.bold())
                    Text("Step \(page + 1) of \(pages.count) · \(pages[page])").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }.buttonStyle(GlowButtonStyle(compact: true))
            }
            ProgressView(value: Double(page + 1), total: Double(pages.count)).tint(look.style.accent)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch page {
                    case 0:
                        Text("Your anime space.").font(.largeTitle.bold())
                        Text("Discover shows, keep a local watchlist, and pick up where you left off. Cairo is free to use. Donations are entirely optional.")
                        Link(destination: URL(string: "https://ko-fi.com/sl33pyt0ast")!) {
                            Label("Support on Ko-fi", systemImage: "cup.and.saucer.fill")
                                .padding(12).background(look.style.accent.opacity(0.15), in: Capsule())
                                .shadow(color: look.style.accent.opacity(0.4), radius: 12)
                        }
                    case 1:
                        Text("Choose your library folder").font(.title.bold())
                        Text("Select a folder on this Mac for video files you have permission to use. Each show gets its own folder.")
                        Text(store.library.preferences.destination).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                        Button("Choose folder…") { store.chooseFolder() }.buttonStyle(GlowButtonStyle())
                        Text("Use Discover to search by title or genre and press + to follow a show. Existing libraries remain on this Mac.")
                    case 2:
                        Text("Optional connections").font(.title.bold())
                        Text("Local playback works without a download client. For your own authorized torrent files, connect qBittorrent’s Web UI in Connections & settings. Enable its Web UI in qBittorrent, then enter its address and credentials in Cairo.")
                        Text("Link a local video from an episode’s detail page. IINA can play MKV and other formats externally. For existing IINA sessions, see the playback tracking instructions in Settings. Connect MyAnimeList to sync after you explicitly mark episodes watched.")
                        Button("Open connection settings") { dismiss(); store.settings = true }.buttonStyle(GlowButtonStyle())
                    default:
                        Text("Your data stays yours").font(.title.bold())
                        Text("Library records and playback positions are stored locally. Credentials are stored in macOS Keychain. Discovery and metadata requests contact AniList and MyAnimeList services. Optional release checks contact Nyaa when enabled.")
                        Text("Buy or stream anime through licensed services and support the creators. Cairo does not grant rights to any media.")
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(18).librarySurface()
            }
            HStack {
                Button("Back") { page -= 1 }.disabled(page == 0).buttonStyle(GlowButtonStyle())
                Spacer()
                Button(page == pages.count - 1 ? "Finish" : "Next") {
                    if page == pages.count - 1 { UserDefaults.standard.set(true, forKey: "setup.completed"); dismiss() }
                    else { page += 1 }
                }.buttonStyle(GlowButtonStyle(prominent: true))
            }
        }.padding(26).frame(width: 580, height: 480).background { LibraryBackdrop() }
    }
}
