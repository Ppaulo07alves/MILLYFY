import SwiftUI

struct MiniPlayer: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var nav: Nav
    var body: some View {
        if let track = player.track {
            HStack(spacing: 12) {
                Cover(address: track.art, corner: 9).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(player.output.isEmpty ? track.artist : "Tocando em \(player.output)").font(.caption).foregroundStyle(player.output.isEmpty ? Color.soft : .beige).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button { player.toggle() } label: {
                    if player.loading { ProgressView().frame(width: 38, height: 38) } else { PlayDot(icon: player.playing ? "pause.fill" : "play.fill") }
                }.accessibilityLabel(player.playing ? "Pausar" : "Tocar")
                Button { player.next() } label: { Image(systemName: "forward.fill").foregroundStyle(.white).frame(width: 36, height: 44) }.accessibilityLabel("Próxima")
            }
            .padding(9)
            .background(Color(hex: 0x0B3C52).opacity(0.97), in: RoundedRectangle(cornerRadius: 18))
            .overlay(alignment: .bottom) {
                GeometryReader { box in
                    Capsule().fill(Color.beige).frame(width: box.size.width * (player.length > 0 ? min(1, player.position / player.length) : 0), height: 2)
                }.frame(height: 2).padding(.horizontal, 14)
            }
            .contentShape(Rectangle())
            .onTapGesture { nav.playing = true }
            .padding(.horizontal, 12)
        }
    }
}

struct NowPlaying: View {
    enum Face { case cover, words, queue }
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var nav: Nav
    @State private var face = Face.cover
    @State private var held: Double?
    @State private var lines: [LyricLine] = []
    @State private var reading = false

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(Color.white.opacity(0.35)).frame(width: 40, height: 5).padding(.vertical, 12)
            if let track = player.track {
                Group {
                    switch face {
                    case .cover: Cover(address: track.art, corner: 28).aspectRatio(1, contentMode: .fit).padding(.horizontal, 28).shadow(color: .black.opacity(0.4), radius: 24, y: 12)
                    case .words: words
                    case .queue: queue
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                controls(track).padding(.horizontal, 28).padding(.bottom, 14)
            }
        }
        .background(PawField())
        .foregroundStyle(.white)
        .task(id: player.track?.id) {
            lines = []; reading = true
            if let track = player.track { lines = await store.online ? YouTube.shared.lyrics(track) : [] }
            reading = false
        }
    }

    private func controls(_ track: Track) -> some View {
        VStack(spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(track.title).font(.title2.bold()).lineLimit(2)
                    Text(track.artist).foregroundStyle(Color.soft).lineLimit(1)
                }
                Spacer()
                Button { store.like(track) } label: { Image(systemName: store.isLiked(track) ? "heart.fill" : "heart").font(.title2).foregroundStyle(store.isLiked(track) ? Color.beige : .white).frame(width: 40, height: 44) }.accessibilityLabel("Curtir")
                Menu { TrackMenu(track: track) } label: { Image(systemName: "ellipsis").font(.title2).frame(width: 40, height: 44) }.foregroundStyle(.white).accessibilityLabel("Mais opções")
            }
            VStack(spacing: 2) {
                Slider(value: Binding(get: { held ?? min(player.position, max(player.length, 1)) }, set: { held = $0 }), in: 0...max(player.length, 1)) { on in
                    if !on, let to = held { player.seek(to); held = nil }
                }.tint(.beige)
                HStack { Text(clock(held ?? player.position)); Spacer(); Text(clock(player.length)) }.font(.caption.monospacedDigit()).foregroundStyle(Color.soft)
            }
            HStack {
                small("shuffle", player.shuffled, "Aleatório") { player.toggleShuffle() }
                Spacer()
                Button { player.previous() } label: { Image(systemName: "backward.fill").font(.title).frame(width: 54, height: 54) }.accessibilityLabel("Anterior")
                Spacer()
                Button { player.toggle() } label: {
                    if player.loading { ProgressView().tint(.onBeige).frame(width: 74, height: 74).background(Color.beige, in: Circle()) } else { PlayDot(size: 74, icon: player.playing ? "pause.fill" : "play.fill") }
                }.accessibilityLabel(player.playing ? "Pausar" : "Tocar")
                Spacer()
                Button { player.next() } label: { Image(systemName: "forward.fill").font(.title).frame(width: 54, height: 54) }.accessibilityLabel("Próxima")
                Spacer()
                small(player.repeating == .one ? "repeat.1" : "repeat", player.repeating != .off, "Repetir") { player.turnRepeat() }
            }
            HStack {
                small("quote.bubble", face == .words, "Letra") { face = face == .words ? .cover : .words }
                Spacer()
                HStack(spacing: 2) {
                    RoutePicker().frame(width: 40, height: 40)
                    if !player.output.isEmpty { Text(player.output).font(.caption.weight(.semibold)).foregroundStyle(Color.beige).lineLimit(1) }
                }.accessibilityLabel("Escolher onde tocar")
                Spacer()
                Menu {
                    ForEach([15, 30, 45, 60, 90], id: \.self) { minutes in Button("\(minutes) minutos") { player.sleep(minutes: minutes) } }
                    Button("No fim da música") { player.sleep(minutes: nil); player.sleepAfterSong = true }
                    if player.sleepAt != nil || player.sleepAfterSong { Button("Desligar timer", role: .destructive) { player.sleep(minutes: nil) } }
                } label: { Image(systemName: "moon.zzz").font(.title3).foregroundStyle(player.sleepAt != nil || player.sleepAfterSong ? Color.beige : .white).frame(width: 44, height: 44) }.accessibilityLabel("Timer para dormir")
                Spacer()
                small("list.bullet", face == .queue, "Fila") { face = face == .queue ? .cover : .queue }
            }
        }
    }

    private func small(_ icon: String, _ on: Bool, _ name: String, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(.easeOut(duration: 0.2)) { act() } } label: {
            Image(systemName: icon).font(.title3).foregroundStyle(on ? Color.beige : .white).frame(width: 44, height: 44)
        }.accessibilityLabel(name)
    }

    private var current: Int { lines.lastIndex { $0.at >= 0 && $0.at <= player.position + 0.3 } ?? -1 }

    private var words: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if lines.isEmpty { Text(reading ? "Procurando a letra…" : "Letra não encontrada").foregroundStyle(Color.soft).padding(.top, 80) }
                    ForEach(Array(lines.enumerated()), id: \.offset) { at, line in
                        Text(line.text.isEmpty ? "♪" : line.text).font(.title2.bold())
                            .foregroundStyle(line.at < 0 || at == current ? Color.white : .white.opacity(0.4))
                            .id(at).onTapGesture { if line.at >= 0 { player.seek(line.at) } }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(28)
            }.onChange(of: current) { at in withAnimation { reader.scrollTo(at, anchor: .center) } }
        }
    }

    private var queue: some View {
        List {
            Text("A seguir").font(.title2.bold()).listRowBackground(Color.clear).listRowSeparator(.hidden)
            ForEach(Array(player.upcoming.enumerated()), id: \.offset) { at, track in
                TrackRow(track: track) { player.jump(player.index + 1 + at) }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            }.onDelete { player.remove($0) }.onMove { player.move($0, $1) }
        }.listStyle(.plain).scrollContentBackground(.hidden)
    }
}
