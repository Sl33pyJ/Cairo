import SwiftUI
import AppKit

private enum TransferFilter: String, CaseIterable {
    case all = "All", active = "Downloading", seeding = "Seeding", complete = "Completed", attention = "Needs attention"
}

private extension Torrent {
    var needsAttention: Bool {
        ["metaDL", "forcedMetaDL", "stalledDL", "pausedDL", "stoppedDL", "error", "missingFiles"].contains(state) && progress < 1
    }
    var seeding: Bool { ["uploading", "stalledUP", "forcedUP"].contains(state) }
    var transferLabel: String {
        if ["pausedUP", "stoppedUP", "pausedDL", "stoppedDL"].contains(state) { return "Stopped" }
        if state == "queuedUP" { return "Queued to seed" }
        if state == "checkingUP" { return "Checking files" }
        if progress >= 1 { return seeding ? "Seeding" : "Completed" }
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
    @State private var selection: Set<String> = []
    private var selected: [Torrent] { visible.filter { selection.contains($0.hash) } }
    private var accent: Color { look.style.accent }
    private var visible: [Torrent] {
        store.torrents.filter { torrent in
            switch filter {
            case .all: return true
            case .active: return torrent.progress < 1 && !torrent.needsAttention && torrent.state != "queuedDL"
            case .seeding: return torrent.seeding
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
                    metric("SEEDING", value: String(store.torrents.filter(\.seeding).count), icon: "arrow.up.circle")
                    metric("DOWNLOAD SPEED", value: rate(store.torrents.reduce(0) { $0 + $1.dlspeed }), icon: "speedometer")
                }
                HStack {
                    Picker("Filter transfers", selection: $filter) {
                        ForEach(TransferFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden()
                    Button { Task { await refresh() } } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                        .buttonStyle(GlowButtonStyle(compact: true)).disabled(refreshing)
                }
                transferActions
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
                            Button {
                                if selection.contains(torrent.hash) { selection.remove(torrent.hash) }
                                else { selection.insert(torrent.hash) }
                            } label: {
                                Image(systemName: selection.contains(torrent.hash) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(accent).font(.title3)
                            }.buttonStyle(.plain).accessibilityLabel("Select " + torrent.name)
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
                            if store.removeWhenComplete.contains(torrent.hash) {
                                Label("Remove on completion", systemImage: "clock")
                                    .foregroundStyle(accent)
                            }
                            TransferControls(items: [torrent])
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
        }
        .onChange(of: filter) { _, _ in selection.removeAll() }
        .onChange(of: visible.map(\.hash)) { _, hashes in selection.formIntersection(hashes) }
        .task {
            while !Task.isCancelled {
                await refresh()
                do { try await Task.sleep(nanoseconds: 5_000_000_000) } catch { break }
            }
        }
    }
    private var transferActions: some View {
        HStack(spacing: 10) {
            Button("Select all") { selection = Set(visible.map(\.hash)) }.disabled(visible.isEmpty)
            Button("Clear") { selection.removeAll() }.disabled(selection.isEmpty)
            Text("\(selected.count) selected").font(.caption).foregroundStyle(.secondary)
            Spacer()
            if selected.count > 1 {
                TransferControls(items: selected)
            }
        }
        .buttonStyle(GlowButtonStyle(compact: true))
        .disabled(store.modifyingTransfers)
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


struct TransferControls: View {
    @EnvironmentObject private var store: Store
    @State private var pendingRemoval: [Torrent] = []
    @State private var showingOptions = false
    @State private var confirmingDeletion = false
    let items: [Torrent]

    var body: some View {
        HStack(spacing: 4) {
            actionIcon("Stop", symbol: "stop.fill") { perform(.stop, items) }
            actionIcon("Resume", symbol: "play.fill") { perform(.start, items) }
            actionIcon("Remove", symbol: "trash") {
                pendingRemoval = items
                showingOptions = true
            }
        }
        .disabled(store.modifyingTransfers)
        .confirmationDialog("Remove transfers", isPresented: $showingOptions, titleVisibility: .visible) {
            Button("Remove and keep files") { perform(.remove, pendingRemoval) }
            if pendingRemoval.contains(where: { $0.progress < 1 }) {
                Button("Remove when complete, keep files") {
                    store.removeWhenComplete.formUnion(pendingRemoval.filter { $0.progress < 1 }.map(\.hash))
                }
            }
            if pendingRemoval.contains(where: { store.removeWhenComplete.contains($0.hash) }) {
                Button("Cancel automatic removal") { store.removeWhenComplete.subtract(pendingRemoval.map(\.hash)) }
            }
            Button("Remove and delete files…", role: .destructive) { confirmingDeletion = true }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Remove \(pendingRemoval.count) selected transfers from qBittorrent and stop seeding.")
        }
        .alert("Permanently delete downloaded files?", isPresented: $confirmingDeletion) {
            Button("Cancel", role: .cancel) {}
            Button("Delete files", role: .destructive) { perform(.deleteFiles, pendingRemoval) }
        } message: {
            Text("qBittorrent will delete the files for \(pendingRemoval.count) transfers. Linked library videos may become unavailable.")
        }
    }

    private func actionIcon(_ name: String, symbol: String, action: @escaping () -> Void) -> some View {
        let label = items.count == 1 ? name + " " + items[0].name : name + " selected transfers"
        return Button(action: action) {
            Image(systemName: symbol).frame(width: 16, height: 16)
        }
        .buttonStyle(QuietControlStyle()).help(name).accessibilityLabel(label)
    }

    private func perform(_ action: TransferAction, _ targets: [Torrent]) {
        guard !targets.isEmpty, !store.modifyingTransfers else { return }
        store.modifyingTransfers = true
        let hashes = targets.map(\.hash)
        Task {
            do {
                try await store.api.changeTransfers(action, hashes: hashes, prefs: store.library.preferences)
                if action == .remove || action == .deleteFiles {
                    store.removeWhenComplete.subtract(hashes)
                }
                store.modifyingTransfers = false
                await store.refreshTorrents(silent: true)
            } catch {
                store.modifyingTransfers = false
                store.transferError = error.localizedDescription
                store.error = error.localizedDescription
            }
        }
    }
}

enum TransferAction {
    case start, stop, remove, deleteFiles
}

extension API {
    func changeTransfers(_ action: TransferAction, hashes: [String], prefs: Preferences) async throws {
        guard !hashes.isEmpty, hashes.allSatisfy({ (40...64).contains($0.count) && $0.allSatisfy(\.isHexDigit) }) else {
            throw AppError.message("Select valid transfers first.")
        }
        try await login(prefs)
        var fields = ["hashes": hashes.joined(separator: "|")]
        let endpoint: String
        switch action {
        case .start, .stop:
            let version = try await request(qURL(prefs, "app/version"))
            let major = String(decoding: version, as: UTF8.self).drop(while: { !$0.isNumber }).prefix(while: \.isNumber)
            let modern = (Int(major) ?? 5) >= 5
            endpoint = action == .start ? (modern ? "start" : "resume") : (modern ? "stop" : "pause")
        case .remove, .deleteFiles:
            endpoint = "delete"
            fields["deleteFiles"] = action == .deleteFiles ? "true" : "false"
        }
        _ = try await request(qURL(prefs, "torrents/" + endpoint), method: "POST",
                              fields: fields, headers: ["Referer": prefs.qbitURL])
    }
}
