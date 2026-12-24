import SwiftUI

struct HomePage: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var nav: Nav
    @State private var page: Page?
    @State private var chips: [Chip] = []
    @State private var chip: Chip?
    @State private var error: String?
    @State private var turning = false

    private var hello: String {
        switch Calendar.current.component(.hour, from: Date()) { case 5..<12: return "Bom dia"; case 12..<18: return "Boa tarde"; default: return "Boa noite" }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                header
                if store.online, !chips.isEmpty { chipRow }
                if chip == nil, !store.again.isEmpty { again }
                if store.online {
                    if chip == nil { ForEach(Array(store.forYou.shelves.enumerated()), id: \.element.title) { _, shelf in
                        ShelfView(shelf: shelf, list: shelf.title.hasPrefix("Mais tocadas"))
                    } }
                    if let page {
                        ForEach(page.shelves) { ShelfView(shelf: $0) }
                        if page.next != nil { ProgressView().frame(maxWidth: .infinity).onAppear(perform: more) }
                    } else if let error { Failed(text: error) { Task { await load() } } } else { ProgressView().frame(maxWidth: .infinity).padding(40) }
                } else {
                    Text(store.again.isEmpty ? "Sem internet. As músicas que você baixar aparecem aqui." : "Sem internet: só as músicas baixadas aparecem.")
                        .foregroundStyle(Color.soft).padding(.horizontal, 20)
                    if !store.downloads.isEmpty { ShelfView(shelf: Shelf(title: "Baixadas", tracks: store.downloads), list: true) }
                }
            }.padding(.bottom, 170)
        }
        .refreshable { await load(); store.followTaste() }
        .task(id: store.online) { if store.online, page == nil { await load() } }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(hello).foregroundStyle(Color.soft)
            HStack(spacing: 14) {
                Image("Logo").resizable().scaledToFit().frame(width: 54, height: 54).clipShape(RoundedRectangle(cornerRadius: 13))
                (Text("Milly").foregroundColor(.white) + Text("Fy").foregroundColor(.beige)).font(.system(size: 32, weight: .bold))
                Spacer()
                Button { nav.about = true } label: {
                    Image(systemName: "gearshape.fill").foregroundStyle(.white).frame(width: 44, height: 44).background(Color.card, in: Circle())
                }.accessibilityLabel("Configurações")
            }
        }.padding(.horizontal, 20).padding(.top, 12)
    }

    private var chipRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chips, id: \.self) { one in
                    Button {
                        chip = chip == one ? nil : one
                        page = nil
                        Task { await load() }
                    } label: {
                        Text(one.title).font(.subheadline.weight(.medium)).padding(.horizontal, 14).padding(.vertical, 9)
                            .foregroundStyle(chip == one ? Color.onBeige : .white)
                            .background(chip == one ? Color.beige : Color.card, in: Capsule())
                    }
                }
            }.padding(.horizontal, 20)
        }
    }

    private var again: some View {
        VStack(alignment: .leading, spacing: 12) {
            ShelfTitle(title: "Ouvir de novo")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(store.again.prefix(30)) { track in
                        Button { Player.shared.start([track], list: false) } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Cover(address: track.art, corner: 18).frame(width: 150, height: 150)
                                    .overlay(alignment: .bottomTrailing) { PlayDot().padding(8) }
                                Text(track.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                                Text(track.artist).font(.caption).foregroundStyle(Color.soft).lineLimit(1)
                            }.frame(width: 150, alignment: .leading)
                        }.buttonStyle(.plain).contextMenu { TrackMenu(track: track) }
                    }
                }.padding(.horizontal, 20)
            }
        }
    }

    private func load() async {
        error = nil
        let asked = chip
        do {
            let got = try await YouTube.shared.home(params: asked?.params)
            guard asked == chip else { return }
            page = got
            if asked == nil { chips = got.chips.filter { $0.title != "Podcasts" } }
        } catch { if page == nil { self.error = error.localizedDescription } }
    }
    private func more() {
        guard !turning, let next = page?.next else { return }
        turning = true
        let asked = chip
        Task {
            let got = try? await YouTube.shared.home(next: next)
            turning = false
            guard asked == chip else { return }
            let known = Set(page?.shelves.map(\.title) ?? [])
            page?.shelves += (got?.shelves ?? []).filter { !known.contains($0.title) }
            page?.next = got?.next
        }
    }
}

struct NewPage: View {
    @EnvironmentObject private var store: Store
    @State private var shelves: [Shelf] = []
    @State private var error: String?
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                Text("Novidades").font(.largeTitle.bold()).padding(.horizontal, 20).padding(.top, 12)
                if let error, shelves.isEmpty { Failed(text: error) { Task { await load() } } }
                else if shelves.isEmpty { ProgressView().frame(maxWidth: .infinity).padding(40) }
                ForEach(shelves) { ShelfView(shelf: $0) }
            }.padding(.bottom, 170)
        }
        .refreshable { await load() }
        .task(id: store.online) { if shelves.isEmpty { await load() } }
        .toolbar(.hidden, for: .navigationBar)
    }
    private func load() async {
        error = nil
        do { shelves = try await YouTube.shared.newest() } catch { self.error = store.online ? error.localizedDescription : "Sem internet" }
    }
}

struct SearchPage: View {
    @EnvironmentObject private var store: Store
    @State private var text = ""
    @State private var hints: [String] = []
    @State private var songs: [Track] = []
    @State private var tiles: [Tile] = []
    @State private var moods: [Shelf] = []
    @State private var kind: Tile.Kind?
    @State private var done = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                Text("Buscar").font(.largeTitle.bold()).padding(.top, 12)
                field
                if text.isEmpty { start } else if done != text { hintList } else { results }
            }.padding(.horizontal, 20).padding(.bottom, 170)
        }
        .scrollDismissesKeyboard(.immediately)
        .toolbar(.hidden, for: .navigationBar)
        .task(id: store.online) { if moods.isEmpty { moods = (try? await YouTube.shared.moods()) ?? [] } }
        .task(id: text) {
            guard !text.isEmpty, text != done else { return }
            try? await Task.sleep(nanoseconds: 250_000_000)
            if !Task.isCancelled { hints = (try? await YouTube.shared.suggestions(text)) ?? [] }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.soft)
            TextField("Músicas, cantores, álbuns", text: $text).focused($typing).submitLabel(.search)
                .autocorrectionDisabled().onSubmit { search(text) }
            if !text.isEmpty {
                Button { text = ""; done = ""; typing = true } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.soft) }.accessibilityLabel("Limpar")
            }
        }.padding(14).background(Color.card, in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder private var start: some View {
        if !store.searches.isEmpty {
            HStack { Text("Buscas recentes").font(.headline); Spacer(); Button("Limpar") { store.forgetSearches() }.foregroundStyle(Color.beige) }
            ForEach(store.searches.prefix(6), id: \.self) { line($0, "clock") }
        }
        ForEach(moods) { shelf in
            Text(shelf.title).font(.title3.bold()).padding(.top, 6)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(shelf.tiles, id: \.self) { tile in NavigationLink(value: tile) { MoodCard(tile: tile) }.buttonStyle(.plain) }
            }
        }
    }

    private var hintList: some View { ForEach([text] + hints.filter { $0 != text }, id: \.self) { line($0, "magnifyingglass") } }

    private func line(_ words: String, _ icon: String) -> some View {
        Button { search(words) } label: {
            HStack(spacing: 14) { Image(systemName: icon).foregroundStyle(Color.soft); Text(words).foregroundStyle(.white); Spacer() }
                .padding(.vertical, 8).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    @ViewBuilder private var results: some View {
        if busy { ProgressView().frame(maxWidth: .infinity).padding(40) }
        else if let error { Failed(text: error) { search(text) } }
        else {
            HStack(spacing: 8) {
                filter("Músicas", nil); filter("Cantores", .singer); filter("Álbuns", .album); filter("Playlists", .playlist)
            }
            if kind == nil {
                if let top = tiles.first, top.kind == .singer { row(top) }
                ForEach(songs) { song in TrackRow(track: song) { Player.shared.start([song], list: false) } }
                if songs.isEmpty { Text("Nada encontrado").foregroundStyle(Color.soft) }
            } else {
                let some = tiles.filter { $0.kind == kind }
                ForEach(some) { row($0) }
                if some.isEmpty { Text("Nada encontrado").foregroundStyle(Color.soft) }
            }
        }
    }

    private func filter(_ name: String, _ which: Tile.Kind?) -> some View {
        Button { kind = which } label: {
            Text(name).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 12).padding(.vertical, 8)
                .foregroundStyle(kind == which ? Color.onBeige : .white).background(kind == which ? Color.beige : Color.card, in: Capsule())
        }
    }

    private func row(_ tile: Tile) -> some View {
        NavigationLink(value: tile) {
            HStack(spacing: 12) {
                Cover(address: tile.art, round: tile.kind == .singer, corner: 10).frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tile.title).font(.body.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                    Text(tile.subtitle).font(.subheadline).foregroundStyle(Color.soft).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Color.soft)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func search(_ words: String) {
        let words = words.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return }
        text = words; done = words; typing = false; kind = nil; busy = true; error = nil
        store.searched(words)
        Task {
            async let some = YouTube.shared.songs(words)
            async let all = YouTube.shared.everything(words)
            var got: [Track] = [], fault: String?
            do { got = try await some } catch { fault = store.online ? error.localizedDescription : "Sem internet" }
            let rest = (try? await all) ?? []
            guard done == words else { return }
            (songs, tiles, error, busy) = (got, rest, fault, false)
        }
    }
}

/// A record, a list, a singer, or a kind of music.
struct TilePage: View {
    let tile: Tile
    @State private var page: Page?
    @State private var error: String?
    @State private var turning = false
    @EnvironmentObject private var store: Store

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if let page {
                    top(page)
                    ForEach(Array(page.tracks.enumerated()), id: \.element.id) { at, track in
                        TrackRow(track: track, number: tile.kind == .album ? at + 1 : nil) { Player.shared.start(page.tracks, at: at, list: true) }.padding(.horizontal, 20)
                    }
                    if page.next != nil, !page.tracks.isEmpty { ProgressView().frame(maxWidth: .infinity).onAppear(perform: more) }
                    ForEach(page.shelves) { ShelfView(shelf: $0).padding(.top, 8) }
                } else if let error { Failed(text: error) { Task { await load() } } } else { ProgressView().frame(maxWidth: .infinity).padding(60) }
            }.padding(.bottom, 170)
        }
        .background(PawField())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { if page == nil { await load() } }
    }

    @ViewBuilder private func top(_ page: Page) -> some View {
        VStack(spacing: 12) {
            if let art = page.art ?? tile.art { Cover(address: art, round: tile.kind == .singer, corner: 24).frame(width: 220, height: 220) }
            Text(page.title).font(.title.bold()).multilineTextAlignment(.center)
            if !page.subtitle.isEmpty { Text(page.subtitle).font(.subheadline).foregroundStyle(Color.soft).multilineTextAlignment(.center) }
            let songs = page.tracks.isEmpty ? (tile.kind == .singer ? page.shelves.first { !$0.tracks.isEmpty }?.tracks ?? [] : []) : page.tracks
            if !songs.isEmpty { ListButtons(tracks: songs) }
        }.frame(maxWidth: .infinity).padding(.horizontal, 20)
    }

    private func load() async {
        error = nil
        do { page = try await YouTube.shared.open(tile) } catch { self.error = store.online ? error.localizedDescription : "Sem internet" }
    }
    private func more() {
        guard !turning, let next = page?.next else { return }
        turning = true
        Task {
            let got = try? await YouTube.shared.more(next)
            let known = Set(page?.tracks.map(\.id) ?? [])
            let new = (got?.tracks ?? []).filter { !known.contains($0.id) }
            page?.tracks += new
            page?.next = new.isEmpty ? nil : got?.next
            turning = false
        }
    }
}

struct ListButtons: View {
    let tracks: [Track]
    @EnvironmentObject private var store: Store
    var body: some View {
        HStack(spacing: 14) {
            Button { Player.shared.start(tracks, list: true) } label: {
                Label("Tocar", systemImage: "play.fill").font(.headline).foregroundStyle(Color.onBeige).padding(.horizontal, 26).padding(.vertical, 13).background(Color.beige, in: Capsule())
            }
            round("shuffle", "Aleatório") { Player.shared.startShuffled(tracks) }
            let all = tracks.allSatisfy(store.isDownloaded)
            round(all ? "checkmark.circle.fill" : "arrow.down", all ? "Tudo baixado" : "Baixar tudo") { store.download(tracks) }
        }
    }
    private func round(_ icon: String, _ name: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: icon).font(.headline).foregroundStyle(.white).frame(width: 46, height: 46).background(Color.card, in: Circle()) }.accessibilityLabel(name)
    }
}

enum Mine: Hashable { case downloads, liked, recent, list(UUID) }

struct LibraryPage: View {
    @EnvironmentObject private var store: Store
    @State private var naming = false
    @State private var name = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Biblioteca").font(.largeTitle.bold()).padding(.top, 12)
                row(.downloads, "arrow.down.circle.fill", "Baixadas", store.downloads)
                row(.liked, "heart.fill", "Curtidas", store.liked)
                row(.recent, "clock.fill", "Histórico", store.recent)
                HStack {
                    Text("Suas playlists").font(.title2.bold())
                    Spacer()
                    Button { name = ""; naming = true } label: { Label("Nova", systemImage: "plus").font(.headline).foregroundStyle(Color.beige) }
                }.padding(.top, 16)
                if store.lists.isEmpty { Text("Crie uma playlist com o nome que você quiser.").foregroundStyle(Color.soft) }
                ForEach(store.lists) { row(.list($0.id), "music.note.list", $0.name, $0.tracks) }
            }.padding(.horizontal, 20).padding(.bottom, 170)
        }
        .toolbar(.hidden, for: .navigationBar)
        .alert("Nova playlist", isPresented: $naming) {
            TextField("Nome", text: $name)
            Button("Cancelar", role: .cancel) {}
            Button("Criar") { let clean = name.trimmingCharacters(in: .whitespaces); if !clean.isEmpty { store.lists.append(OwnList(name: clean)) } }
        }
    }
    private func row(_ mine: Mine, _ icon: String, _ title: String, _ tracks: [Track]) -> some View {
        NavigationLink(value: mine) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title3).foregroundStyle(Color.beige).frame(width: 52, height: 52).background(Color.card, in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(.white)
                    Text(tracks.count == 1 ? "1 música" : "\(tracks.count) músicas").font(.subheadline).foregroundStyle(Color.soft)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Color.soft)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct MinePage: View {
    let mine: Mine
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var naming = false
    @State private var erasing = false
    @State private var name = ""

    private var own: Int? { if case .list(let id) = mine { return store.lists.firstIndex { $0.id == id } }; return nil }
    private var title: String {
        switch mine { case .downloads: return "Baixadas"; case .liked: return "Curtidas"; case .recent: return "Histórico"; case .list: return own.map { store.lists[$0].name } ?? "" }
    }
    private var tracks: [Track] {
        switch mine { case .downloads: return store.downloads; case .liked: return store.liked; case .recent: return store.recent; case .list: return own.map { store.lists[$0].tracks } ?? [] }
    }

    var body: some View {
        List {
            VStack(spacing: 14) {
                Text(title).font(.title.bold())
                if !tracks.isEmpty { ListButtons(tracks: tracks) } else { Text("Ainda não há músicas aqui.").foregroundStyle(Color.soft) }
            }.frame(maxWidth: .infinity).padding(.vertical, 12).buttonStyle(.borderless).listRowBackground(Color.clear).listRowSeparator(.hidden)
            ForEach(Array(tracks.enumerated()), id: \.element.id) { at, track in
                TrackRow(track: track) { Player.shared.start(tracks, at: at, list: true) }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    .swipeActions {
                        if mine != .recent {
                            Button("Remover", role: .destructive) {
                                switch mine {
                                case .downloads: store.erase(track)
                                case .liked: store.like(track)
                                case .list: if let own { store.lists[own].tracks.removeAll { $0 == track } }
                                case .recent: break
                                }
                            }
                        }
                    }
            }
            .onMove(perform: own.map { at in { from, to in store.lists[at].tracks.move(fromOffsets: from, toOffset: to) } })
            Color.clear.frame(height: 150).listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
        .listStyle(.plain).scrollContentBackground(.hidden).background(PawField())
        .navigationBarTitleDisplayMode(.inline).toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            if own != nil {
                Menu {
                    Button { name = title; naming = true } label: { Label("Mudar o nome", systemImage: "pencil") }
                    Button(role: .destructive) { erasing = true } label: { Label("Apagar playlist", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .alert("Nome da playlist", isPresented: $naming) {
            TextField("Nome", text: $name)
            Button("Cancelar", role: .cancel) {}
            Button("Salvar") { let clean = name.trimmingCharacters(in: .whitespaces); if let own, !clean.isEmpty { store.lists[own].name = clean } }
        }
        .confirmationDialog("Apagar \(title)?", isPresented: $erasing, titleVisibility: .visible) {
            Button("Apagar", role: .destructive) { if let own { store.lists.remove(at: own) }; dismiss() }
        }
    }
}
