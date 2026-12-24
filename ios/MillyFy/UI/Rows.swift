import SwiftUI

/// What can be done with a song, wherever it is shown.
struct TrackMenu: View {
    let track: Track
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var nav: Nav

    var body: some View {
        Button { Player.shared.playNext(track) } label: { Label("Tocar em seguida", systemImage: "text.line.first.and.arrowtriangle.forward") }
        Button { Player.shared.enqueue(track) } label: { Label("Adicionar à fila", systemImage: "text.append") }
        Button { nav.adding = track } label: { Label("Adicionar a uma playlist", systemImage: "plus.square.on.square") }
        Button { store.like(track) } label: { Label(store.isLiked(track) ? "Descurtir" : "Curtir", systemImage: store.isLiked(track) ? "heart.slash" : "heart") }
        if store.isDownloaded(track) {
            Button(role: .destructive) { store.erase(track) } label: { Label("Apagar download", systemImage: "trash") }
        } else {
            Button { store.download([track]) } label: { Label("Baixar", systemImage: "arrow.down.circle") }
        }
        if let singer = track.singers.first, let id = singer.id {
            Button { nav.open(Tile(kind: .singer, id: id, title: singer.name)) } label: { Label("Ver \(singer.name)", systemImage: "music.mic") }
        }
        if let id = track.albumID {
            Button { nav.open(Tile(kind: .album, id: id, title: track.album ?? "")) } label: { Label("Ver álbum", systemImage: "square.stack") }
        }
        ShareLink(item: URL(string: "https://music.youtube.com/watch?v=\(track.id)")!) { Label("Compartilhar", systemImage: "square.and.arrow.up") }
    }
}

struct TrackRow: View {
    let track: Track
    var number: Int?
    let play: () -> Void
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var player: Player

    private var on: Bool { player.track?.id == track.id }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: play) {
                HStack(spacing: 12) {
                    if let number { Text("\(number)").font(.subheadline.monospacedDigit().bold()).foregroundStyle(Color.beige).frame(width: 24) }
                    Cover(address: track.art, corner: 10).frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(track.title).font(.body.weight(.semibold)).foregroundStyle(on ? Color.beige : .white).lineLimit(1)
                        HStack(spacing: 5) {
                            if store.isDownloaded(track) { Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color.beige) }
                            Text(track.artist).lineLimit(1)
                        }.font(.subheadline).foregroundStyle(Color.soft)
                    }
                    Spacer(minLength: 0)
                    if let done = store.progress[track.id] { ProgressView(value: done).progressViewStyle(.circular).tint(.beige) }
                    else if on { Image(systemName: "waveform").foregroundStyle(Color.beige) }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Menu { TrackMenu(track: track) } label: {
                Image(systemName: "ellipsis").foregroundStyle(Color.soft).frame(width: 32, height: 44).contentShape(Rectangle())
            }.accessibilityLabel("Mais opções")
        }
        .contextMenu { TrackMenu(track: track) }
    }
}

struct TileCard: View {
    let tile: Tile
    var side = 150.0
    var body: some View {
        VStack(alignment: tile.kind == .singer ? .center : .leading, spacing: 5) {
            Cover(address: tile.art, round: tile.kind == .singer, corner: 18).frame(width: side, height: side)
            Text(tile.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
            if !tile.subtitle.isEmpty { Text(tile.subtitle).font(.caption).foregroundStyle(Color.soft).lineLimit(1) }
        }.frame(width: side, alignment: tile.kind == .singer ? .center : .leading)
    }
}

struct MoodCard: View {
    let tile: Tile
    var body: some View {
        Text(tile.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(2)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading).padding(.horizontal, 16)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(alignment: .leading) { Capsule().fill(Color.beige).frame(width: 4, height: 28) }
    }
}

struct ShelfTitle: View {
    let title: String
    var strapline: String?
    var more: Tile?
    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                if let strapline { Text(strapline.uppercased()).font(.caption2.weight(.semibold)).tracking(0.6).foregroundStyle(Color.beige).lineLimit(1) }
                Text(title).font(.title2.bold()).foregroundStyle(.white).lineLimit(2)
            }
            Spacer()
            if let more { NavigationLink(value: more) { Text("Ver tudo").font(.subheadline.weight(.semibold)).foregroundStyle(Color.beige) } }
        }.padding(.horizontal, 20)
    }
}

/// One row of a page: songs four to a column, or covers side by side.
struct ShelfView: View {
    let shelf: Shelf
    /// A chart is followed in its own order; anything else is a loose song.
    var list = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ShelfTitle(title: shelf.title, strapline: shelf.strapline, more: shelf.more)
            if !shelf.tracks.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: Array(repeating: GridItem(.fixed(64), spacing: 4), count: min(4, shelf.tracks.count)), spacing: 16) {
                        ForEach(Array(shelf.tracks.enumerated()), id: \.element.id) { at, track in
                            TrackRow(track: track, number: list ? at + 1 : nil) { Player.shared.start(shelf.tracks, at: at, list: list) }
                                .frame(width: min(UIScreen.main.bounds.width - 56, 360))
                        }
                    }.padding(.horizontal, 20)
                }
            }
            if !shelf.tiles.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(shelf.tiles) { tile in
                            NavigationLink(value: tile) { TileCard(tile: tile) }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 20)
                }
            }
        }
    }
}
