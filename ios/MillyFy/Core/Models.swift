import Foundation

struct Singer: Codable, Hashable {
    var name: String
    var id: String?
}

struct Track: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var singers: [Singer] = []
    var album: String?
    var albumID: String?
    var seconds: Double = 0
    var art: String?
    /// How often YouTube Music counts it played; zero when it did not say.
    var plays: Int = 0
    /// Put in the queue by the app, not chosen by the listener.
    var smart: Bool?

    var artist: String { singers.map(\.name).joined(separator: ", ") }
    var mainSinger: String { singers.first?.name ?? "" }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (a: Track, b: Track) -> Bool { a.id == b.id }
}

/// Something that opens a page: a record, a list or a singer.
struct Tile: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case album, playlist, singer, mood }
    var kind: Kind
    var id: String
    var title: String
    var subtitle: String = ""
    var art: String?
    var params: String?
    var year: Int? { subtitle.split(whereSeparator: { !$0.isNumber }).last.flatMap { $0.count == 4 ? Int($0) : nil } }
}

struct Shelf: Codable, Identifiable {
    var id = UUID()
    var title: String
    var strapline: String?
    var tracks: [Track] = []
    var tiles: [Tile] = []
    var more: Tile?
    var isEmpty: Bool { tracks.isEmpty && tiles.isEmpty }
}

struct Chip: Hashable { var title: String; var params: String? }

struct Page {
    var title = ""
    var subtitle = ""
    var art: String?
    var shelves: [Shelf] = []
    var tracks: [Track] = []
    var chips: [Chip] = []
    var next: String?
}

struct LyricLine: Hashable { var at: Double; var text: String }

/// A list the listener made on this phone.
struct OwnList: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var tracks: [Track] = []
}
