import Foundation

/// A kind of music and who sings it; see the Android app's Genres.
struct Genre {
    let name: String
    let here: [String], abroad: [String], brazilians: [String], foreigners: [String]
    private let local: Set<String>, whole: Set<String>

    init(name: String, here: [String], abroad: [String], brazilians: [String], foreigners: [String]) {
        self.name = name; self.here = here; self.abroad = abroad
        self.brazilians = brazilians; self.foreigners = foreigners
        local = Set(brazilians.map(Genres.plain))
        whole = local.union(foreigners.map(Genres.plain))
    }
    func isBrazilian(_ track: Track) -> Bool { Genres.names(track).contains { local.contains($0) } }
    func sings(_ track: Track) -> Bool { Genres.names(track).contains { whole.contains($0) } }
}

enum Genres {
    static func plain(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .lowercased().replacingOccurrences(of: " e ", with: " & ")
    }

    static func names(_ track: Track) -> [String] {
        let names = track.singers.map(\.name)
        let pairs = zip(names, names.dropFirst()).map { $0 + " & " + $1 }
        return (names + pairs + [track.artist] + track.artist.components(separatedBy: ",")).map(plain).filter { !$0.isEmpty }
    }

    /// The kind most listened to, or nil when none stands out.
    static func of(heard: [Track], similar: [Track]) -> Genre? {
        let votes = all.map { genre -> (Genre, Double) in
            let mine = heard.enumerated().reduce(0.0) { $0 + (genre.sings($1.element) ? 6 / (1 + Double($1.offset) / 8) : 0) }
            return (genre, mine + Double(similar.filter(genre.sings).count))
        }
        guard let best = votes.max(by: { $0.1 < $1.1 }), best.1 >= 5 else { return nil }
        return best.0
    }

    /// How many times a song was played, out of "Tocou 399 mi vezes".
    static func plays(_ line: String) -> Int {
        let text = line.replacingOccurrences(of: "\u{a0}", with: " ").lowercased()
        guard let hit = text.range(of: #"\d[\d.,]*\s*(bi|mil|mi|b|m|k)?(?![a-z])"#, options: .regularExpression),
              seconds(text) == nil else { return 0 }
        let found = text[hit]
        let digits = String(found.prefix { $0.isNumber || $0 == "." || $0 == "," })
        let unit: Double
        switch found.dropFirst(digits.count).trimmingCharacters(in: .whitespaces) {
        case "bi", "b": unit = 1e9
        case "mi", "m": unit = 1e6
        case "mil", "k": unit = 1e3
        default: unit = 1
        }
        let number = unit > 1 ? Double(digits.replacingOccurrences(of: ",", with: ".")) : Double(digits.filter(\.isNumber))
        return Int((number ?? 0) * unit)
    }
    private static func seconds(_ text: String) -> Double? { YouTube.seconds(text) }

    static func title(_ track: Track) -> String {
        plain(track.title.components(separatedBy: "(")[0].components(separatedBy: "[")[0].components(separatedBy: " - ")[0])
    }

    /// Most played first: one entry a song, no hour-long mixes, three to a singer.
    static func ranked(_ songs: [Track], limit: Int) -> [Track] {
        var ids = Set<String>(), names = Set<String>(), singers: [String: Int] = [:]
        return Array(songs.filter { $0.plays > 0 && $0.seconds <= 900 }.sorted { $0.plays > $1.plays }.filter { track in
            let singer = plain(track.mainSinger)
            guard ids.insert(track.id).inserted, names.insert(title(track) + "|" + singer).inserted else { return false }
            singers[singer, default: 0] += 1
            return singers[singer]! <= 3
        }.prefix(limit))
    }
}

/// The home page's own rows, from what was played lately.
struct ForYou: Codable {
    var singers: [String] = []
    var genre = ""
    var brazil: [Track] = [], world: [Track] = [], newest: [Track] = [], similar: [Track] = []
    var classics: [Tile] = []
    var at = Date.distantPast
    var chartsAt = Date.distantPast

    var shelves: [Shelf] {
        let kind = genre.isEmpty ? "Todos os estilos" : genre
        let because = singers.isEmpty ? nil : "Porque você ouviu " + singers.joined(separator: ", ")
        return [Shelf(title: "Mais tocadas do Brasil", strapline: kind, tracks: brazil),
                Shelf(title: "Mais tocadas do mundo", strapline: kind, tracks: world),
                Shelf(title: "Lançamentos para você", strapline: because, tracks: newest),
                Shelf(title: "Clássicos para ouvir", strapline: because, tiles: classics),
                Shelf(title: "Parecidas com o que você ouve", strapline: because, tracks: similar)].filter { !$0.isEmpty }
    }
}

/// Asks a little at a time, and stops for good once refused: nobody is waiting
/// for these rows, and asking too fast would cost the search and the sound too.
actor Asker {
    private(set) var refused = false
    private(set) var failed = false
    private var last = Date.distantPast

    func ask<T>(_ what: @Sendable () async throws -> T) async -> T? {
        let wait = 0.3 - Date().timeIntervalSince(last)
        last = Date().addingTimeInterval(max(0, wait))
        if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1e9)) }
        if refused || Task.isCancelled { failed = true; return nil }
        do { return try await what() } catch {
            failed = true
            if case YTError.refused(let code) = error, code == 403 || code == 429 { refused = true }
            return nil
        }
    }
}

enum Taste {
    static func seeds(_ recent: [Track], _ count: Int) -> [Track] {
        var weight: [String: Double] = [:], last: [String: Track] = [:]
        for (at, track) in recent.enumerated() where !track.mainSinger.isEmpty {
            let name = Genres.plain(track.mainSinger)
            weight[name, default: 0] += 1 / (1 + Double(at) / 8)
            if last[name] == nil { last[name] = track }
        }
        return weight.sorted { $0.value > $1.value }.prefix(count).compactMap { last[$0.key] }
    }

    static func turns<T>(_ lists: [[T]]) -> [T] {
        (0..<(lists.map(\.count).max() ?? 0)).flatMap { at in lists.compactMap { $0.indices.contains(at) ? $0[at] : nil } }
    }

    static func make(_ recent: [Track], held: ForYou, from yt: YouTube = .shared) async -> ForYou {
        let seeds = seeds(recent, 3)
        guard !seeds.isEmpty else { return held }
        let asker = Asker()
        var radios: [[Track]] = []
        for seed in seeds { radios.append(await asker.ask { try await yt.radio(seed.id) } ?? []) }
        let mixed = turns(radios)
        var out = ForYou()
        out.singers = seeds.map(\.mainSinger)
        out.at = Date()

        let heard = Set(recent.map(\.id))
        var seen = Set<String>()
        out.similar = Array(mixed.filter { !heard.contains($0.id) && seen.insert($0.id).inserted }.prefix(20))

        let genre = Genres.of(heard: recent, similar: mixed)
        if held.genre == genre?.name ?? "", !held.brazil.isEmpty, !held.world.isEmpty,
           Date().timeIntervalSince(held.chartsAt) < 48 * 3600 {
            (out.genre, out.brazil, out.world, out.chartsAt) = (held.genre, held.brazil, held.world, held.chartsAt)
        } else {
            (out.brazil, out.world) = await charts(genre, asker, yt)
            out.genre = genre?.name ?? ""
            out.chartsAt = await asker.failed ? Date().addingTimeInterval(-45 * 3600) : Date()
            if out.brazil.isEmpty, !held.brazil.isEmpty {
                (out.genre, out.brazil, out.world) = (held.genre, held.brazil, held.world)
            }
        }

        // Whose records: the singers listened to, then those most often beside them.
        var count: [String: Int] = [:]
        mixed.compactMap { $0.singers.first?.id }.forEach { count[$0, default: 0] += 1 }
        let own = seeds.compactMap { $0.singers.first?.id }
        let others = count.sorted { $0.value > $1.value }.map(\.key).filter { !own.contains($0) }
        var records: [(rank: Int, place: Int, by: String, tile: Tile)] = []
        for (rank, id) in (own + others).prefix(6).enumerated() {
            guard let (name, tiles) = await asker.ask({ try await yt.releases(of: id) }) else { continue }
            records += tiles.enumerated().filter { !$0.element.title.lowercased().contains("playback") }
                .map { (rank, $0.offset, name, $0.element) }
        }
        let year = Calendar.current.component(.year, from: Date())
        var used: [Int: Int] = [:]
        let news = records.filter { ($0.tile.year ?? 0) >= year - 1 }
            .sorted { ($1.tile.year!, $0.place, $0.rank) < ($0.tile.year!, $1.place, $1.rank) }
            .filter { used[$0.rank, default: 0] += 1; return used[$0.rank]! <= 3 }.prefix(9)
        for record in news {
            if let page = await asker.ask({ try await yt.open(record.tile) }), let song = page.tracks.first,
               !out.newest.contains(song) { out.newest.append(song) }
        }
        let old = Dictionary(grouping: records.filter { (1...(year - 10)).contains($0.tile.year ?? 0) }, by: \.rank)
            .sorted { $0.key < $1.key }
            .map { Array($0.value.sorted { $0.tile.year! < $1.tile.year! }.prefix(3)) }
        out.classics = turns(old).prefix(12).map { record in
            var tile = record.tile
            tile.subtitle = "\(record.by) • \(tile.year!)"
            return tile
        }
        if out.newest.isEmpty { out.newest = held.newest }
        if out.classics.isEmpty { out.classics = held.classics }
        if out.similar.isEmpty { out.similar = held.similar }
        return out
    }

    /// Ranked by the plays YouTube Music counts; its own Top 100 with no kind to go by.
    private static func charts(_ genre: Genre?, _ asker: Asker, _ yt: YouTube) async -> ([Track], [Track]) {
        guard let genre else {
            func top(_ id: String) async -> [Track] {
                Array((await asker.ask { try await yt.open(Tile(kind: .playlist, id: id, title: "")).tracks } ?? []).prefix(20))
            }
            return (await top("PL4fGSI1pDJn4Gs2meaJRo9O8PNYvhjHIg"), await top("PL4fGSI1pDJn5kI81J1fYWK5eZRl1zJ5kM"))
        }
        func counted(_ queries: [String]) async -> [Track] {
            var all: [Track] = []
            for query in queries { all += await asker.ask { try await yt.songs(query) } ?? [] }
            return all
        }
        let here = await counted(genre.here + genre.brazilians.prefix(10)).filter(genre.isBrazilian)
        let abroad = await counted(genre.abroad + genre.foreigners.prefix(10)).filter(genre.sings)
        return (Genres.ranked(here, limit: 20), Genres.ranked(here + abroad, limit: 20))
    }

    /// More of the singer chosen, then songs of the same kind; see SmartQueue.
    static func next(anchor: Track, since: [Track], queued: [Track], bySinger: [Track], related: [Track], room: Int = 20) -> [Track] {
        func key(_ track: Track) -> String { Genres.title(track) + "|" + Genres.plain(track.mainSinger) }
        func same(_ track: Track) -> Bool {
            if let id = anchor.singers.first?.id, track.singers.contains(where: { $0.id == id }) { return true }
            return !anchor.mainSinger.isEmpty && Genres.names(track).contains(Genres.plain(anchor.mainSinger))
        }
        var ids = Set(queued.map(\.id) + [anchor.id]), names = Set(queued.map(key) + [key(anchor)])
        func fresh(_ track: Track) -> Bool {
            guard !ids.contains(track.id), !names.contains(key(track)) else { return false }
            ids.insert(track.id); names.insert(key(track))
            return true
        }
        let owed = min(max(8 - since.filter(same).count, 0), room)
        var own: [Track] = []
        for track in bySinger + related where own.count < owed && same(track) { if fresh(track) { own.append(track) } }
        var rest: [Track] = []
        for track in related where rest.count < room - own.count { if fresh(track) { rest.append(track) } }
        return own + rest
    }
}
