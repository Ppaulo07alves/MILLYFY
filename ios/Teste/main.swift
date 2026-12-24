// The engine against the real YouTube: swiftc MillyFy/Core/*.swift Teste/main.swift
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ name: String, _ body: () async throws -> Bool) async {
    do { let ok = try await body(); print(ok ? "certo" : "ERRADO", name); if !ok { bad += 1 } } catch { print("ERRADO", name, error); bad += 1 }
}
let yt = YouTube.shared
await check("contas") { Genres.plays("Tocou 2,4\u{a0}mi vezes") == 2_400_000 && Genres.plays("3:45") == 0 && Genres.plays("Raridade") == 0 }
await check("letra com tempo") { YouTube.timed("[01:02.50] oi") == [LyricLine(at: 62.5, text: "oi")] }
await check("busca") { let s = try await yt.songs("gabriela rocha"); return s.count > 5 && s[0].seconds > 0 && s[0].artist.contains("Gabriela") }
await check("início") { let p = try await yt.home(); return !p.shelves.isEmpty && !p.chips.isEmpty }
await check("cantor") { let p = try await yt.open(Tile(kind: .singer, id: "UCtilVkO8eHizeFSs5s5vvCA", title: "")); return p.title == "Gabriela Rocha" && p.shelves.count > 3 }
await check("fila") { try await yt.radio("SzD79GkKniU").count > 10 }
var way = -1, sound = false
while let s = try? await yt.stream("Z1Y36AY8coU", after: way) {
    way = s.way
    var sent = 0, code = 0
    for from in s.live ? [0] : [0, 1_000_000, max(0, s.bytes - 100_000)] {
        var r = URLRequest(url: s.url)
        r.setValue(s.agent, forHTTPHeaderField: "User-Agent")
        if !s.live { r.setValue("bytes=\(from)-\(from + 99_999)", forHTTPHeaderField: "Range") }
        if let (d, a) = try? await URLSession.shared.data(for: r) { sent += d.count; code = (a as? HTTPURLResponse)?.statusCode ?? 0 }
    }
    print("som, caminho", way, s.live ? "HLS" : "AAC", "de", s.bytes, "recebidos", sent, "código", code, Int(s.seconds), "s")
    if sent > 1000 && code < 300 { sound = true }
}
if way < 0 { do { _ = try await yt.stream("Z1Y36AY8coU") } catch { print("som recusado:", error) } }
await check("som") { sound }
exit(bad == 0 ? 0 : 1)
