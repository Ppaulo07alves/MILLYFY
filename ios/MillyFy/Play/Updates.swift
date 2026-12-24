import SwiftUI

/// Looks for a newer version each time the app is opened. iOS lets no app
/// install itself, so the button hands over to the shop it was installed with.
@MainActor
final class Updates: ObservableObject {
    static let shared = Updates()
    static let source = "https://raw.githubusercontent.com/Ppaulo07alves/MILLYFY/main/ios/loja.json"

    struct Version: Equatable { var number: String; var notes: String; var file: URL }
    @Published private(set) var newer: Version?
    @Published private(set) var status = ""
    @Published var shown = false
    private var last = Date.distantPast

    var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    func check(asked: Bool = false) {
        guard asked || Date().timeIntervalSince(last) > 600 else { return }
        last = Date()
        if asked { status = "Procurando…" }
        Task {
            var request = URLRequest(url: URL(string: Self.source)!)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            guard let (data, _) = try? await URLSession.shared.data(for: request),
                  let page = try? JSONSerialization.jsonObject(with: data) else {
                if asked { status = "Não deu para procurar agora" }
                return
            }
            let top = J(page).apps[0].versions[0]
            guard let number = top.version.string, let file = top.downloadURL.string.flatMap(URL.init(string:)),
                  number.compare(current, options: .numeric) == .orderedDescending else {
                status = asked ? "Você já está na versão mais nova" : ""
                return
            }
            newer = Version(number: number, notes: top.localizedDescription.string ?? "", file: file)
            status = "Versão \(number) disponível"
            shown = true
        }
    }

    func install() {
        guard let newer else { return }
        shown = false
        let shops = ["sidestore://install?url=", "altstore://install?url="]
        func open(_ rest: ArraySlice<String>) {
            guard let shop = rest.first else { UIApplication.shared.open(newer.file); return }
            guard let url = URL(string: shop + newer.file.absoluteString) else { return }
            UIApplication.shared.open(url) { done in if !done { open(rest.dropFirst()) } }
        }
        open(shops[...])
    }
}
