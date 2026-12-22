import AVFoundation
import MediaPlayer
import SwiftUI

@MainActor
final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var current: Track?
    @Published private(set) var playing = false
    @Published private(set) var position: Double = 0
    @Published private(set) var queue: [Track] = []
    @Published var repeatAll = false
    @Published var problem: String?
    private let session = AVAudioSession.sharedInstance()
    private var audio: AVAudioPlayer?
    private var timer: Timer?
    private var resumeAfterInterruption = false
    private let store: Store

    init(store: Store) {
        self.store = store
        super.init()
        let center = MPRemoteCommandCenter.shared()
        bind(center.playCommand) { $0.resume() }
        bind(center.pauseCommand) { $0.pause() }
        bind(center.togglePlayPauseCommand) { $0.toggle() }
        bind(center.nextTrackCommand) { $0.next() }
        bind(center.previousTrackCommand) { $0.previous() }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let seek = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let value = seek.positionTime
            Task { @MainActor in self?.seek(value) }
            return .success
        }
        center.changePlaybackPositionCommand.isEnabled = true
        NotificationCenter.default.addObserver(self, selector: #selector(interruption),
            name: AVAudioSession.interruptionNotification, object: session)
        NotificationCenter.default.addObserver(self, selector: #selector(route),
            name: AVAudioSession.routeChangeNotification, object: session)
    }

    private func bind(_ command: MPRemoteCommand, perform: @escaping @MainActor (Player) -> Void) {
        command.isEnabled = true
        command.addTarget { [weak self] _ in
            Task { @MainActor in if let self { perform(self) } }
            return .success
        }
    }

    func play(_ track: Track, in tracks: [Track]) {
        queue = tracks
        audio?.stop()
        playing = false
        audio = nil
        current = track
        position = 0
        do {
            audio = try AVAudioPlayer(contentsOf: store.location(track))
            audio?.delegate = self
            resume()
        } catch { failed(error) }
    }

    func toggle() { if playing { pause() } else { resume() } }

    func resume() {
        guard !playing, let audio else { return }
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            if audio.currentTime >= audio.duration { audio.currentTime = 0 }
            guard audio.play() else { throw LibraryError.badAudio }
            playing = true
            position = audio.currentTime
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    if let self, self.playing { self.position = self.audio?.currentTime ?? 0 }
                }
            }
            publish()
        } catch { failed(error) }
    }

    func pause(deactivate: Bool = true) {
        resumeAfterInterruption = false
        audio?.pause()
        playing = false
        timer?.invalidate()
        timer = nil
        position = audio?.currentTime ?? 0
        publish()
        if deactivate { try? session.setActive(false, options: .notifyOthersOnDeactivation) }
    }

    func seek(_ time: Double) {
        guard let audio else { return }
        position = min(max(time, 0), audio.duration)
        audio.currentTime = position
        publish()
    }

    private var offset: Int? { queue.firstIndex { $0.id == current?.id } }

    func previous() {
        guard let i = offset else { return }
        if position > 3 || i == 0 { seek(0) }
        else { play(queue[i - 1], in: queue) }
    }

    func next() {
        guard let i = offset else { return }
        if i + 1 < queue.count { play(queue[i + 1], in: queue) }
        else if repeatAll, let first = queue.first { play(first, in: queue) }
        else { pause(); seek(0) }
    }

    func forget(_ track: Track) {
        queue.removeAll { $0.id == track.id }
        if current?.id == track.id { clear() }
    }

    private func clear() {
        pause()
        current = nil
        queue = []
        position = 0
        audio = nil
        publish()
    }

    private func failed(_ error: Error) {
        clear()
        problem = error.localizedDescription
    }

    private func publish() {
        let center = MPNowPlayingInfoCenter.default()
        guard let track = current else { center.nowPlayingInfo = nil; return }
        center.nowPlayingInfo = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyPlaybackDuration: track.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard self.audio === player else { return }
            if flag { self.next() } else { self.failed(LibraryError.badAudio) }
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            if self.audio === player { self.failed(error ?? LibraryError.badAudio) }
        }
    }

    @objc nonisolated private func interruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let kind = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        Task { @MainActor in
            if kind == .began {
                let wasPlaying = playing
                pause(deactivate: false)
                resumeAfterInterruption = wasPlaying
            } else {
                let canResume = resumeAfterInterruption
                resumeAfterInterruption = false
                if canResume && AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
                    resume()
                }
            }
        }
    }

    @objc nonisolated private func route(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              raw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
        Task { @MainActor in self.pause() }
    }
}
