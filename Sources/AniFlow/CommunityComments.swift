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
    @State private var useTAC = false
    @State private var widgetFailure: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(useTAC ? "THE ANIME COMMUNITY" : "ANILIST COMMUNITY").font(.system(size: 10, weight: .bold)).tracking(1.5).foregroundStyle(.secondary)
                    Text("Comments").font(.title2.bold())
                }
                Spacer()
                Picker("Discussion", selection: $animeThread) {
                    Text("Anime").tag(true)
                    Text("Episode \(episode)").tag(false)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 220)
            }
            if let anilistID {
                if useTAC {
                    TACWebView(anilistID: anilistID, episode: animeThread ? 0 : episode) { reason in
                        widgetFailure = reason
                        useTAC = false
                    }
                        .id("\(anilistID)-\(animeThread ? 0 : episode)-\(retry)")
                        .frame(height: 520).clipShape(RoundedRectangle(cornerRadius: 9))
                } else {
                    if let widgetFailure {
                        Label(widgetFailure, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.secondary)
                    }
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
                Text(useTAC ? "The Anime Community" : "Discussion source  ·  AniList").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(useTAC ? "Use AniList" : "Use The Anime Community") {
                    widgetFailure = nil
                    useTAC.toggle()
                }.font(.caption)
                Button("Reload comments") { widgetFailure = nil; retry = UUID() }.font(.caption)
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).librarySurface(radius: 12)
            .task(id: "\(series.malID)-\(retry)") {
                failure = nil
                do {
                    if anilistID == nil { anilistID = try await store.communityID(for: series) }
                }
                catch { if !Task.isCancelled { failure = error.localizedDescription } }
            }
    }
}

private struct TACWebView: NSViewRepresentable {
    let anilistID: Int
    let episode: Int
    let onFailure: (String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onFailure: onFailure) }
    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.userContentController.add(context.coordinator, name: "communityStatus")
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
          colorScheme: {primaryColor:"#d8d8d8",backgroundColor:"#171719",dropDownTextColor:"#eeeeee",
          strongTextColor:"#ffffff",primaryTextColor:"#eeeeee",secondaryTextColor:"#aaaaaa",
          iconColor:"#aaaaaa",accentColor:"#333338"}
        };
        </script>
        <script>
        let ready = false;
        function reportFailure() {
          if (!ready) window.webkit.messageHandlers.communityStatus.postMessage("unavailable");
        }
        window.addEventListener("message", function(e) {
          if (e.origin !== "https://theanimecommunity.com" ||
              e.source !== document.getElementById("anime-community-comment-section-iframe")?.contentWindow) return;
          if (e.data?.type === "anime-community:resize" && Number(e.data.height) > 0) {
            ready = true; document.getElementById("status").style.display = "none";
          }
        });
        setTimeout(reportFailure, 15000);
        </script>
        <script id="anime-community-script" src="https://theanimecommunity.com/embed.js"
          onerror="reportFailure()"></script>
        </body></html>
        """
        view.loadHTMLString(html, baseURL: nil)
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {}
    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "communityStatus")
        view.stopLoading()
    }
    final class Coordinator: NSObject, WKUIDelegate, WKNavigationDelegate, NSWindowDelegate, WKScriptMessageHandler {
        let onFailure: (String) -> Void
        init(onFailure: @escaping (String) -> Void) { self.onFailure = onFailure }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "communityStatus", message.frameInfo.isMainFrame,
                  message.body as? String == "unavailable" else { return }
            DispatchQueue.main.async {
                self.onFailure("The Anime Community widget did not respond. Showing AniList discussions instead.")
            }
        }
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
