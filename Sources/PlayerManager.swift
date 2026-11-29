import Foundation
import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

@MainActor
final class PlayerManager: ObservableObject {
    @Published var currentSong: Song?
    @Published var queue: [Song] = []
    @Published var currentIndex: Int = -1
    @Published var isPlaying: Bool = false
    @Published var isBuffering: Bool = false
    @Published var positionSec: Double = 0
    @Published var durationSec: Double = 0
    @Published var shuffleEnabled: Bool = false
    @Published var repeatMode: RepeatMode = .off
    @Published var starredSongIds: Set<String> = []
    @Published var recentlyPlayed: [Song] = []
    @Published var settings: AppSettings = AppSettings()
    @Published var sleepTimerRemainingSec: Int = 0
    @Published var toastMessage: String?
    @Published var toastPositive: Bool = true

    private var player: AVPlayer = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var radioTask: Task<Void, Never>?
    private var sleepTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var activeClient: SubsonicClient?
    private var currentArtwork: UIImage?

    init() {
        settings = PrefsStore.shared.loadSettings()
        recentlyPlayed = PrefsStore.shared.loadRecentlyPlayed()
        setupAudioSession()
        setupRemoteCommands()
        setupObservers()
    }

    private func setupAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            print("AudioSession error: \(error)")
        }
    }

    private func setupObservers() {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self = self else { return }
                let cur = time.seconds
                if cur.isFinite && cur >= 0 {
                    self.positionSec = cur
                }
                if let item = self.player.currentItem {
                    let dur = item.duration.seconds
                    if dur.isFinite && dur > 0 {
                        self.durationSec = dur
                    }
                    self.isBuffering = (self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate)
                    self.isPlaying = (self.player.timeControlStatus == .playing)
                }
                self.updateNowPlayingInfo()
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleTrackEnded()
            }
        }
    }

    private func setupRemoteCommands() {
        let cmd = MPRemoteCommandCenter.shared()
        cmd.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        cmd.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        cmd.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        cmd.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        cmd.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        cmd.changePlaybackPositionCommand.addTarget { [weak self] event in
            if let e = event as? MPChangePlaybackPositionCommandEvent {
                Task { @MainActor in self?.seek(to: e.positionTime) }
                return .success
            }
            return .commandFailed
        }
    }

    func showToast(_ message: String, positive: Bool = true) {
        toastTask?.cancel()
        toastMessage = message
        toastPositive = positive
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if !Task.isCancelled {
                toastMessage = nil
            }
        }
    }

    func updateSettings(_ newSettings: AppSettings) {
        settings = newSettings
        PrefsStore.shared.saveSettings(newSettings)
    }

    func updateStarredIds(_ ids: Set<String>) {
        starredSongIds = ids
    }

    func reloadForActiveAccount() {
        settings = PrefsStore.shared.loadSettings()
        recentlyPlayed = PrefsStore.shared.loadRecentlyPlayed()
    }

    func seedRecentFromServerIfEmpty(_ songs: [Song]) {
        guard recentlyPlayed.isEmpty, !songs.isEmpty else { return }
        recentlyPlayed = PrefsStore.shared.seedRecentlyPlayedIfEmpty(songs)
    }

    func clearLocalHistory() {
        PrefsStore.shared.clearRecentlyPlayed()
        PrefsStore.shared.clearSearchHistory()
        recentlyPlayed = []
    }

    func resetForAccountSwitch() {
        radioTask?.cancel()
        sleepTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        currentSong = nil
        queue = []
        currentIndex = -1
        isPlaying = false
        isBuffering = false
        positionSec = 0
        durationSec = 0
        starredSongIds = []
        recentlyPlayed = []
        activeClient = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func playQueue(client: SubsonicClient, songs: [Song], startIndex: Int) {
        guard !songs.isEmpty, startIndex >= 0, startIndex < songs.count else { return }
        radioTask?.cancel()
        activeClient = client
        queue = songs
        currentIndex = startIndex
        playTrackAt(startIndex)
    }

    func playSingleWithRadio(client: SubsonicClient, song: Song) {
        playQueue(client: client, songs: [song], startIndex: 0)
        if settings.autoPlaySimilar {
            appendSimilarSongs(client: client, seed: song)
        }
    }

    private func appendSimilarSongs(client: SubsonicClient, seed: Song) {
        radioTask?.cancel()
        radioTask = Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if Task.isCancelled { return }
            let similar = await client.getSimilarSongs(seed: seed, count: 20)
            if Task.isCancelled || similar.isEmpty { return }
            let existingIds = Set(queue.map { $0.id })
            let toAdd = similar.filter { !existingIds.contains($0.id) }
            if !toAdd.isEmpty {
                queue.append(contentsOf: toAdd)
            }
        }
    }

    @discardableResult
    func playNextInQueue(client: SubsonicClient, song: Song) -> Bool {
        if queue.contains(where: { $0.id == song.id }) {
            return false
        }
        if queue.isEmpty || currentSong == nil {
            playQueue(client: client, songs: [song], startIndex: 0)
            return true
        }
        let insertIdx = min(max(0, currentIndex + 1), queue.count)
        queue.insert(song, at: insertIdx)
        return true
    }

    func jumpToQueueIndex(_ index: Int) {
        guard index >= 0, index < queue.count else { return }
        currentIndex = index
        playTrackAt(index)
    }

    func moveQueueItems(from source: IndexSet, to destination: Int) {
        let currentId = currentSong?.id
        queue.move(fromOffsets: source, toOffset: destination)
        if let cid = currentId, let newIdx = queue.firstIndex(where: { $0.id == cid }) {
            currentIndex = newIdx
        }
    }

    func removeQueueAtAndRefill(_ index: Int) {
        guard index >= 0, index < queue.count else { return }
        let removedWasCurrent = (index == currentIndex)
        queue.remove(at: index)

        if queue.isEmpty {
            player.pause()
            currentSong = nil
            currentIndex = -1
            isPlaying = false
            return
        }

        if removedWasCurrent {
            let nextIdx = min(index, queue.count - 1)
            currentIndex = nextIdx
            playTrackAt(nextIdx)
        } else if index < currentIndex {
            currentIndex -= 1
        }

        // Auto-refill 1 similar/random track at bottom
        if let client = activeClient, let seed = currentSong ?? queue.last {
            Task {
                let candidates = await client.getSimilarSongs(seed: seed, count: 8)
                let existingIds = Set(queue.map { $0.id })
                if let replacement = candidates.first(where: { !existingIds.contains($0.id) }) {
                    queue.append(replacement)
                }
            }
        }
    }

    private func playTrackAt(_ index: Int) {
        guard index >= 0, index < queue.count, let client = activeClient else { return }
        let song = queue[index]
        currentSong = song
        durationSec = Double(song.durationSec)
        positionSec = 0
        isBuffering = true

        guard let streamURL = client.getStreamURL(songId: song.id, maxBitRateKbps: settings.maxBitRateKbps) else { return }
        let item = AVPlayerItem(url: streamURL)
        item.preferredForwardBufferDuration = 60.0 // Tempus-style ~1 min ahead buffer
        player.replaceCurrentItem(with: item)
        player.play()
        isPlaying = true

        // Record local history + deferred scrobble
        PrefsStore.shared.addRecentlyPlayed(song)
        recentlyPlayed = PrefsStore.shared.loadRecentlyPlayed()
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if currentSong?.id == song.id {
                await client.scrobble(songId: song.id)
            }
        }

        // Fetch artwork for Lock Screen / Control Center
        currentArtwork = nil
        if let artURL = client.getCoverArtURL(song.coverArtId, size: 500) {
            Task {
                if let (data, _) = try? await URLSession.shared.data(from: artURL),
                   let img = UIImage(data: data),
                   currentSong?.id == song.id {
                    currentArtwork = img
                    updateNowPlayingInfo()
                }
            }
        }
        updateNowPlayingInfo()
    }

    private func handleTrackEnded() {
        if repeatMode == .one {
            seek(to: 0)
            player.play()
            return
        }
        next()
    }

    func togglePlayPause() {
        if isPlaying { pause() } else { resume() }
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlayingInfo()
    }

    func resume() {
        if player.currentItem == nil && currentIndex >= 0 && currentIndex < queue.count {
            playTrackAt(currentIndex)
            return
        }
        player.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, max(durationSec, 1)))
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600))
        positionSec = clamped
        updateNowPlayingInfo()
    }

    func next() {
        guard !queue.isEmpty else { return }
        if shuffleEnabled && queue.count > 1 {
            var nextIdx = Int.random(in: 0..<queue.count)
            if nextIdx == currentIndex { nextIdx = (nextIdx + 1) % queue.count }
            currentIndex = nextIdx
            playTrackAt(nextIdx)
            return
        }
        if currentIndex + 1 < queue.count {
            currentIndex += 1
            playTrackAt(currentIndex)
            if currentIndex >= queue.count - 1, settings.autoPlaySimilar, let client = activeClient, let cur = currentSong {
                appendSimilarSongs(client: client, seed: cur)
            }
        } else if repeatMode == .all {
            currentIndex = 0
            playTrackAt(0)
        } else {
            pause()
        }
    }

    func previous() {
        if positionSec > 3.0 {
            seek(to: 0)
            return
        }
        guard !queue.isEmpty else { return }
        if currentIndex > 0 {
            currentIndex -= 1
            playTrackAt(currentIndex)
        } else if repeatMode == .all {
            currentIndex = queue.count - 1
            playTrackAt(currentIndex)
        } else {
            seek(to: 0)
        }
    }

    func toggleStar(client: SubsonicClient, song: Song) {
        let wasStarred = starredSongIds.contains(song.id)
        if wasStarred {
            starredSongIds.remove(song.id)
        } else {
            starredSongIds.insert(song.id)
        }
        Task {
            if wasStarred {
                await client.unstarSong(songId: song.id)
            } else {
                await client.starSong(songId: song.id)
            }
        }
    }

    func setSleepTimer(minutes: Int) {
        sleepTask?.cancel()
        if minutes <= 0 {
            sleepTimerRemainingSec = 0
            return
        }
        sleepTimerRemainingSec = minutes * 60
        sleepTask = Task {
            while sleepTimerRemainingSec > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                sleepTimerRemainingSec -= 1
            }
            if !Task.isCancelled {
                pause()
            }
        }
    }

    private func updateNowPlayingInfo() {
        guard let song = currentSong else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album.isEmpty ? song.artist : song.album,
            MPMediaItemPropertyPlaybackDuration: durationSec > 0 ? durationSec : Double(song.durationSec),
            MPNowPlayingInfoPropertyElapsedPlaybackTime: positionSec,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let img = currentArtwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
