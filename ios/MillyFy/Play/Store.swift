import Foundation
import Network
import SwiftUI

/// Everything kept on the phone: what was played, what was downloaded, the lists.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published private(set) var recent: [Track] = [] { didSet { save(recent, "recent") } }
    @Published private(set) var downloads: [Track] = [] { didSet { save(downloads, "downloads") } }
    @Published private(set) var liked: [Track] = [] { didSet { save(liked, "liked") } }
    @Published var lists: [OwnList] = [] { didSet { save(lists, "lists") } }
    @Published private(set) var searches: [String] = [] { didSet { save(searches, "searches") } }
    @Published private(set) var forYou = ForYou() { didSet { save(forYou, "forYou") } }
    @Published private(set) var progress: [String: Double] = [:]
    @Published private(set) var online = true
    @Published var notice: String?

    private let folder: URL
    private let music: URL
    private let net = NWPathMonitor()
    private var following: Task<Void, Never>?
    private var fetching = false
    private var waiting: [Track] = []

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("MillyFy", isDirectory: true)
        music = folder.appendingPathComponent("Musicas", isDirectory: true)
        try? FileManager.default.createDirectory(at: music, withIntermediateDirectories: true)
        recent = load("recent") ?? []
        liked = load("liked") ?? []
        lists = load("lists") ?? []
        searches = load("searches") ?? []
        forYou = load("forYou") ?? ForYou()
        downloads = (load("downloads") ?? [Track]()).filter { FileManager.default.fileExists(atPath: file($0.id).path) }
        net.pathUpdateHandler = { path in
            Task { @MainActor in
                Store.shared.online = path.status == .satisfied
                if Store.shared.online { Store.shared.followTaste() }
            }
        }
        net.start(queue: DispatchQueue(label: "net"))
    }

    func load<T: Decodable>(_ name: String) -> T? {
        (try? Data(contentsOf: folder.appendingPathComponent(name + ".json"))).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
    func save<T: Encodable>(_ value: T, _ name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: folder.appendingPathComponent(name + ".json"), options: .atomic)
    }

    // MARK: played

    /// "Ouvir de novo": with no internet, only what will really play.
    var again: [Track] { online ? recent : recent.filter { isDownloaded($0) } }

    func played(_ track: Track) {
        var track = track
        track.smart = nil
        recent = Array(([track] + recent.filter { $0.id != track.id }).prefix(60))
        followTaste()
    }

    func followTaste() {
        guard online, following == nil, !recent.isEmpty else { return }
        let singers = Taste.seeds(recent, 3).map(\.mainSinger)
        guard Date().timeIntervalSince(forYou.at) > 6 * 3600 || Set(singers) != Set(forYou.singers) else { return }
        let (played, held) = (recent, forYou)
        following = Task {
            let made = await Taste.make(played, held: held)
            if !made.shelves.isEmpty { forYou = made }
            following = nil
        }
    }

    func searched(_ text: String) { searches = Array(([text] + searches.filter { $0 != text }).prefix(12)) }
    func forgetSearches() { searches = [] }

    // MARK: liked and lists

    func isLiked(_ track: Track) -> Bool { liked.contains(track) }
    func like(_ track: Track) {
        if isLiked(track) { liked.removeAll { $0 == track } } else { liked.insert(track, at: 0) }
    }
    func add(_ track: Track, to list: UUID) {
        guard let at = lists.firstIndex(where: { $0.id == list }) else { return }
        if lists[at].tracks.contains(track) { notice = "Já está em \(lists[at].name)" } else {
            lists[at].tracks.append(track)
            notice = "Adicionada em \(lists[at].name)"
        }
    }

    // MARK: downloads

    func file(_ id: String) -> URL { music.appendingPathComponent(id + ".m4a") }
    func isDownloaded(_ track: Track) -> Bool { downloads.contains(track) }

    func download(_ tracks: [Track]) {
        let new = tracks.filter { !isDownloaded($0) && progress[$0.id] == nil }
        guard !new.isEmpty else { return }
        new.forEach { progress[$0.id] = 0 }
        waiting += new
        notice = new.count == 1 ? "Baixando \(new[0].title)" : "Baixando \(new.count) músicas"
        guard !fetching else { return }
        fetching = true
        Task {
            let hold = UIApplication.shared.beginBackgroundTask()
            var lost = 0
            while !waiting.isEmpty {
                let track = waiting.removeFirst()
                guard progress[track.id] != nil else { continue }
                do {
                    let seconds = try await fetch(track)
                    var kept = track
                    kept.smart = nil
                    if kept.seconds == 0 { kept.seconds = seconds }
                    if progress[track.id] != nil { downloads.insert(kept, at: 0) }
                } catch { lost += 1 }
                progress[track.id] = nil
            }
            fetching = false
            if lost > 0 { notice = lost == 1 ? "Uma música não pôde ser baixada" : "\(lost) músicas não puderam ser baixadas" }
            UIApplication.shared.endBackgroundTask(hold)
        }
    }

    func erase(_ track: Track) {
        progress[track.id] = nil
        downloads.removeAll { $0 == track }
        try? FileManager.default.removeItem(at: file(track.id))
    }

    /// A piece at a time: asked for whole, YouTube sends it at the speed it plays.
    private func fetch(_ track: Track) async throws -> Double {
        var way = -1
        while true {
            let stream = try await YouTube.shared.stream(track.id, after: way)
            way = stream.way
            if stream.live || stream.bytes == 0 { continue }
            let part = file(track.id).appendingPathExtension("part")
            FileManager.default.createFile(atPath: part.path, contents: nil)
            let out = try FileHandle(forWritingTo: part)
            var done = 0
            while done < stream.bytes {
                guard progress[track.id] != nil else { try? out.close(); throw CancellationError() }
                var request = URLRequest(url: stream.url)
                request.setValue(stream.agent, forHTTPHeaderField: "User-Agent")
                request.setValue("bytes=\(done)-\(min(done + 1_000_000, stream.bytes) - 1)", forHTTPHeaderField: "Range")
                guard let (data, answer) = try? await URLSession.shared.data(for: request),
                      (answer as? HTTPURLResponse)?.statusCode == 206, !data.isEmpty else { break }
                try out.write(contentsOf: data)
                done += data.count
                progress[track.id] = Double(done) / Double(stream.bytes)
            }
            try out.close()
            if done >= stream.bytes {
                try? FileManager.default.removeItem(at: file(track.id))
                try FileManager.default.moveItem(at: part, to: file(track.id))
                return stream.seconds
            }
            try? FileManager.default.removeItem(at: part)
        }
    }
}
