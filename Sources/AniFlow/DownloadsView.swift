import SwiftUI
import AppKit

private enum TransferFilter: String, CaseIterable {
    case all = "All", active = "Downloading", complete = "Completed", attention = "Needs attention"
}

private extension Torrent {
    var needsAttention: Bool {
        ["metaDL", "forcedMetaDL", "stalledDL", "pausedDL", "stoppedDL", "error", "missingFiles"].contains(state) && progress < 1
    }
    var transferLabel: String {
        if progress >= 1 { return state.contains("up") || state.contains("Up") ? "Seeding" : "Completed" }
        switch state {
        case "metaDL", "forcedMetaDL": return "Waiting for metadata"
        case "stalledDL": return "Stalled"
        case "pausedDL", "stoppedDL": return "Paused"
        case "queuedDL": return "Queued"
        case "error", "missingFiles": return "Error"
        case "checkingDL", "checkingResumeData": return "Checking files"
        default: return "Downloading"
        }
    }
}

struct DownloadsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    @State private var filter = TransferFilter.all
    @State private var refreshing = false
    private var accent: Color { look.style.accent }
    private var visible: [Torrent] {
        store.torrents.filter { torrent in
            switch filter {
            case .all: return true
            case .active: return torrent.progress < 1 && !torrent.needsAttention && torrent.state != "queuedDL"
            case .complete: return torrent.progress >= 1
            case .attention: return torrent.needsAttention || torrent.state == "queuedDL"
            }
        }
    }
    private func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        await store.refreshTorrents(silent: true)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 14) {
                    metric("TRANSFERS", value: String(store.torrents.count), icon: "arrow.down.circle")
                    metric("DOWNLOADING", value: String(store.torrents.filter { $0.progress < 1 && !$0.needsAttention && $0.state != "queuedDL" }.count), icon: "arrow.down")
                    metric("DOWNLOAD SPEED", value: rate(store.torrents.reduce(0) { $0 + $1.dlspeed }), icon: "speedometer")
                }
                HStack {
                    Picker("Filter transfers", selection: $filter) {
                        ForEach(TransferFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden()
                    Button { Task { await refresh() } } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                        .buttonStyle(GlowButtonStyle(compact: true)).disabled(refreshing)
                }
                if let error = store.transferError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange).padding(16).frame(maxWidth: .infinity, alignment: .leading).librarySurface()
                }
                if visible.isEmpty {
                    Text(store.torrents.isEmpty ? "No transfers in qBittorrent." : "No transfers in this view.")
                        .foregroundStyle(.secondary).padding(20).frame(maxWidth: .infinity, alignment: .leading).librarySurface()
                }
                ForEach(visible) { torrent in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top) {
                            Text(torrent.name).font(.system(size: 14, weight: .semibold)).textSelection(.enabled)
                            Spacer(minLength: 10)
                            Text(torrent.transferLabel).font(.caption.weight(.semibold))
                                .foregroundStyle(torrent.needsAttention ? .orange : accent)
                                .padding(7).background(.white.opacity(0.06), in: Capsule())
                        }
                        ProgressView(value: min(1, max(0, torrent.progress))).tint(accent)
                        HStack {
                            Text("\(Int(torrent.progress * 100))%")
                            Text("↓ \(rate(torrent.dlspeed))")
                            if let speed = torrent.upspeed { Text("↑ \(rate(speed))") }
                            if let seeds = torrent.num_seeds { Text("\(seeds) seeds") }
                            if let peers = torrent.num_leechs { Text("\(peers) peers") }
                            if let size = torrent.total_size, size > 0 { Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) }
                            Spacer(minLength: 0)
                            if let path = torrent.save_path {
                                Button("Open folder", systemImage: "folder") {
                                    NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true))
                                }.buttonStyle(GlowButtonStyle(compact: true))
                            }
                        }.font(.caption).foregroundStyle(.secondary)
                    }.padding(18).frame(maxWidth: .infinity, alignment: .leading).librarySurface(radius: 16)
                }
                Text("Updates every 5 seconds while this page is open.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 30).padding(.bottom, 30)
        }.task {
            while !Task.isCancelled {
                await refresh()
                do { try await Task.sleep(nanoseconds: 5_000_000_000) } catch { break }
            }
        }
    }
    private func rate(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) + "/s"
    }
    private func metric(_ title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(title, systemImage: icon).font(.system(size: 10, weight: .bold)).foregroundStyle(accent)
            Text(value).font(.system(size: 23, weight: .semibold, design: .rounded)).monospacedDigit()
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).librarySurface(radius: 16)
    }
}
