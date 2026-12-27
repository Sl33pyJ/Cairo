import SwiftUI
import WebKit
import AppKit

extension Store {
    func communityID(for series: Series) async throws -> Int {
        guard let mal = Int(series.malID), mal > 0 else { throw AppError.message("Set a MAL ID to open community comments.") }
        struct Response: Decodable {
            struct DataValue: Decodable {
                struct Media: Decodable { let id: Int }
                let Media: Media?
            }
            let data: DataValue?
        }
        var request = URLRequest(url: URL(string: "https://graphql.anilist.co")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "query": "query ($id: Int!) { Media(idMal: $id, type: ANIME) { id } }",
            "variables": ["id": mal]
        ])
        let (data, response) = try await api.session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let id = try JSONDecoder().decode(Response.self, from: data).data?.Media?.id else {
            throw AppError.message("No AniList match was found for this MAL ID.")
        }
        return id
    }
}

struct CommunityComments: View {
    @EnvironmentObject var store: Store
    let series: Series
    let episode: Int
    @State private var animeThread = false
    @State private var anilistID: Int?
    @State private var failure: String?
    @State private var retry = UUID()
    @State private var tacAvailable = false
    @State private var tacStatus = "Checking The Anime Community…"
    @State private var useTAC = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(useTAC && tacAvailable ? "THE ANIME COMMUNITY" : "ANILIST COMMUNITY").font(.system(size: 10, weight: .bold)).tracking(1.5).foregroundStyle(.secondary)
                    Text("Comments").font(.title2.bold())
                }
                Spacer()
                Picker("Discussion", selection: $animeThread) {
                    Text("Anime").tag(true)
                    Text("Episode \(episode)").tag(false)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 220)
            }
            if let anilistID {
                if useTAC && tacAvailable {
                    TACWebView(anilistID: anilistID, episode: animeThread ? 0 : episode)
                        .id("\(anilistID)-\(animeThread ? 0 : episode)-\(retry)")
                        .frame(height: 520).clipShape(RoundedRectangle(cornerRadius: 9))
                } else {
                    if !tacAvailable { Label(tacStatus, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.secondary) }
                    AniListDiscussion(anilistID: anilistID, episode: animeThread ? nil : episode)
                        .id("\(anilistID)-\(animeThread ? 0 : episode)-\(retry)")
                }
            } else if let failure {
                Text(failure).font(.callout).foregroundStyle(.secondary)
                Button("Retry") { retry = UUID() }
            } else {
                ProgressView("Opening community discussion…").controlSize(.small).padding()
            }
            HStack {
                Text(useTAC && tacAvailable ? "The Anime Community" : "Discussion source  ·  AniList").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if tacAvailable {
                    Button(useTAC ? "Use AniList" : "Use The Anime Community") { useTAC.toggle() }.font(.caption)
                }
                Button("Reload comments") { retry = UUID() }.font(.caption)
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).librarySurface(radius: 12)
            .task(id: "\(series.malID)-\(retry)") {
                failure = nil
                do {
                    if anilistID == nil { anilistID = try await store.communityID(for: series) }
                    var request = URLRequest(url: URL(string: "https://theanimecommunity.com/embed.js")!)
                    request.timeoutInterval = 10
                    do {
                        let (data, response) = try await store.api.session.data(for: request)
                        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                        let isScript = !data.isEmpty && !(response.mimeType ?? "").contains("html")
                        tacAvailable = (200..<300).contains(status) && isScript
                        tacStatus = tacAvailable ? "The Anime Community is available." : "The Anime Community is unavailable (HTTP \(status)). Showing AniList discussions."
                    } catch {
                        tacAvailable = false
                        tacStatus = "The Anime Community could not be reached. Showing AniList discussions."
                    }
                    useTAC = tacAvailable
                }
                catch { if !Task.isCancelled { failure = error.localizedDescription } }
            }
    }
}

private struct TACWebView: NSViewRepresentable {
    let anilistID: Int
    let episode: Int
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: config)
        view.uiDelegate = context.coordinator
        view.navigationDelegate = context.coordinator
        let html = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
        <style>html,body{margin:0;background:#171719;color:#eee;font:14px -apple-system,BlinkMacSystemFont,sans-serif}
        #status{padding:18px;color:#aaa}</style></head><body>
        <div id="status">Loading The Anime Community…</div>
        <div id="anime-community-comment-section"></div>
        <script>
        window.theAnimeCommunityConfig = {
          AniList_ID: "\(anilistID)", episodeChapterNumber: "\(episode)", mediaType: "anime",
          removeBorder: "true", removePadding: "true",
          colorScheme: {primaryColor:"#7769ad",backgroundColor:"#171719",dropDownTextColor:"#eeeeee",
          strongTextColor:"#ffffff",primaryTextColor:"#eeeeee",secondaryTextColor:"#aaaaaa",
          iconColor:"#aaaaaa",accentColor:"#333338"}
        };
        </script>
        <script id="anime-community-script" src="https://theanimecommunity.com/embed.js"
          onload="document.getElementById('status').style.display='none'"
          onerror="document.getElementById('status').textContent='The community widget could not load. Use Reload comments to try again.'"></script>
        </body></html>
        """
        view.loadHTMLString(html, baseURL: nil)
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {}
    final class Coordinator: NSObject, WKUIDelegate, WKNavigationDelegate, NSWindowDelegate {
        private var windows: [NSWindow] = []
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            let child = WKWebView(frame: .zero, configuration: configuration)
            child.uiDelegate = self; child.navigationDelegate = self
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 680),
                                  styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.title = "The Anime Community"
            window.contentView = child; window.delegate = self
            window.isReleasedWhenClosed = false
            windows.append(window); window.center(); window.makeKeyAndOrderFront(nil)
            return child
        }
        func windowWillClose(_ notification: Notification) {
            if let window = notification.object as? NSWindow { windows.removeAll { $0 === window } }
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
            if url.scheme == "https" || url.scheme == "about" { decisionHandler(.allow) }
            else { decisionHandler(.cancel) }
        }
    }
}
