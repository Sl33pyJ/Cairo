import XCTest
@testable import AniFlow
final class CoreTests: XCTestCase {
    func testDockLayoutDefaultsAndPersists() async {
        await MainActor.run {
            let name = "CairoTests.dock.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: name)!
            defer { defaults.removePersistentDomain(forName: name) }
            let look = Appearance(defaults: defaults)
            XCTAssertEqual(look.dockLayout, .bottom)
            for layout in DockLayout.allCases {
                look.dockLayout = layout
                XCTAssertEqual(Appearance(defaults: defaults).dockLayout, layout)
            }
            defaults.set("Unknown layout", forKey: "appearance.dockLayout")
            XCTAssertEqual(Appearance(defaults: defaults).dockLayout, .bottom)
        }
    }

    func testThemeMaterialPreferencesAreRestored() async {
        await MainActor.run {
            let name = "CairoTests.materials.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: name)!
            defer { defaults.removePersistentDomain(forName: name) }
            let look = Appearance(defaults: defaults)
            look.opacity = 0.23
            look.panelTint = 0.31
            look.transparency = 0.23
            look.cardSurfaces = false
            look.glass = false
            look.theme = .ember
            XCTAssertFalse(look.clearWindow)
            look.opacity = 0.75
            look.theme = .cinema
            XCTAssertEqual(look.opacity, 0.77, accuracy: 0.001)
            XCTAssertEqual(look.panelTint, 0.31, accuracy: 0.001)
            XCTAssertEqual(look.transparency, 0.23, accuracy: 0.001)
            XCTAssertFalse(look.cardSurfaces)
            XCTAssertFalse(look.glass)
        }
    }
    func testTransparencyIsContinuous() async {
        await MainActor.run {
            let name = "CairoTests.transparency.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: name)!
            defer { defaults.removePersistentDomain(forName: name) }
            let look = Appearance(defaults: defaults)
            for value in [0.0, 0.05, 0.20, 0.23, 0.28] {
                look.transparency = value
                XCTAssertEqual(look.opacity, 1 - value, accuracy: 0.0001)
                XCTAssertEqual(look.transparency, value, accuracy: 0.0001)
                XCTAssertFalse(look.clearWindow)
            }
            look.transparencyPosition = 1
            XCTAssertEqual(look.transparency, 0, accuracy: 0.0001)
            look.transparencyPosition = 100
            XCTAssertEqual(look.transparency, 0.50, accuracy: 0.0001)
            look.transparency = 1
            XCTAssertEqual(look.transparency, 0.50, accuracy: 0.0001)
        }
    }
    func testReleaseVersionComparison() throws {
        XCTAssertNil(ReleaseVersion(""))
        XCTAssertNil(ReleaseVersion("invalid"))
        XCTAssertEqual(ReleaseVersion("v0.3.2"), ReleaseVersion("0.3.2"))
        XCTAssertLessThan(try XCTUnwrap(ReleaseVersion("v0.3.9")), try XCTUnwrap(ReleaseVersion("v0.10.0")))
        XCTAssertEqual(ReleaseVersion("1.2"), ReleaseVersion("1.2.0"))
    }
    func testPaletteIdentifiersAreUnique() {
        XCTAssertEqual(PaletteEntry.all.count, 187)
        XCTAssertEqual(Set(PaletteEntry.all.map { $0.id }).count, PaletteEntry.all.count)
        XCTAssertEqual(PaletteEntry.byID.count, PaletteEntry.all.count)
    }
    func testDiscoverySynopsisStripsMarkupAndDecodesEntities() {
        XCTAssertEqual(DiscoveryAnime.plainText("  A &amp; B<br>Next &quot;episode&quot;  "), "A & B\nNext \"episode\"")
    }
    func testDiscoveryAllowsMissingOptionalMetadata() throws {
        let json = #"{"id":42,"title":{"romaji":"Example"},"coverImage":{"large":null}}"#
        let item = try JSONDecoder().decode(DiscoveryAnime.self, from: Data(json.utf8))
        XCTAssertEqual(item.name, "Example")
        XCTAssertEqual(item.synopsis, "")
        XCTAssertNil(item.nextAiringEpisode)
    }
    func testExactEpisodeAndVersion() {
        XCTAssertTrue(EpisodeMatcher.matches("[SubsPlease] Example - 03 (1080p) [ABCD].mkv", episode: 3, group: "SubsPlease", quality: "1080p"))
        XCTAssertTrue(EpisodeMatcher.matches("[SubsPlease] Example - 03v2 [1080p]", episode: 3, group: "SubsPlease", quality: "1080p"))
        XCTAssertFalse(EpisodeMatcher.matches("[Other] Example - 03 [1080p]", episode: 3, group: "SubsPlease", quality: "1080p"))
        XCTAssertFalse(EpisodeMatcher.matches("Example - 13 [1080p]", episode: 3, group: "", quality: "1080p"))
        XCTAssertFalse(EpisodeMatcher.matches("Example - 03 [720p]", episode: 3, group: "", quality: "1080p"))
    }
    func testRejectsBatchesAndAmbiguousTitles() {
        for title in ["Example - 01-12 [1080p]", "Example 03 [1080p]", "Example - 03 [1080p] Batch", "Example - 03.5 [1080p]"] {
            XCTAssertFalse(EpisodeMatcher.matches(title, episode: 3, group: "", quality: "1080p"), title)
        }
        XCTAssertTrue(EpisodeMatcher.matches("Example S02E03 1080p", episode: 3, group: "", quality: "1080p"))
    }
    func testFolderCannotTraverse() {
        XCTAssertEqual(EpisodeMatcher.folder(".."), "Anime")
        XCTAssertFalse(EpisodeMatcher.folder("../../Example/Name").contains("/"))
    }
    func testFormEncoding() {
        let encoded = String(data: formBody(["password": "a+b &c=é"]), encoding: .utf8)!
        XCTAssertTrue(encoded.contains("%2B")); XCTAssertTrue(encoded.contains("%26")); XCTAssertTrue(encoded.contains("%3D"))
    }
    func testRSSOnlyAcceptsValidHashes() throws {
        let hash = String(repeating: "a", count: 40)
        let xml = """
        <rss xmlns:nyaa="https://nyaa.si/xmlns/nyaa"><channel><item><title><![CDATA[Example - 03 [1080p]]]></title><nyaa:infoHash>\(hash)</nyaa:infoHash><nyaa:seeders>42</nyaa:seeders></item><item><title>Invalid</title><nyaa:infoHash>no</nyaa:infoHash></item></channel></rss>
        """
        let releases = try FeedParser().parse(Data(xml.utf8))
        XCTAssertEqual(releases.count, 1); XCTAssertEqual(releases.first?.seeders, 42); XCTAssertEqual(releases.first?.hash, hash)
    }
    func testLibraryRoundTrip() throws {
        var library = Library(); library.series = [Series(title: "Example", query: "Example", nextEpisode: 3)]
        let decoded = try JSONDecoder().decode(Library.self, from: JSONEncoder().encode(library))
        XCTAssertEqual(decoded.series, library.series)
    }

    func testRSSIncludesLeechersAndHumanReadableSize() throws {
        let xml = """
        <rss xmlns:nyaa="https://nyaa.si/xmlns/nyaa"><channel><item><title>Example - 03 [1080p]</title><nyaa:infoHash>aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa</nyaa:infoHash><nyaa:seeders>42</nyaa:seeders><nyaa:leechers> 7 </nyaa:leechers><nyaa:size> 1.4 GiB </nyaa:size></item></channel></rss>
        """
        let release = try XCTUnwrap(FeedParser().parse(Data(xml.utf8)).first)
        XCTAssertEqual(release.leechers, 7)
        XCTAssertEqual(release.size, "1.4 GiB")
    }
    func testRSSDoesNotInventMissingReleaseStats() throws {
        let xml = """
        <rss xmlns:nyaa="https://nyaa.si/xmlns/nyaa"><channel><item><title>Example - 03 [1080p]</title><nyaa:infoHash>aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa</nyaa:infoHash><nyaa:seeders>42</nyaa:seeders></item></channel></rss>
        """
        let release = try XCTUnwrap(FeedParser().parse(Data(xml.utf8)).first)
        XCTAssertNil(release.leechers)
        XCTAssertNil(release.size)
    }
    func testReusedFeedParserDoesNotAccumulateOldSearchResults() throws {
        let parser = FeedParser()
        let xml = """
        <rss xmlns:nyaa="https://nyaa.si/xmlns/nyaa"><channel><item><title>Example - 03</title><nyaa:infoHash>aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa</nyaa:infoHash></item></channel></rss>
        """
        XCTAssertEqual(try parser.parse(Data(xml.utf8)).count, 1)
        XCTAssertEqual(try parser.parse(Data("<rss><channel/></rss>".utf8)).count, 0)
    }
    func testConnectionRefusedNamesQbitAndGivesSetupAction() {
        let message = ConnectionDiagnostics.message(for: URLError(.cannotConnectToHost), url: URL(string: "http://localhost:8080/api/v2/auth/login")!)
        XCTAssertTrue(message.contains("qBittorrent"))
        XCTAssertTrue(message.contains("localhost:8080"))
        XCTAssertTrue(message.contains("Web UI"))
    }
    func testFeedTimeoutDoesNotBlameQbit() {
        let message = ConnectionDiagnostics.message(for: URLError(.timedOut), url: URL(string: "https://nyaa.si/?page=rss")!)
        XCTAssertTrue(message.contains("Catalog service"))
        XCTAssertFalse(message.contains("qBittorrent"))
    }

    func testManualHandoffStaysUnwatchedAndDoesNotAdvanceBeforeConfirmation() {
        let series = Series(title: "Example", query: "Example", nextEpisode: 12, watched: 11)
        var library = Library(series: [series])
        let release = Release(title: "Example - 12", link: "magnet:?xt=urn:btih:example", hash: "example", seeders: 1)
        XCTAssertTrue(library.recordManualHandoff(release, seriesID: series.id, episode: 12))
        XCTAssertEqual(library.series[0].downloads.count, 1)
        XCTAssertEqual(library.series[0].downloads.first?.manualHandoff, true)
        XCTAssertEqual(library.series[0].downloads.first?.watched, false)
        XCTAssertEqual(library.series[0].watched, 11)
        XCTAssertEqual(library.series[0].nextEpisode, 12)
        XCTAssertFalse(library.recordManualHandoff(release, seriesID: series.id, episode: 12))
    }
    func testExplicitWatchedConfirmationAdvancesManualEpisode() {
        var series = Series(title: "Example", query: "Example", nextEpisode: 12, watched: 11)
        series.downloads = [Episode(number: 12, title: "Example - 12", hash: "example", manualHandoff: true)]
        var library = Library(series: [series])
        XCTAssertTrue(library.confirmWatched(seriesID: series.id, episode: 12))
        XCTAssertEqual(library.series[0].watched, 12)
        XCTAssertEqual(library.series[0].nextEpisode, 13)
        XCTAssertEqual(library.series[0].downloads[0].watched, true)
        XCTAssertEqual(library.series[0].downloads[0].manualHandoff, false)
    }
    func testQbitConfirmationAdvancesQueueWithoutMarkingWatched() {
        var series = Series(title: "Example", query: "Example", nextEpisode: 12, watched: 11)
        series.downloads = [Episode(number: 12, title: "Example - 12", hash: "abcdef", manualHandoff: true)]
        var library = Library(series: [series])
        XCTAssertFalse(library.confirmQueuedManualDownloads(hashes: ["other"]))
        XCTAssertEqual(library.series[0].nextEpisode, 12)
        XCTAssertTrue(library.confirmQueuedManualDownloads(hashes: ["ABCDEF"]))
        XCTAssertEqual(library.series[0].nextEpisode, 13)
        XCTAssertEqual(library.series[0].watched, 11)
        XCTAssertFalse(library.series[0].downloads[0].watched)
    }

    func testManagedQueueAdoptsPendingHandoffWithoutDuplicatingEpisode() {
        var series = Series(title: "Example", query: "Example", nextEpisode: 12, watched: 11)
        series.downloads = [Episode(number: 12, title: "Example - 12", hash: "abcdef", manualHandoff: true)]
        var library = Library(series: [series])
        let release = Release(title: "Example - 12", link: "magnet:?xt=urn:btih:abcdef", hash: "abcdef", seeders: 1)
        XCTAssertTrue(library.confirmAcceptedDownload(release, seriesID: series.id, episode: 12))
        XCTAssertEqual(library.series[0].downloads.count, 1)
        XCTAssertEqual(library.series[0].downloads[0].manualHandoff, false)
        XCTAssertEqual(library.series[0].nextEpisode, 13)
        XCTAssertEqual(library.series[0].watched, 11)
        XCTAssertFalse(library.series[0].downloads[0].watched)
    }
    func testMediaLayoutUsesSeasonAndActualFileQuality() {
        let series = Series(title: "Example", query: "Example")
        let layout = MediaLayout.forSeries(series, root: URL(fileURLWithPath: "/Anime"))
        XCTAssertEqual(layout.folder.path, "/Anime/Example/Season 01")
        XCTAssertEqual(layout.filename(episode: 3, original: "[Group] Example - 03 [720p].mkv"), "Example - S01E03 [720p].mkv")
        XCTAssertEqual(layout.filename(episode: 3, original: "Example - 03.mkv"), "Example - S01E03.mkv")
        var second = Series(title: "Example Season 2", query: "Example")
        second.localFolder = "/Anime/Example Season 2"
        XCTAssertEqual(MediaLayout.forSeries(second, root: URL(fileURLWithPath: "/Anime")).season, 2)
    }
    func testOrganizerPlansThenMovesWithoutChangingFileContentsOrWatchedProgress() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        let root = temp.appendingPathComponent("Anime")
        let old = root.appendingPathComponent("Example Release")
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        let source = old.appendingPathComponent("[Group] Example - 03 [1080p].mkv")
        let bytes = Data("Original test fixture, no media content".utf8)
        try bytes.write(to: source)
        var series = Series(title: "Example", query: "Example", nextEpisode: 4, watched: 3)
        series.localFolder = old.path
        series.downloads = [Episode(number: 3, title: source.lastPathComponent, hash: "local:"+source.path, watched: true, localPath: source.path)]
        let library = Library(series: [series], preferences: Preferences(destination: root.path))
        let file = temp.appendingPathComponent("library.json")
        try JSONEncoder().encode(library).write(to: file)
        let plan = try LibraryOrganizer.plan(library: library, protectedPaths: [])
        XCTAssertEqual(plan.moves.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path), "Planning must not move files")
        let updated = try LibraryOrganizer.apply(plan, library: library, libraryFile: file, backupRoot: temp.appendingPathComponent("backups"))
        let expected = root.appendingPathComponent("Example/Season 01/Example - S01E03 [1080p].mkv")
        XCTAssertTrue(FileManager.default.fileExists(atPath: expected.path))
        if FileManager.default.fileExists(atPath: expected.path) { XCTAssertEqual(try Data(contentsOf: expected), bytes) }
        XCTAssertEqual(updated.series[0].downloads[0].localPath, expected.path)
        XCTAssertEqual(updated.series[0].watched, 3)
        XCTAssertEqual(updated.series[0].nextEpisode, 4)
    }
    func testOrganizerNeverMovesFilesManagedByQbit() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let source = temp.appendingPathComponent("Example - 03.mkv")
        try Data("fixture".utf8).write(to: source)
        var series = Series(title: "Example", query: "Example")
        series.localFolder = temp.path
        series.downloads = [Episode(number: 3, title: source.lastPathComponent, hash: "local:"+source.path, watched: true, localPath: source.path)]
        let library = Library(series: [series], preferences: Preferences(destination: temp.path))
        let plan = try LibraryOrganizer.plan(library: library, protectedPaths: [source.path])
        XCTAssertTrue(plan.moves.isEmpty)
        XCTAssertFalse(plan.skipped.isEmpty)
    }

    func testManagedQueueCanReplaceAnUnconfirmedReleaseChoice() {
        var series = Series(title: "Example", query: "Example", nextEpisode: 12, watched: 11)
        series.downloads = [Episode(number: 12, title: "Earlier choice", hash: "old", manualHandoff: true)]
        var library = Library(series: [series])
        let release = Release(title: "New choice", link: "magnet:?xt=urn:btih:new", hash: "new", seeders: 1)
        XCTAssertTrue(library.confirmAcceptedDownload(release, seriesID: series.id, episode: 12))
        XCTAssertEqual(library.series[0].downloads[0].hash, "new")
        XCTAssertEqual(library.series[0].downloads.count, 1)
    }

    func testMissingTransferCanBeRequeuedWithoutDuplicatingEpisodeOrTouchingLocalFile() {
        var series = Series(title: "Example", query: "Example", nextEpisode: 12, watched: 11)
        series.downloads = [Episode(number: 12, title: "Missing transfer", hash: "old")]
        var library = Library(series: [series])
        let release = Release(title: "Replacement", link: "magnet:?xt=urn:btih:new", hash: "new", seeders: 1)
        XCTAssertTrue(library.replaceMissingDownload(release, seriesID: series.id, episode: 12))
        XCTAssertEqual(library.series[0].downloads.map(\.hash), ["new"])
        XCTAssertEqual(library.series[0].nextEpisode, 13)
        XCTAssertEqual(library.series[0].watched, 11)
        library.series[0].downloads[0].localPath = "/some/video.mkv"
        XCTAssertFalse(library.replaceMissingDownload(release, seriesID: series.id, episode: 12))
    }

    func testOrganizerRefusesToOverwriteAnExistingEpisode() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        let source = temp.appendingPathComponent("Old/Example - 03.mkv")
        let destination = temp.appendingPathComponent("Example/Season 01/Example - S01E03.mkv")
        try FileManager.default.createDirectory(at: source.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("source".utf8).write(to: source)
        try Data("destination".utf8).write(to: destination)
        var series = Series(title: "Example", query: "Example")
        series.localFolder = source.deletingLastPathComponent().path
        series.downloads = [Episode(number: 3, title: "Example", hash: "local:"+source.path, watched: true, localPath: source.path)]
        let library = Library(series: [series], preferences: Preferences(destination: temp.path))
        XCTAssertThrowsError(try LibraryOrganizer.plan(library: library, protectedPaths: []))
        XCTAssertEqual(try Data(contentsOf: source), Data("source".utf8))
        XCTAssertEqual(try Data(contentsOf: destination), Data("destination".utf8))
    }
    func testPlayableFileResolvesOnlyOneNonSampleVideo() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let video = folder.appendingPathComponent("episode.mkv")
        try Data().write(to: video)
        try Data().write(to: folder.appendingPathComponent("sample.mp4"))
        XCTAssertEqual(MediaLayout.playableFile(at: folder)?.resolvingSymlinksInPath(), video.resolvingSymlinksInPath())
        XCTAssertEqual(MediaLayout.playableFile(at: video), video)
        try Data().write(to: folder.appendingPathComponent("another.mp4"))
        XCTAssertNil(MediaLayout.playableFile(at: folder))
    }

    func testTrailerURLRequiresKnownProviderAndSafeID() throws {
        let decoder = JSONDecoder()
        func page(_ id: String, _ site: String) throws -> AnimePageExtras {
            let data = try JSONSerialization.data(withJSONObject: ["id": 1, "trailer": ["id": id, "site": site]])
            return try decoder.decode(AnimePageExtras.self, from: data)
        }
        XCTAssertEqual(try page("abc-123", "youtube").trailerURL?.host, "www.youtube.com")
        XCTAssertNil(try page("https://example.com", "youtube").trailerURL)
        XCTAssertNil(try page("abc", "unknown").trailerURL)
    }

}
