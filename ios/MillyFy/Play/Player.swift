import AVFoundation
import MediaPlayer
import SwiftUI

@MainActor
final class Player: ObservableObject {
    static let shared = Player()
    enum Repeat: String, Codable { case off, all, one }

    @Published private(set) var queue: [Track] = []
    @Published private(set) var index = 0
    @Published private(set) var playing = false
    @Published private(set) var loading = false
    @Published private(set) var position = 0.0
    @Published private(set) var length = 0.0
    @Published var repeating = Repeat.off { didSet { keep() } }
    @Published private(set) var shuffled = false
    @Published private(set) var output = ""
    @Published private(set) var sleepAt: Date?
    @Published var sleepAfterSong = false

    var track: Track? { queue.indices.contains(index) ? queue[index] : nil }
    var upcoming: [Track] { Array(queue.dropFirst(index + 1)) }

    private struct Held: Codable { var queue: [Track]; var index: Int; var position: Double; var list: Bool; var repeating: Repeat; var anchor: Track? }
    private let engine = AVPlayer()
    private var store: Store { .shared }
    private var fromList = false
    private var anchor: Track?
    private var ordered: [Track] = []
    private var way = -1
    private var wanted = false
    private var turn = 0
    private var extending = false
    private var failures = 0
    private var watches: [NSKeyValueObservation] = []
    private var ends: NSObjectProtocol?
    private var sleeper: Task<Void, Never>?
    private var art: (String, MPMediaItemArtwork)?
    private var readied: String?

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, policy: .longFormAudio)
        engine.automaticallyWaitsToMinimizeStalling = true
        engine.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 2), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time.seconds) }
        }
        watches.append(engine.observe(\.timeControlStatus) { [weak self] _, _ in
            Task { @MainActor in self?.sync() }
        })
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let ended = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.ended.rawValue
            let options = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            MainActor.assumeIsolated {
                if ended, options.contains(.shouldResume) { self?.play() } else if !ended { self?.pause() }
            }
        }
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let lost = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
            MainActor.assumeIsolated {
                if lost { self?.pause() }
                self?.route()
            }
        }
        route()
        commands()
        // The last song, where it was left, and quiet until asked.
        if let held: Held = store.load("queue"), held.queue.indices.contains(held.index) {
            (queue, index, position, fromList, anchor) = (held.queue, held.index, held.position, held.list, held.anchor)
            repeating = held.repeating == .one ? .off : held.repeating
            ordered = queue
            length = track?.seconds ?? 0
            info()
        }
    }

    // MARK: choosing

    /// `list`: the songs come from a list to be followed; otherwise a loose
    /// song, and what follows it is chosen by its singer and kind.
    func start(_ tracks: [Track], at: Int = 0, list: Bool) {
        let playable = store.online ? tracks : tracks.filter(store.isDownloaded)
        guard tracks.indices.contains(at), let first = playable.firstIndex(of: tracks[at]) else {
            store.notice = "Sem internet, só tocam as músicas baixadas"
            return
        }
        fromList = list
        anchor = tracks[at]
        queue = list ? playable : [tracks[at]]
        ordered = queue
        index = list ? first : 0
        shuffled = false
        failures = 0
        load(play: true)
    }

    func startShuffled(_ tracks: [Track]) {
        start(tracks.shuffled(), list: true)
    }

    func jump(_ at: Int) { guard queue.indices.contains(at) else { return }; index = at; load(play: true) }

    func playNext(_ track: Track) {
        guard !queue.isEmpty else { return start([track], list: false) }
        queue.insert(track, at: index + 1); ordered = queue; keep()
        store.notice = "Toca em seguida"
    }
    func enqueue(_ track: Track) {
        guard !queue.isEmpty else { return start([track], list: false) }
        let at = queue.indices.first { $0 > index && queue[$0].smart == true } ?? queue.count
        queue.insert(track, at: at); ordered = queue; keep()
        store.notice = "Adicionada à fila"
    }
    func remove(_ offsets: IndexSet) { queue.remove(atOffsets: IndexSet(offsets.map { $0 + index + 1 })); keep(); extend() }
    func move(_ from: IndexSet, _ to: Int) {
        queue.move(fromOffsets: IndexSet(from.map { $0 + index + 1 }), toOffset: to + index + 1); keep()
    }

    func toggleShuffle() {
        guard let track else { return }
        shuffled.toggle()
        if shuffled {
            ordered = queue
            queue = Array(queue[...index]) + upcoming.shuffled()
        } else {
            let added = queue.filter { !ordered.contains($0) }
            queue = ordered + added
            index = queue.firstIndex(of: track) ?? index
        }
        readied = nil
        keep()
    }
    func turnRepeat() { repeating = repeating == .off ? .all : repeating == .all ? .one : .off }

    // MARK: transport

    func toggle() { playing || wanted ? pause() : play() }

    func play() {
        guard track != nil else { return }
        if engine.currentItem == nil { return load(play: true, from: position) }
        wanted = true
        try? AVAudioSession.sharedInstance().setActive(true)
        engine.play()
        sync()
    }
    func pause() { wanted = false; engine.pause(); sync(); keep() }

    func next() {
        if index + 1 < queue.count { index += 1; load(play: true) }
        else if repeating == .all, fromList { index = 0; load(play: true) }
        else {
            // Nothing after this one yet: ask, and go on to it.
            loading = true
            let mark = turn
            Task {
                await grow()
                guard mark == turn else { return }
                loading = false
                if index + 1 < queue.count { index += 1; load(play: true) } else { pause(); seek(0) }
            }
        }
    }
    func previous() {
        if position > 4 || index == 0 { seek(0) } else { index -= 1; load(play: true) }
    }
    func seek(_ to: Double) {
        position = to
        engine.seek(to: CMTime(seconds: to, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in self?.info() }
        }
    }

    func sleep(minutes: Int?) {
        sleeper?.cancel()
        sleepAfterSong = false
        sleepAt = minutes.map { Date().addingTimeInterval(Double($0) * 60) }
        guard let minutes else { return }
        sleeper = Task {
            try? await Task.sleep(nanoseconds: UInt64(minutes) * 60_000_000_000)
            if !Task.isCancelled { pause(); sleepAt = nil }
        }
    }

    // MARK: loading

    private func load(play: Bool, from: Double = 0, after tried: Int = -1) {
        guard let track else { return }
        turn += 1
        let mark = turn
        engine.pause()
        engine.replaceCurrentItem(with: nil)
        wanted = play
        loading = true
        position = from
        length = track.seconds
        info()
        // The phone may be locked between one song and the next.
        let hold = UIApplication.shared.beginBackgroundTask()
        Task {
            defer { UIApplication.shared.endBackgroundTask(hold) }
            do {
                let item: AVPlayerItem
                if store.isDownloaded(track) {
                    way = 99
                    item = AVPlayerItem(url: store.file(track.id))
                } else {
                    let stream = try await YouTube.shared.stream(track.id, after: tried)
                    guard mark == turn else { return }
                    way = stream.way
                    if stream.seconds > 0 { length = stream.seconds; queue[index].seconds = stream.seconds }
                    item = AVPlayerItem(asset: AVURLAsset(url: stream.url, options: [AVURLAssetHTTPUserAgentKey: stream.agent]))
                }
                guard mark == turn else { return }
                // iOS reads these files as twice as long as they are.
                if length > 0 { item.forwardPlaybackEndTime = CMTime(seconds: length, preferredTimescale: 600) }
                watch(item, mark, from)
                engine.replaceCurrentItem(with: item)
                if from > 0 { await engine.seek(to: CMTime(seconds: from, preferredTimescale: 600)) }
                guard mark == turn else { return }
                if wanted {
                    try? AVAudioSession.sharedInstance().setActive(true)
                    engine.play()
                }
                keep()
                extend()
            } catch {
                guard mark == turn else { return }
                failed(error)
            }
        }
    }

    private func watch(_ item: AVPlayerItem, _ mark: Int, _ from: Double) {
        watches = Array(watches.prefix(1))
        watches.append(item.observe(\.status) { [weak self] item, _ in
            let status = item.status, error = item.error
            Task { @MainActor in
                guard let self, mark == self.turn else { return }
                if status == .readyToPlay {
                    self.failures = 0
                    self.loading = false
                    if let track = self.track, self.wanted { self.store.played(track) }
                    self.sync()
                } else if status == .failed {
                    YouTube.shared.forget(self.track?.id ?? "")
                    if self.way < 99 { self.load(play: self.wanted, from: from, after: self.way) } else { self.failed(error) }
                }
            }
        })
        if let ends { NotificationCenter.default.removeObserver(ends) }
        ends = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.ended() }
        }
    }

    private func ended() {
        if sleepAfterSong { sleepAfterSong = false; pause(); return seek(0) }
        if repeating == .one { seek(0); engine.play(); return }
        next()
    }

    private func failed(_ error: Error?) {
        loading = false
        failures += 1
        store.notice = !store.online ? "Sem internet" : (error?.localizedDescription ?? "Esta música não tocou")
        // One song that will not play must not stop the rest, nor try them all.
        if wanted, failures < 3, store.online || upcoming.contains(where: store.isDownloaded) { next() } else { pause() }
    }

    private func tick(_ now: Double) {
        guard engine.currentItem != nil, !loading, now.isFinite else { return }
        position = length > 0 ? min(now, length) : now
        if Int(now) % 10 == 0 { keep() }
        if length > 0, length - now < 30, let after = upcoming.first, readied != after.id, !store.isDownloaded(after) {
            readied = after.id
            Task { _ = try? await YouTube.shared.stream(after.id) }
        }
    }

    private func sync() {
        playing = engine.timeControlStatus != .paused
        if !loading { wanted = playing }
        info()
    }

    // MARK: what comes next

    private func extend() { if upcoming.count < 3, !(fromList && repeating == .all) { Task { await grow() } } }

    private func grow() async {
        guard !extending, let track else { return }
        extending = true
        defer { extending = false }
        let anchor = fromList ? track : self.anchor ?? track
        guard store.online else {
            let more = store.downloads.filter { !queue.contains($0) }
            let kind = Genres.all.first { $0.sings(anchor) }
            let near = more.filter { $0.mainSinger == anchor.mainSinger || kind?.sings($0) == true }
            queue += (near + more.filter { !near.contains($0) }).prefix(20).map(chosen)
            return keep()
        }
        async let own = YouTube.shared.songs(of: anchor)
        async let close = YouTube.shared.radio(track.id)
        let (bySinger, related) = ((try? await own) ?? [], (try? await close) ?? [])
        let since = queue.firstIndex(of: anchor).map { Array(queue[$0...]) } ?? []
        queue += Taste.next(anchor: anchor, since: since, queued: queue, bySinger: bySinger, related: related).map(chosen)
        keep()
    }
    private func chosen(_ track: Track) -> Track { var track = track; track.smart = true; return track }

    private func keep() {
        guard !queue.isEmpty else { return }
        store.save(Held(queue: queue, index: index, position: position, list: fromList, repeating: repeating, anchor: anchor), "queue")
    }

    // MARK: lock screen, headphones and where it plays

    private func route() {
        let port = AVAudioSession.sharedInstance().currentRoute.outputs.first
        output = port.map { $0.portType == .builtInSpeaker || $0.portType == .builtInReceiver ? "" : $0.portName } ?? ""
    }

    private func commands() {
        let remote = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ act: @escaping @MainActor (MPRemoteCommandEvent) -> Void) {
            command.addTarget { event in Task { @MainActor in act(event) }; return .success }
        }
        on(remote.playCommand) { [weak self] _ in self?.play() }
        on(remote.pauseCommand) { [weak self] _ in self?.pause() }
        on(remote.togglePlayPauseCommand) { [weak self] _ in self?.toggle() }
        on(remote.nextTrackCommand) { [weak self] _ in self?.next() }
        on(remote.previousTrackCommand) { [weak self] _ in self?.previous() }
        on(remote.changePlaybackPositionCommand) { [weak self] event in
            if let event = event as? MPChangePlaybackPositionCommandEvent { self?.seek(event.positionTime) }
        }
    }

    private func info() {
        guard let track else { return }
        var now: [String: Any] = [
            MPMediaItemPropertyTitle: track.title, MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyPlaybackDuration: length, MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: playing && !loading ? 1.0 : 0.0,
        ]
        if let album = track.album { now[MPMediaItemPropertyAlbumTitle] = album }
        if let art, art.0 == track.id { now[MPMediaItemPropertyArtwork] = art.1 } else if let address = track.art {
            Task {
                guard let image = await Pictures.shared.image(address), self.track?.id == track.id, art?.0 != track.id else { return }
                art = (track.id, MPMediaItemArtwork(boundsSize: image.size) { _ in image })
                info()
            }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = now
    }
}
