import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum YTError: LocalizedError {
    case refused(Int), unplayable(String), empty
    var errorDescription: String? {
        switch self {
        case .refused(let code): return "O YouTube recusou o pedido (\(code))."
        case .unplayable(let why): return why.isEmpty ? "Esta música não pode ser tocada." : why
        case .empty: return "O YouTube não respondeu."
        }
    }
}

/// YouTube Music, read the way its own site reads it, with no account.
final class YouTube: @unchecked Sendable {
    static let shared = YouTube()

    struct Stream { var url: URL; var agent: String; var bytes: Int; var seconds: Double; var way: Int; var live: Bool }

    private struct Client {
        var name: String, version: String, agent: String, extra: [String: String]
    }
    private static let web = Client(
        name: "WEB_REMIX", version: "1.20260114.03.00",
        agent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0", extra: [:])
    private static let vision = Client(
        name: "VISIONOS", version: "0.1",
        agent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
        extra: ["osName": "visionOS", "osVersion": "1.3.21O771", "deviceMake": "Apple", "deviceModel": "RealityDevice14,1"])
    private static let pad = Client(
        name: "IOS", version: "21.03.3",
        agent: "com.google.ios.youtube/21.03.3 (iPad7,6; U; CPU iPadOS 17_7_10 like Mac OS X; en-US)",
        extra: ["osName": "iPadOS", "osVersion": "17.7.10.21H450", "deviceMake": "Apple", "deviceModel": "iPad7,6"])

    private enum Visitor { case held, none, new }
    /// The ways to ask for a song's sound, in AAC, which iOS plays by itself.
    /// YouTube turns one down now and then and answers the next.
    private static let ways: [(client: Client, visitor: Visitor, hls: Bool)] = [
        (vision, .held, false), (pad, .none, false), (vision, .new, false), (vision, .held, true), (pad, .held, false),
    ]

    private let session: URLSession = {
        let setup = URLSessionConfiguration.default
        setup.timeoutIntervalForRequest = 20
        return URLSession(configuration: setup)
    }()
    private let lock = NSLock()
    private var visitor = UserDefaults.standard.string(forKey: "visitor")
    private var streams: [String: (Date, Stream)] = [:]

    private func locked<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }

    // MARK: asking

    private func ask(_ path: String, _ body: [String: Any], as client: Client = web, visitor mode: Visitor = .held) async throws -> J {
        var who: [String: Any] = ["clientName": client.name, "clientVersion": client.version, "hl": "pt", "gl": "BR"]
        client.extra.forEach { who[$0] = $1 }
        if client.name != "WEB_REMIX" { who["userAgent"] = client.agent }
        if mode != .none, let visitor = locked({ self.visitor }) { who["visitorData"] = visitor }
        var whole = body
        whole["context"] = ["client": who]
        var request = URLRequest(url: URL(string: "https://music.youtube.com/youtubei/v1/\(path)?prettyPrint=false")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.agent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        request.httpBody = try JSONSerialization.data(withJSONObject: whole)
        let (data, answer) = try await session.data(for: request)
        let status = (answer as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw YTError.refused(status) }
        let page = J(try JSONSerialization.jsonObject(with: data))
        if locked({ self.visitor }) == nil, let given = page.responseContext.visitorData.string {
            locked { self.visitor = given }
            UserDefaults.standard.set(given, forKey: "visitor")
        }
        return page
    }

    private func browse(_ id: String, params: String? = nil) async throws -> J {
        var body: [String: Any] = ["browseId": id]
        if let params { body["params"] = params }
        return try await ask("browse", body)
    }

    // MARK: pages

    func home(params: String? = nil, next: String? = nil) async throws -> Page {
        let page: J
        if let next { page = try await ask("browse", ["continuation": next]) } else { page = try await browse("FEmusic_home", params: params) }
        var out = Page()
        out.shelves = Self.shelves(page)
        out.next = Self.continuation(page)
        out.chips = page.find("chipCloudChipRenderer").compactMap {
            let title = $0["text"].text
            return title.isEmpty ? nil : Chip(title: title, params: $0.navigationEndpoint.browseEndpoint.params.string)
        }
        return out
    }

    func newest() async throws -> [Shelf] {
        async let releases = browse("FEmusic_new_releases")
        async let explore = browse("FEmusic_explore")
        let first = (try? await releases).map(Self.shelves) ?? []
        let second = (try? await explore).map(Self.shelves) ?? []
        let known = Set(first.map(\.title))
        let all = first + second.filter { !known.contains($0.title) }
        if all.isEmpty { throw YTError.empty }
        return all
    }

    func moods() async throws -> [Shelf] {
        let page = try await browse("FEmusic_moods_and_genres")
        return page.find("gridRenderer").compactMap { grid in
            let tiles = grid.items.list.compactMap { item -> Tile? in
                let button = item.musicNavigationButtonRenderer
                guard let id = button.clickCommand.browseEndpoint.browseId.string else { return nil }
                return Tile(kind: .mood, id: id, title: button.buttonText.text,
                            params: button.clickCommand.browseEndpoint.params.string)
            }
            return tiles.isEmpty ? nil : Shelf(title: grid.header.gridHeaderRenderer.title.text, tiles: tiles)
        }
    }

    func open(_ tile: Tile) async throws -> Page {
        switch tile.kind {
        case .singer: return try await singer(tile.id)
        case .mood:
            var page = Page(title: tile.title)
            page.shelves = Self.shelves(try await browse(tile.id, params: tile.params))
            return page
        case .album, .playlist: return try await list(tile)
        }
    }

    private func singer(_ id: String) async throws -> Page {
        let page = try await browse(id)
        let header = page.header.musicImmersiveHeaderRenderer.exists
            ? page.header.musicImmersiveHeaderRenderer : page.header.musicVisualHeaderRenderer
        var out = Page()
        out.title = header.title.text
        out.subtitle = header.monthlyListenerCount.text
        out.art = Self.art(header.first("thumbnails"), side: 1000)
        out.shelves = Self.shelves(page).map { shelf in
            var shelf = shelf
            // A singer's songs and records come without their name.
            shelf.tracks = shelf.tracks.map { track in
                var track = track
                if track.singers.isEmpty { track.singers = [Singer(name: out.title, id: id)] }
                return track
            }
            return shelf
        }
        return out
    }

    private func list(_ tile: Tile) async throws -> Page {
        let id = tile.kind == .playlist && !tile.id.hasPrefix("VL") ? "VL" + tile.id : tile.id
        let page = try await browse(id, params: tile.params)
        var out = Page()
        let header = page.first("musicResponsiveHeaderRenderer")
        out.title = header.title.text.isEmpty ? tile.title : header.title.text
        let by = header.straplineTextOne
        out.subtitle = [by.text, header.subtitle.text].filter { !$0.isEmpty }.joined(separator: " • ")
        out.art = Self.art(header.thumbnail.first("thumbnails"), side: 720) ?? tile.art
        let body = page.first("musicPlaylistShelfRenderer").exists
            ? page.first("musicPlaylistShelfRenderer") : page.first("musicShelfRenderer")
        out.tracks = Self.tracks(body)
        out.next = Self.continuation(body)
        if tile.kind == .album {
            let singers = Self.singers(by)
            out.tracks = out.tracks.map { track in
                var track = track
                if track.singers.isEmpty { track.singers = singers }
                track.art = track.art ?? out.art
                track.album = out.title
                track.albumID = tile.id
                return track
            }
        }
        if out.tracks.isEmpty { out.shelves = Self.shelves(page) }
        return out
    }

    /// The rest of a long list, a hundred at a time.
    func more(_ next: String) async throws -> Page {
        let page = try await ask("browse", ["continuation": next])
        var out = Page()
        out.tracks = Self.tracks(page)
        out.next = Self.continuation(page)
        return out
    }

    // MARK: search

    func songs(_ query: String) async throws -> [Track] {
        Self.tracks(try await ask("search", ["query": query, "params": "EgWKAQIIAWoKEAkQBRAKEAMQBA=="]))
    }

    func everything(_ query: String) async throws -> [Tile] {
        let page = try await ask("search", ["query": query])
        var tiles: [Tile] = []
        let card = page.first("musicCardShelfRenderer")
        if card.exists, let tile = Self.tile(title: card.title, subtitle: card.subtitle.text,
                                             end: card.title["runs"][0].navigationEndpoint, art: card.thumbnail) {
            tiles.append(tile)
        }
        tiles += page.find("musicResponsiveListItemRenderer").compactMap(Self.rowTile)
        var seen = Set<String>()
        return tiles.filter { seen.insert($0.id).inserted }
    }

    func suggestions(_ text: String) async throws -> [String] {
        try await ask("music/get_search_suggestions", ["input": text])
            .find("searchSuggestionRenderer").map { $0.suggestion.text }.filter { !$0.isEmpty }
    }

    // MARK: what follows a song

    func radio(_ id: String) async throws -> [Track] {
        let page = try await ask("next", ["videoId": id, "playlistId": "RDAMVM" + id, "isAudioOnly": true])
        var seen = Set<String>()
        return page.find("playlistPanelVideoRenderer").compactMap(Self.queued).filter { seen.insert($0.id).inserted }
    }

    func songs(of track: Track) async throws -> [Track] {
        if let id = track.singers.first(where: { $0.id != nil })?.id {
            let page = try await singer(id)
            if let top = page.shelves.first(where: { !$0.tracks.isEmpty && $0.tiles.isEmpty }) {
                if let more = top.more, let whole = try? await list(more), !whole.tracks.isEmpty { return whole.tracks }
                return top.tracks
            }
        }
        return track.mainSinger.isEmpty ? [] : try await songs(track.mainSinger)
    }

    func releases(of id: String) async throws -> (name: String, tiles: [Tile]) {
        let page = try await singer(id)
        var tiles = page.shelves.flatMap(\.tiles).filter { $0.kind == .album }
        if let more = page.shelves.first(where: { $0.tiles.first?.kind == .album })?.more,
           let whole = try? await browse(more.id, params: more.params) {
            tiles += whole.find("musicTwoRowItemRenderer").compactMap(Self.boxTile).filter { $0.kind == .album }
        }
        var seen = Set<String>()
        return (page.title, tiles.filter { seen.insert($0.id).inserted })
    }

    // MARK: the sound

    /// `after`: the way that was tried and did not play.
    func stream(_ id: String, after tried: Int = -1) async throws -> Stream {
        if tried < 0, let (until, held) = locked({ streams[id] }), until > Date() { return held }
        var why: Error = YTError.empty
        for (at, way) in Self.ways.enumerated() where at > tried {
            do {
                if way.visitor == .new {
                    locked { visitor = nil }
                    _ = try await browse("FEmusic_home")
                }
                let page = try await ask("player", ["videoId": id, "contentCheckOk": true, "racyCheckOk": true],
                                         as: way.client, visitor: way.visitor)
                guard page.playabilityStatus.status.string == "OK" else {
                    why = YTError.unplayable(page.playabilityStatus.reason.string ?? "")
                    continue
                }
                let sounds = page.streamingData.adaptiveFormats.list.filter {
                    ($0.mimeType.string ?? "").hasPrefix("audio/mp4") && $0.url.exists
                }
                let best = sounds.max { ($0.bitrate.raw as? Int ?? 0) < ($1.bitrate.raw as? Int ?? 0) }
                let address = way.hls ? page.streamingData.hlsManifestUrl.string : best?.url.string
                guard let url = address.flatMap(URL.init(string:)) else { continue }
                let found = Stream(url: url, agent: way.client.agent,
                                   bytes: best?.contentLength.string.flatMap(Int.init) ?? 0,
                                   seconds: page.videoDetails.lengthSeconds.string.flatMap(Double.init) ?? 0,
                                   way: at, live: way.hls)
                locked { streams[id] = (Date().addingTimeInterval(4 * 3600), found) }
                return found
            } catch { why = error }
        }
        throw why
    }

    func forget(_ id: String) { locked { streams[id] = nil } }

    // MARK: words

    func lyrics(_ track: Track) async -> [LyricLine] {
        var address = URLComponents(string: "https://lrclib.net/api/search")!
        address.queryItems = [.init(name: "track_name", value: track.title.components(separatedBy: " (")[0]),
                              .init(name: "artist_name", value: track.mainSinger)]
        guard let url = address.url, let (data, _) = try? await session.data(from: url),
              let all = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return [] }
        let near = all.sorted {
            abs(($0["duration"] as? Double ?? 0) - track.seconds) < abs(($1["duration"] as? Double ?? 0) - track.seconds)
        }
        if let timed = near.lazy.compactMap({ $0["syncedLyrics"] as? String }).first(where: { !$0.isEmpty }) {
            return Self.timed(timed)
        }
        let plain = near.lazy.compactMap { $0["plainLyrics"] as? String }.first { !$0.isEmpty }
        return (plain ?? "").components(separatedBy: "\n").map { LyricLine(at: -1, text: $0) }
            .filter { !$0.text.isEmpty }
    }

    static func timed(_ text: String) -> [LyricLine] {
        text.components(separatedBy: "\n").compactMap { line in
            guard line.hasPrefix("["), let end = line.firstIndex(of: "]") else { return nil }
            let stamp = line[line.index(after: line.startIndex)..<end].split(separator: ":")
            guard stamp.count == 2, let minutes = Double(stamp[0]), let seconds = Double(stamp[1]) else { return nil }
            return LyricLine(at: minutes * 60 + seconds,
                             text: line[line.index(after: end)...].trimmingCharacters(in: .whitespaces))
        }
    }
}

// MARK: - reading the pages

extension YouTube {
    /// The shelves of a page, in the order it has them.
    static func shelves(_ page: J) -> [Shelf] {
        var out: [Shelf] = []
        for section in page.find("contents").flatMap(\.list) + page.find("sectionListContinuation").flatMap({ $0.contents.list }) {
            let shelf = section.musicCarouselShelfRenderer
            if shelf.exists {
                let header = shelf.header.musicCarouselShelfBasicHeaderRenderer
                var made = read(shelf.contents.list, title: header.title.text)
                let line = header.strapline.text
                made.strapline = line.isEmpty ? nil : line
                made.more = more(header.first("moreContentButton").first("browseEndpoint"), title: made.title)
                    ?? more(header.title["runs"][0].navigationEndpoint.browseEndpoint, title: made.title)
                out.append(made)
            }
            let songs = section.musicShelfRenderer
            if songs.exists, !songs.title.text.isEmpty {
                var made = read(songs.contents.list, title: songs.title.text)
                made.more = more(songs.title["runs"][0].navigationEndpoint.browseEndpoint, title: made.title)
                    ?? more(songs.bottomEndpoint.browseEndpoint, title: made.title)
                out.append(made)
            }
            let grid = section.gridRenderer
            if grid.exists {
                out.append(read(grid.items.list, title: grid.header.gridHeaderRenderer.title.text))
            }
        }
        var seen = Set<String>()
        return out.filter { !$0.isEmpty && !$0.title.isEmpty && seen.insert($0.title + ($0.tracks.first?.id ?? $0.tiles.first?.id ?? "")).inserted }
    }

    private static func more(_ end: J, title: String) -> Tile? {
        guard let id = end.browseId.string else { return nil }
        return Tile(kind: id.hasPrefix("VL") ? .playlist : .mood, id: id, title: title, params: end.params.string)
    }

    private static func read(_ rows: [J], title: String) -> Shelf {
        var shelf = Shelf(title: title)
        for row in rows {
            let line = row.musicResponsiveListItemRenderer, box = row.musicTwoRowItemRenderer
            if line.exists {
                if let track = self.track(line) { shelf.tracks.append(track) } else if let tile = rowTile(line) { shelf.tiles.append(tile) }
            } else if box.exists {
                if let track = boxTrack(box) { shelf.tracks.append(track) } else if let tile = boxTile(box) { shelf.tiles.append(tile) }
            }
        }
        return shelf
    }

    static func tracks(_ page: J) -> [Track] {
        var seen = Set<String>()
        return page.find("musicResponsiveListItemRenderer").compactMap(track).filter { seen.insert($0.id).inserted }
    }

    static func continuation(_ page: J) -> String? {
        page.find("nextContinuationData").first?.continuation.string
            ?? page.find("continuationCommand").first?.token.string
    }

    static func art(_ list: J, side: Int = 480) -> String? {
        guard let url = list.list.last?.url.string else { return nil }
        guard url.contains("googleusercontent.com") || url.contains("ggpht.com"), let cut = url.lastIndex(of: "=") else { return url }
        return url[..<cut] + "=w\(side)-h\(side)-l90-rj"
    }

    static func singers(_ text: J) -> [Singer] {
        text["runs"].list.compactMap { run in
            let id = run.navigationEndpoint.browseEndpoint.browseId.string ?? ""
            guard id.hasPrefix("UC") || id.hasPrefix("MPLA"), let name = run["text"].string else { return nil }
            return Singer(name: name.trimmingCharacters(in: .whitespaces), id: id)
        }
    }

    static func seconds(_ text: String) -> Double? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        return parts.reduce(0) { $0 * 60 + (Double($1) ?? 0) }
    }

    private static let kinds: Set<String> = ["música", "vídeo", "episódio", "song", "video", "single", "ep", "álbum", "playlist", "artista"]

    /// The words between the marks of a line such as "Música • Djavan • 4:22".
    private static func pieces(_ text: String) -> [String] {
        text.components(separatedBy: "•").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Whoever a line names, where none of them has a page of their own.
    private static func named(_ text: String) -> [Singer] {
        for piece in pieces(text) where !kinds.contains(piece.lowercased()) && seconds(piece) == nil && Genres.plays(piece) == 0 {
            return [Singer(name: piece, id: nil)]
        }
        return []
    }

    static func track(_ row: J) -> Track? {
        let columns = row.flexColumns.list.map { $0.musicResponsiveListItemFlexColumnRenderer["text"] }
        guard let title = columns.first, !title.text.isEmpty else { return nil }
        let id = row.playlistItemData.videoId.string
            ?? row.overlay.first("watchEndpoint").videoId.string
            ?? title["runs"][0].navigationEndpoint.watchEndpoint.videoId.string
        guard let id, row.navigationEndpoint.browseEndpoint.browseId.string == nil else { return nil }
        let rest = Array(columns.dropFirst())
        var track = Track(id: id, title: title.text)
        track.singers = rest.first.map(singers) ?? []
        if track.singers.isEmpty, let line = rest.first?.text { track.singers = named(line) }
        for run in rest.flatMap({ $0["runs"].list }) {
            if let album = run.navigationEndpoint.browseEndpoint.browseId.string, album.hasPrefix("MPRE") {
                track.album = run["text"].string
                track.albumID = album
            }
        }
        let times = row.fixedColumns.list.map { $0.musicResponsiveListItemFixedColumnRenderer["text"].text } + rest.flatMap { pieces($0.text) }
        track.seconds = times.lazy.compactMap(seconds).first ?? 0
        track.plays = rest.map { $0.text }.filter { $0.contains("Tocou") }.map(Genres.plays).max() ?? 0
        track.art = art(row.thumbnail.first("thumbnails"))
        return track
    }

    private static func boxTrack(_ box: J) -> Track? {
        guard let id = box.navigationEndpoint.watchEndpoint.videoId.string else { return nil }
        var track = Track(id: id, title: box.title.text)
        track.singers = singers(box.subtitle)
        if track.singers.isEmpty { track.singers = named(box.subtitle.text) }
        track.art = art(box.thumbnailRenderer.first("thumbnails"))
        return track
    }

    private static func queued(_ row: J) -> Track? {
        guard let id = row.videoId.string else { return nil }
        var track = Track(id: id, title: row.title.text)
        track.singers = singers(row.longBylineText)
        if track.singers.isEmpty { track.singers = named(row.longBylineText.text) }
        for run in row.longBylineText["runs"].list {
            if let album = run.navigationEndpoint.browseEndpoint.browseId.string, album.hasPrefix("MPRE") {
                track.album = run["text"].string
                track.albumID = album
            }
        }
        track.seconds = seconds(row.lengthText.text) ?? 0
        track.art = art(row.thumbnail.thumbnails)
        return track
    }

    static func tile(title: J, subtitle: String, end: J, art picture: J) -> Tile? {
        guard let id = end.browseEndpoint.browseId.string else { return nil }
        let kind: Tile.Kind
        if id.hasPrefix("MPRE") { kind = .album } else if id.hasPrefix("VL") { kind = .playlist }
        else if id.hasPrefix("UC") || id.hasPrefix("MPLA") { kind = .singer } else { return nil }
        // A podcast's page and a person's profile are not what these open.
        if end.first("pageType").string == "MUSIC_PAGE_TYPE_USER_CHANNEL" { return nil }
        return Tile(kind: kind, id: id, title: title.text, subtitle: subtitle, art: art(picture.first("thumbnails")))
    }

    static func boxTile(_ box: J) -> Tile? {
        tile(title: box.title, subtitle: box.subtitle.text, end: box.navigationEndpoint, art: box.thumbnailRenderer)
    }

    static func rowTile(_ row: J) -> Tile? {
        let columns = row.flexColumns.list.map { $0.musicResponsiveListItemFlexColumnRenderer["text"] }
        guard let title = columns.first else { return nil }
        return tile(title: title, subtitle: columns.dropFirst().first?.text ?? "", end: row.navigationEndpoint, art: row.thumbnail)
    }
}
