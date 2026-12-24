import AVKit
import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static let beige = Color(hex: 0xE3A567)
    static let onBeige = Color(hex: 0x23170A)
    static let card = Color.black.opacity(0.26)
    static let soft = Color.white.opacity(0.68)
}

/// The icon's blue-green with its paws, behind every page; see PawField.kt.
struct PawField: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(hex: 0x13717C), Color(hex: 0x0B3C52)]), startPoint: .zero,
                endPoint: CGPoint(x: size.width, y: size.height)))
            let cell = 104.0, ink = Color(hex: 0x9FE3EA).opacity(0.13)
            for line in 0...Int(size.height / cell) + 1 {
                for column in 0...Int(size.width / cell) + 1 {
                    let seed = Double((line * 7 + column * 13) % 11), side = 24 + seed * 2
                    let x = (Double(column) + Double(line % 2) * 0.5 - 0.15) * cell + seed * 1.5
                    let y = (Double(line) + 0.2) * cell + Double(Int(seed) % 4) * 7
                    var spot = context
                    spot.translateBy(x: x + side / 2, y: y + side / 2)
                    spot.rotate(by: .degrees(-32 + seed * 6.4))
                    spot.translateBy(x: -side / 2, y: -side / 2)
                    spot.scaleBy(x: side / 256, y: side / 256)
                    spot.fill(Self.paw, with: .color(ink))
                }
            }
        }
        .ignoresSafeArea()
    }

    static let paw: Path = {
        var path = Path()
        for (x, y, w, h) in [(35.0, 95.0, 42.0, 54.0), (76, 42, 44, 60), (136, 42, 44, 60), (179, 95, 42, 54)] {
            path.addEllipse(in: CGRect(x: x, y: y, width: w, height: h))
        }
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
        path.move(to: p(128, 120))
        path.addCurve(to: p(202, 196), control1: p(160, 120), control2: p(202, 164))
        path.addCurve(to: p(158, 220), control1: p(202, 222), control2: p(178, 228))
        path.addCurve(to: p(98, 220), control1: p(138, 212), control2: p(118, 212))
        path.addCurve(to: p(54, 196), control1: p(78, 228), control2: p(54, 222))
        path.addCurve(to: p(128, 120), control1: p(54, 164), control2: p(96, 120))
        path.closeSubpath()
        return path
    }()
}

/// Covers, kept on disk so they are there without internet too.
actor Pictures {
    static let shared = Pictures()
    private let held = NSCache<NSString, UIImage>()
    private let session: URLSession = {
        let setup = URLSessionConfiguration.default
        setup.urlCache = URLCache(memoryCapacity: 20 << 20, diskCapacity: 400 << 20)
        setup.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: setup)
    }()
    func image(_ address: String) async -> UIImage? {
        if let image = held.object(forKey: address as NSString) { return image }
        guard let url = URL(string: address), let (data, _) = try? await session.data(from: url), let image = UIImage(data: data) else { return nil }
        held.setObject(image, forKey: address as NSString)
        return image
    }
}

struct Cover: View {
    let address: String?
    var round = false
    var corner = 12.0
    @State private var image: UIImage?

    var body: some View {
        Color.white.opacity(0.08)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() } else { Image(systemName: round ? "person.fill" : "music.note").foregroundStyle(Color.soft) }
            }
            .clipShape(RoundedRectangle(cornerRadius: round ? 999 : corner, style: .continuous))
            .task(id: address) {
                image = nil
                if let address { image = await Pictures.shared.image(address) }
            }
    }
}

struct PlayDot: View {
    var size = 38.0
    var icon = "play.fill"
    var body: some View {
        Image(systemName: icon).font(.system(size: size * 0.4, weight: .bold)).foregroundStyle(Color.onBeige)
            .frame(width: size, height: size).background(Color.beige, in: Circle())
    }
}

struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = UIColor(Color.beige)
        view.prioritizesVideoDevices = false
        return view
    }
    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}

func clock(_ seconds: Double) -> String {
    let all = Int(max(0, seconds.isFinite ? seconds : 0))
    return all >= 3600 ? String(format: "%d:%02d:%02d", all / 3600, all / 60 % 60, all % 60) : String(format: "%d:%02d", all / 60, all % 60)
}

struct Failed: View {
    let text: String
    let again: () -> Void
    var body: some View {
        VStack(spacing: 12) {
            Text(text).multilineTextAlignment(.center).foregroundStyle(Color.soft)
            Button("Tentar de novo", action: again).buttonStyle(.borderedProminent).foregroundStyle(Color.onBeige)
        }.frame(maxWidth: .infinity).padding(40)
    }
}
