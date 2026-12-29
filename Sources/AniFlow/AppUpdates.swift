import SwiftUI
import AppKit
import ServiceManagement

struct ReleaseVersion: Comparable {
    let parts: [Int]
    init?(_ tag: String) {
        let clean = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
        guard let core = clean.split(separator: "-", maxSplits: 1).first else { return nil }
        let components = core.split(separator: ".")
        guard !components.isEmpty, components.count <= 4 else { return nil }
        let numbers = components.compactMap { Int($0) }
        guard numbers.count == components.count, numbers.allSatisfy({ $0 >= 0 }) else { return nil }
        parts = numbers + Array(repeating: 0, count: 4 - numbers.count)
    }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.parts.lexicographicallyPrecedes(rhs.parts) }
}

@MainActor final class AppUpdates: ObservableObject {
    static let shared = AppUpdates()
    static let repository = URL(string: "https://github.com/Sl33pyJ/Cairo")!
    struct Release: Decodable, Identifiable {
        let id: Int
        let tag_name: String
        let html_url: URL
        let prerelease: Bool
        let draft: Bool
    }
    @Published private(set) var checking = false
    @Published private(set) var message = "Updates have not been checked yet."
    @Published private(set) var available: Release?
    @Published private(set) var loginStatus = SMAppService.mainApp.status
    @AppStorage("updates.enabled") var enabled = true
    @AppStorage("updates.intervalHours") var intervalHours = 24
    @AppStorage("updates.previews") var previews = true
    private var timer: Task<Void, Never>?
    private var lastAttempt: Date?
    var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.3.11" }
    var privateBuild: Bool { Bundle.main.object(forInfoDictionaryKey: "CairoPrivate") as? Bool == true }
    func start() {
        guard timer == nil, !Store.isDesignDemo, !privateBuild else { return }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if self.enabled && (self.lastAttempt == nil || Date().timeIntervalSince(self.lastAttempt!) >= Double(self.intervalHours) * 3600) {
                    await self.check()
                }
                try? await Task.sleep(nanoseconds: 60 * 1_000_000_000)
            }
        }
    }
    func check() async {
        guard !privateBuild else { message = "Updates are disabled for this private build."; return }
        guard !checking else { return }
        checking = true; lastAttempt = Date()
        defer { checking = false }
        do {
            var request = URLRequest(url: URL(string: "https://api.github.com/repos/Sl33pyJ/Cairo/releases?per_page=30")!)
            request.timeoutInterval = 20
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let token = await Vault.getAsync("github-release-read")
            if !token.isEmpty { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else {
                if code == 404 || code == 401 || code == 403 {
                    throw AppError.message("GitHub returned HTTP \(code). Private releases require a read-only token with repository Contents access.")
                }
                throw AppError.message("GitHub returned HTTP \(code). Try again later.")
            }
            let releases = try JSONDecoder().decode([Release].self, from: data)
            let candidates = releases.filter { !$0.draft && (previews || !$0.prerelease) && ReleaseVersion($0.tag_name) != nil }
            let latest = candidates.max { (ReleaseVersion($0.tag_name) ?? ReleaseVersion("0")!) < (ReleaseVersion($1.tag_name) ?? ReleaseVersion("0")!) }
            if let latest, let remote = ReleaseVersion(latest.tag_name), let current = ReleaseVersion(version), remote > current {
                available = latest; message = "Cairo \(latest.tag_name) is available."
            } else {
                available = nil
                message = latest == nil ? "No matching releases found." : "Cairo is up to date."
            }
        } catch { message = error.localizedDescription }
        message += " Checked " + Date.now.formatted(date: .abbreviated, time: .shortened) + "."
    }
    func setLogin(_ enabled: Bool) throws {
        defer { loginStatus = SMAppService.mainApp.status }
        if enabled { try SMAppService.mainApp.register() }
        else { try SMAppService.mainApp.unregister() }
    }
}
