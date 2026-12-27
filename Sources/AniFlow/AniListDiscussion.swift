import SwiftUI

private struct ForumThread: Decodable, Identifiable {
    let id: Int
    let title: String
    let replyCount: Int?
    let siteUrl: String?
}
private struct ForumComment: Decodable, Identifiable {
    struct Author: Decodable {
        struct Avatar: Decodable { let medium: String? }
        let name: String
        let avatar: Avatar?
    }
    let id: Int
    let comment: String?
    let createdAt: Int?
    let likeCount: Int?
    let user: Author?
}
private struct ForumPage<Item: Decodable>: Decodable {
    struct Pagination: Decodable { let hasNextPage: Bool }
    let pageInfo: Pagination
    let threads: [ForumThread]?
    let threadComments: [ForumComment]?
}
private struct ForumResponse<Item: Decodable>: Decodable {
    struct Payload: Decodable { let Page: ForumPage<Item> }
    struct GraphError: Decodable { let message: String }
    let data: Payload?
    let errors: [GraphError]?
}

extension API {
    fileprivate func forumPage<Item: Decodable>(query: String, variables: [String: Int]) async throws -> ForumPage<Item> {
        var request = URLRequest(url: URL(string: "https://graphql.anilist.co")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AppError.message("AniList is unavailable. Try again later.")
        }
        let result = try JSONDecoder().decode(ForumResponse<Item>.self, from: data)
        guard let page = result.data?.Page else { throw AppError.message(result.errors?.first?.message ?? "AniList returned no discussion data.") }
        return page
    }
}

struct AniListDiscussion: View {
    @EnvironmentObject var store: Store
    let anilistID: Int
    let episode: Int?
    @State private var threads: [ForumThread] = []
    @State private var selected: Int?
    @State private var comments: [ForumComment] = []
    @State private var page = 1
    @State private var hasMore = false
    @State private var loading = true
    @State private var loadingComments = false
    @State private var failure: String?
    @State private var retry = UUID()
    private func matches(_ title: String, episode: Int) -> Bool {
        let pattern = #"(?i)\b(?:episode|ep\.?)\s*0*\#(episode)\b"#
        return title.range(of: pattern, options: .regularExpression) != nil
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("AniList forum", systemImage: "bubble.left.and.bubble.right").font(.headline)
                Spacer()
                if let thread = threads.first(where: { $0.id == selected }), let url = thread.siteUrl.flatMap(URL.init(string:)) {
                    Link("Open discussion", destination: url).font(.caption)
                }
            }
            if loading { ProgressView("Loading discussions…").controlSize(.small) }
            else if let failure {
                Text(failure).foregroundStyle(.secondary)
                Button("Try again") { retry = UUID() }
            } else if threads.isEmpty {
                Text(episode == nil ? "No linked forum discussions found." : "No matching episode thread found in the recent linked discussions.")
                    .foregroundStyle(.secondary).font(.callout)
            } else {
                Picker("Discussion thread", selection: $selected) {
                    ForEach(threads) { thread in Text(thread.title).tag(Optional(thread.id)) }
                }.pickerStyle(.menu)
                if loadingComments && comments.isEmpty { ProgressView().controlSize(.small) }
                else if comments.isEmpty { Text("No replies yet.").foregroundStyle(.secondary) }
                ForEach(comments) { comment in
                    HStack(alignment: .top, spacing: 12) {
                        AsyncImage(url: comment.user?.avatar?.medium.flatMap(URL.init(string:))) { image in
                            image.resizable().scaledToFill()
                        } placeholder: { Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.secondary) }
                            .frame(width: 34, height: 34).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(comment.user?.name ?? "Unknown user").font(.callout.bold())
                                if let date = comment.createdAt { Text(Date(timeIntervalSince1970: Double(date)), style: .relative).font(.caption).foregroundStyle(.secondary) }
                            }
                            if let body = comment.comment {
                                if body.contains("~!") || body.lowercased().contains("[spoiler") {
                                    DisclosureGroup("Possible spoilers") { Text(verbatim: body).textSelection(.enabled) }
                                } else { Text(verbatim: body).textSelection(.enabled) }
                            }
                            if let likes = comment.likeCount { Label("\(likes)", systemImage: "hand.thumbsup").font(.caption).foregroundStyle(.secondary) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.padding(12).background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
                }
                if hasMore { Button("Load more replies") { Task { await loadComments(reset: false) } }.disabled(loadingComments) }
            }
        }.task(id: retry) { await loadThreads() }
            .task(id: selected) { if selected != nil { await loadComments(reset: true) } }
    }
    private func loadThreads() async {
        loading = true; failure = nil; threads = []; selected = nil; comments = []
        defer { loading = false }
        let query = "query ($id:Int!,$page:Int!) { Page(page:$page,perPage:50) { pageInfo { hasNextPage } threads(mediaCategoryId:$id,sort:REPLIED_AT_DESC) { id title replyCount siteUrl } } }"
        do {
            var found: [ForumThread] = []
            for index in 1...5 {
                let result: ForumPage<ForumThread> = try await store.api.forumPage(query: query, variables: ["id": anilistID, "page": index])
                let pageThreads = result.threads ?? []
                if let episode { found += pageThreads.filter { matches($0.title, episode: episode) } }
                else { found += pageThreads.filter { $0.title.range(of: #"(?i)\b(?:episode|ep\.?)\s*\d+"#, options: .regularExpression) == nil } }
                if episode == nil || !found.isEmpty || !result.pageInfo.hasNextPage { break }
            }
            guard !Task.isCancelled else { return }
            threads = found; selected = found.first?.id
        } catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }
    private func loadComments(reset: Bool) async {
        guard let thread = selected else { return }
        if reset { comments = []; page = 1; hasMore = false }
        loadingComments = true
        defer { loadingComments = false }
        let query = "query ($id:Int!,$page:Int!) { Page(page:$page,perPage:25) { pageInfo { hasNextPage } threadComments(threadId:$id) { id comment(asHtml:false) createdAt likeCount user { name avatar { medium } } } } }"
        do {
            let result: ForumPage<ForumComment> = try await store.api.forumPage(query: query, variables: ["id": thread, "page": page])
            guard selected == thread, !Task.isCancelled else { return }
            comments += result.threadComments ?? []; hasMore = result.pageInfo.hasNextPage; page += 1
        } catch { if selected == thread && !Task.isCancelled { failure = error.localizedDescription } }
    }
}
