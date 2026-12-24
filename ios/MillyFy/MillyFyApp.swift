import SwiftUI

/// Where the listener is, and what is open over it.
@MainActor
final class Nav: ObservableObject {
    enum Tab: CaseIterable { case home, new, library, search }
    @Published var tab = Tab.home
    @Published var paths: [Tab: NavigationPath] = [:]
    @Published var playing = false
    @Published var about = false
    @Published var adding: Track?

    func open(_ tile: Tile) {
        playing = false
        paths[tab, default: NavigationPath()].append(tile)
    }
    func path(_ tab: Tab) -> Binding<NavigationPath> {
        Binding(get: { self.paths[tab] ?? NavigationPath() }, set: { self.paths[tab] = $0 })
    }
}

@main
struct MillyFyApp: App {
    @StateObject private var store = Store.shared
    @StateObject private var player = Player.shared
    @StateObject private var updates = Updates.shared
    @StateObject private var nav = Nav()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Root()
                .environmentObject(store).environmentObject(player).environmentObject(updates).environmentObject(nav)
                .tint(.beige).preferredColorScheme(.dark)
                .task { await rehearse() }
                .onChange(of: phase) { now in if now == .active { updates.check(); store.followTaste() } }
        }
    }
}

private extension MillyFyApp {
    /// On the build machine's simulator only: goes to a page and plays, for its pictures.
    func rehearse() async {
        #if targetEnvironment(simulator)
        let asked = UserDefaults.standard
        switch asked.string(forKey: "aba") { case "novidades": nav.tab = .new; case "biblioteca": nav.tab = .library; case "buscar": nav.tab = .search; default: break }
        if let singer = asked.string(forKey: "cantor") { nav.open(Tile(kind: .singer, id: singer, title: "")) }
        guard let words = asked.string(forKey: "tocar"), let song = try? await YouTube.shared.songs(words).first else { return }
        player.start([song], list: false)
        nav.playing = asked.bool(forKey: "tela")
        if asked.bool(forKey: "baixar") { store.download([song]) }
        for _ in 0..<12 {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            print("ENSAIO", song.title, "tocando", player.playing, "em", Int(player.position), "de", Int(player.length), "fila", player.upcoming.count, "baixadas", store.downloads.count, store.notice ?? "")
        }
        #endif
    }
}

struct Root: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var updates: Updates
    @EnvironmentObject private var nav: Nav

    var body: some View {
        ZStack(alignment: .bottom) {
            ForEach(Nav.Tab.allCases, id: \.self) { tab in
                NavigationStack(path: nav.path(tab)) {
                    page(tab).background(PawField())
                        .navigationDestination(for: Tile.self) { TilePage(tile: $0) }
                        .navigationDestination(for: Mine.self) { MinePage(mine: $0) }
                }
                .opacity(nav.tab == tab ? 1 : 0).allowsHitTesting(nav.tab == tab).accessibilityHidden(nav.tab != tab)
            }
            VStack(spacing: 8) { MiniPlayer(); bar }
        }
        .overlay(alignment: .top) { notice }
        .foregroundStyle(.white)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .sheet(isPresented: $nav.playing) { over(NowPlaying()) }
        .sheet(isPresented: $nav.about) { over(About()) }
        .sheet(item: $nav.adding) { track in over(AddTo(track: track)).presentationDetents([.medium, .large]) }
        .alert("Nova versão \(updates.newer?.number ?? "")", isPresented: $updates.shown) {
            Button("Agora não", role: .cancel) {}
            Button("Atualizar") { updates.install() }
        } message: { Text(updates.newer?.notes ?? "") }
    }

    private func over<V: View>(_ view: V) -> some View {
        view.environmentObject(store).environmentObject(Player.shared).environmentObject(updates).environmentObject(nav)
            .tint(.beige).preferredColorScheme(.dark)
    }

    @ViewBuilder private func page(_ tab: Nav.Tab) -> some View {
        switch tab { case .home: HomePage(); case .new: NewPage(); case .library: LibraryPage(); case .search: SearchPage() }
    }

    private var bar: some View {
        HStack(spacing: 0) {
            item(.home, "Início", "house.fill"); item(.new, "Novidades", "square.grid.2x2.fill")
            item(.library, "Biblioteca", "music.note"); item(.search, "Buscar", "magnifyingglass")
        }
        .padding(5).background(Color(hex: 0x072A3A).opacity(0.97), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18))).padding(.horizontal, 12).padding(.bottom, 4)
    }

    private func item(_ tab: Nav.Tab, _ name: String, _ icon: String) -> some View {
        let on = nav.tab == tab
        return Button { if on { nav.paths[tab] = NavigationPath() } else { nav.tab = tab } } label: {
            VStack(spacing: 3) { Image(systemName: icon).font(.system(size: 18, weight: .semibold)); Text(name).font(.caption2.weight(.medium)) }
                .foregroundStyle(on ? Color.beige : .white).frame(maxWidth: .infinity).padding(.vertical, 8)
                .background(on ? Color.white.opacity(0.12) : .clear, in: Capsule())
        }.buttonStyle(.plain)
    }

    @ViewBuilder private var notice: some View {
        if let text = store.notice {
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Color.onBeige).padding(.horizontal, 18).padding(.vertical, 11)
                .background(Color.beige, in: Capsule()).padding(.horizontal, 20).padding(.top, 6)
                .task(id: text) { try? await Task.sleep(nanoseconds: 2_500_000_000); if !Task.isCancelled { store.notice = nil } }
        }
    }
}

struct AddTo: View {
    let track: Track
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    var body: some View {
        NavigationStack {
            List {
                Section("Nova playlist") {
                    HStack {
                        TextField("Nome da playlist", text: $name)
                        Button("Criar") {
                            let list = OwnList(name: name.trimmingCharacters(in: .whitespaces))
                            store.lists.append(list); store.add(track, to: list.id); dismiss()
                        }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                if !store.lists.isEmpty {
                    Section("Suas playlists") { ForEach(store.lists) { list in Button(list.name) { store.add(track, to: list.id); dismiss() }.foregroundStyle(.white) } }
                }
            }.navigationTitle("Adicionar a").navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct About: View {
    @EnvironmentObject private var updates: Updates
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image("Logo").resizable().scaledToFit().frame(width: 60, height: 60).clipShape(RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading) { Text("MillyFy").font(.title2.bold()); Text("Versão \(updates.current)").foregroundStyle(Color.soft) }
                    }
                }
                Section("Atualizações") {
                    Button("Procurar atualizações") { updates.check(asked: true) }
                    if !updates.status.isEmpty { Text(updates.status).foregroundStyle(Color.soft) }
                    if updates.newer != nil { Button("Atualizar agora") { updates.install() } }
                }
                Section { Link("Código-fonte (GPL-3.0)", destination: URL(string: "https://github.com/Ppaulo07alves/MILLYFY")!) }
            }
            .navigationTitle("Sobre").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fechar") { dismiss() } }
        }
    }
}
