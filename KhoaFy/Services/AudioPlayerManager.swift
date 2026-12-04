import Foundation
import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

@MainActor
final class AudioPlayerManager: ObservableObject {
    static let shared = AudioPlayerManager()

    @Published var currentSong: Song?
    @Published var queue: [Song] = []
    @Published var currentIndex: Int = -1
    @Published var isPlaying: Bool = false
    @Published var isBuffering: Bool = false
    @Published var positionSec: Double = 0
    @Published var durationSec: Double = 0
    @Published var shuffleEnabled: Bool = false
    @Published var repeatMode: RepeatMode = .off
    @Published var settings: AppSettings = PrefsStore.shared.loadSettings()
    @Published var downloadedSongs: [Song] = PrefsStore.shared.loadDownloadedSongs()
    @Published var downloadingIds: Set<String> = []
    @Published var starredSongIds: Set<String> = []
    @Published var recentlyPlayed: [Song] = PrefsStore.shared.loadRecentlyPlayed()
    @Published var sleepTimerMinutesRemaining: Int = 0
    @Published var currentArtwork: UIImage?
    @Published var dynamicAccentColor: Color = Color(red: 0.15, green: 0.78, blue: 0.85)
    @Published var remotePlayQueue: RemotePlayQueue?

    private var player: AVPlayer = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: Any?
    private var activeClient: SubsonicClient?
    private var radioTask: Task<Void, Never>?
    private var syncSettingsTask: Task<Void, Never>?
    private var sleepTimerTask: Task<Void, Never>?
    private var artworkCache: [String: UIImage] = [:]

    private init() {
        configureAudioSession()
        configureRemoteCommands()
        attachTimeObserver()
    }

    var effectiveBitrateKbps: Int {
        PrefsStore.shared.resolveEffectiveBitRateKbps(settings)
    }

    func attachClient(_ client: SubsonicClient) {
        self.activeClient = client
        Task {
            let starred = await client.getStarred2()
            self.starredSongIds = Set(starred.songs.map { $0.id })
            if settings.syncPlayQueue {
                self.remotePlayQueue = await client.getPlayQueue()
            }
        }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
    }

    private func configureRemoteCommands() {
        let cc = MPRemoteCommandCenter.shared()
        cc.playCommand.isEnabled = true
        cc.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        cc.pauseCommand.isEnabled = true
        cc.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        cc.togglePlayPauseCommand.isEnabled = true
        cc.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        cc.nextTrackCommand.isEnabled = true
        cc.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        cc.previousTrackCommand.isEnabled = true
        cc.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        cc.changePlaybackPositionCommand.isEnabled = true
        cc.changePlaybackPositionCommand.addTarget { [weak self] ev in
            guard let posEv = ev as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: posEv.positionTime) }
            return .success
        }
    }

    private func attachTimeObserver() {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] cmTime in
            Task { @MainActor in
                guard let self = self else { return }
                let sec = cmTime.seconds
                if sec.isFinite && sec >= 0 { self.positionSec = sec }
                if let item = self.player.currentItem {
                    let dur = item.duration.seconds
                    if dur.isFinite && dur > 0 {
                        self.durationSec = dur
                    } else if let s = self.currentSong, s.durationSec > 0 {
                        self.durationSec = Double(s.durationSec)
                    }
                    self.isBuffering = item.isPlaybackBufferEmpty && self.isPlaying
                }
                self.isPlaying = (self.player.timeControlStatus == .playing)
                self.updateNowPlayingInfo()
            }
        }
    }

    // MARK: - Playback
    func playQueue(client: SubsonicClient, songs: [Song], startIndex: Int, startPosSec: Double = 0) {
        guard !songs.isEmpty else { return }
        activeClient = client
        let safeIdx = max(0, min(startIndex, songs.count - 1))
        queue = songs
        currentIndex = safeIdx
        loadAndPlayCurrent(startPosSec: startPosSec)
        if songs.count == 1 && settings.autoPlaySimilar {
            appendSimilarSongsFor(client: client, seed: songs[safeIdx])
        }
    }

    func playSingleWithRadio(client: SubsonicClient, song: Song, forceRadio: Bool = false) {
        radioTask?.cancel()
        activeClient = client
        queue = [song]
        currentIndex = 0
        loadAndPlayCurrent(startPosSec: 0)
        if forceRadio || settings.autoPlaySimilar {
            appendSimilarSongsFor(client: client, seed: song)
        }
    }

    private func appendSimilarSongsFor(client: SubsonicClient, seed: Song) {
        radioTask?.cancel()
        radioTask = Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            let similar = await client.getSimilarSongs(seed: seed, count: 25)
            guard !Task.isCancelled, !similar.isEmpty else { return }
            guard currentSong?.id == seed.id || queue.contains(where: { $0.id == seed.id }) else { return }
            var existing = Set(queue.map { $0.id })
            let toAdd = similar.filter { existing.insert($0.id).inserted }
            if !toAdd.isEmpty {
                queue.append(contentsOf: toAdd)
            }
        }
    }

    private func loadAndPlayCurrent(startPosSec: Double = 0) {
        guard let client = activeClient, queue.indices.contains(currentIndex) else { return }
        let song = queue[currentIndex]
        currentSong = song
        positionSec = startPosSec
        durationSec = Double(max(1, song.durationSec))
        isBuffering = true

        PrefsStore.shared.recordRecentlyPlayed(song)
        recentlyPlayed = PrefsStore.shared.loadRecentlyPlayed()

        let url: URL?
        let localFile = offlineFileURL(for: song.id)
        if FileManager.default.fileExists(atPath: localFile.path) {
            url = localFile
        } else {
            url = client.streamURL(songId: song.id, maxBitRateKbps: effectiveBitrateKbps)
        }
        guard let streamUrl = url else { return }

        if let obs = endObserver {
            NotificationCenter.default.removeObserver(obs)
            endObserver = nil
        }

        let item = AVPlayerItem(url: streamUrl)
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleTrackFinished() }
        }

        player.replaceCurrentItem(with: item)
        if startPosSec > 1 {
            player.seek(to: CMTime(seconds: startPosSec, preferredTimescale: 600))
        }
        if settings.crossfadeSeconds > 0 {
            player.volume = 0.05
            player.play()
            fadeVolumeIn(duration: Double(min(settings.crossfadeSeconds, 4)))
        } else {
            player.volume = 1.0
            player.play()
        }
        isPlaying = true
        loadArtwork(for: song, client: client)
        updateNowPlayingInfo()

        if settings.syncPlayQueue {
            let ids = queue.map { $0.id }
            let curId = song.id
            Task { await client.savePlayQueue(songIds: ids, currentId: curId, positionMs: Int(startPosSec * 1000)) }
        }
    }

    private func fadeVolumeIn(duration: Double) {
        let steps = 12
        let stepNs = UInt64((duration / Double(steps)) * 1_000_000_000)
        Task {
            for i in 1...steps {
                try? await Task.sleep(nanoseconds: stepNs)
                player.volume = Float(i) / Float(steps)
            }
            player.volume = 1.0
        }
    }

    private func handleTrackFinished() {
        if repeatMode == .one {
            seek(to: 0)
            play()
            return
        }
        if currentIndex + 1 < queue.count {
            currentIndex += 1
            loadAndPlayCurrent()
            if currentIndex >= queue.count - 1, settings.autoPlaySimilar, let c = activeClient, let s = currentSong {
                appendSimilarSongsFor(client: c, seed: s)
            }
        } else if repeatMode == .all && !queue.isEmpty {
            currentIndex = 0
            loadAndPlayCurrent()
        } else {
            isPlaying = false
        }
    }

    func play() {
        player.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlayingInfo()
    }

    func togglePlayPause() {
        if isPlaying { pause() } else { play() }
    }

    func next() {
        guard !queue.isEmpty else { return }
        if shuffleEnabled && queue.count > 1 {
            var nextIdx = Int.random(in: 0..<queue.count)
            if nextIdx == currentIndex { nextIdx = (currentIndex + 1) % queue.count }
            currentIndex = nextIdx
            loadAndPlayCurrent()
            return
        }
        if currentIndex + 1 < queue.count {
            currentIndex += 1
            loadAndPlayCurrent()
        } else if repeatMode == .all {
            currentIndex = 0
            loadAndPlayCurrent()
        }
    }

    func previous() {
        if positionSec > 3.5 {
            seek(to: 0)
            return
        }
        if currentIndex > 0 {
            currentIndex -= 1
            loadAndPlayCurrent()
        } else {
            seek(to: 0)
        }
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, max(1, durationSec)))
        positionSec = clamped
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600))
        updateNowPlayingInfo()
    }

    func jumpToQueueIndex(_ idx: Int) {
        guard queue.indices.contains(idx) else { return }
        currentIndex = idx
        loadAndPlayCurrent()
    }

    func toggleShuffle() { shuffleEnabled.toggle() }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    // MARK: - Smart Play Next Promotion (v1.8.1)
    func playNextInQueue(client: SubsonicClient, song: Song) -> PlayNextResult {
        if queue.isEmpty || currentSong == nil {
            playQueue(client: client, songs: [song], startIndex: 0)
            return .added
        }
        if let existingIdx = queue.firstIndex(where: { $0.id == song.id }) {
            if existingIdx == currentIndex || existingIdx == currentIndex + 1 {
                return .alreadyNext
            }
            let targetIdx = existingIdx > currentIndex ? min(currentIndex + 1, queue.count - 1) : max(0, currentIndex)
            moveQueueItem(from: existingIdx, to: targetIdx)
            return .movedNext
        }
        let insertIdx = min(currentIndex + 1, queue.count)
        queue.insert(song, at: insertIdx)
        return .added
    }

    func addToQueueEnd(client: SubsonicClient, song: Song) -> Bool {
        if queue.contains(where: { $0.id == song.id }) { return false }
        if queue.isEmpty || currentSong == nil {
            playQueue(client: client, songs: [song], startIndex: 0)
            return true
        }
        queue.append(song)
        return true
    }

    func moveQueueItem(from: Int, to: Int) {
        guard queue.indices.contains(from), queue.indices.contains(to), from != to else { return }
        let moved = queue.remove(at: from)
        queue.insert(moved, at: to)
        if currentIndex == from {
            currentIndex = to
        } else if from < currentIndex && to >= currentIndex {
            currentIndex -= 1
        } else if from > currentIndex && to <= currentIndex {
            currentIndex += 1
        }
    }

    func removeQueueItem(at index: Int) {
        guard queue.indices.contains(index) else { return }
        if index == currentIndex {
            queue.remove(at: index)
            if queue.isEmpty {
                stopAndClear()
            } else {
                currentIndex = min(index, queue.count - 1)
                loadAndPlayCurrent()
            }
        } else {
            queue.remove(at: index)
            if index < currentIndex { currentIndex -= 1 }
        }
    }

    func toggleStar(client: SubsonicClient, song: Song) {
        let wasStarred = starredSongIds.contains(song.id)
        if wasStarred { starredSongIds.remove(song.id) } else { starredSongIds.insert(song.id) }
        Task {
            if wasStarred { _ = await client.unstarSong(song.id) }
            else { _ = await client.starSong(song.id) }
        }
    }

    func setSleepTimer(minutes: Int) {
        sleepTimerTask?.cancel()
        sleepTimerMinutesRemaining = minutes
        guard minutes > 0 else { return }
        sleepTimerTask = Task {
            var remaining = minutes
            while remaining > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                remaining -= 1
                self.sleepTimerMinutesRemaining = remaining
            }
            if !Task.isCancelled {
                self.pause()
                self.sleepTimerMinutesRemaining = 0
            }
        }
    }

    // MARK: - Offline Download & Disk Cache
    private func offlineDir() -> URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("KhoaFyOffline", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func offlineFileURL(for songId: String) -> URL {
        let safe = songId.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        return offlineDir().appendingPathComponent("\(safe).audio")
    }

    func cacheSizeMB() -> Double {
        let dir = offlineDir()
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        let total = files.reduce(0) { acc, url in
            acc + ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return Double(total) / (1024.0 * 1024.0)
    }

    func downloadSong(client: SubsonicClient, song: Song) async -> Bool {
        guard !downloadingIds.contains(song.id) else { return false }
        guard let url = client.streamURL(songId: song.id, maxBitRateKbps: effectiveBitrateKbps) else { return false }
        downloadingIds.insert(song.id)
        defer { downloadingIds.remove(song.id) }
        do {
            let (tmpUrl, _) = try await URLSession.shared.download(from: url)
            let dest = offlineFileURL(for: song.id)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: tmpUrl, to: dest)
            PrefsStore.shared.saveDownloadedSong(song)
            downloadedSongs = PrefsStore.shared.loadDownloadedSongs()
            return true
        } catch {
            return false
        }
    }

    func downloadAll(client: SubsonicClient, songs: [Song]) {
        Task {
            let existing = Set(downloadedSongs.map { $0.id })
            for s in songs where !existing.contains(s.id) {
                _ = await downloadSong(client: client, song: s)
            }
        }
    }

    func removeDownloadedSong(_ songId: String) {
        try? FileManager.default.removeItem(at: offlineFileURL(for: songId))
        PrefsStore.shared.removeDownloadedSong(songId)
        downloadedSongs = PrefsStore.shared.loadDownloadedSongs()
    }

    func clearCache() {
        let dir = offlineDir()
        if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for f in files { try? FileManager.default.removeItem(at: f) }
        }
        PrefsStore.shared.clearDownloadedSongs()
        downloadedSongs = []
    }

    // MARK: - Settings + K36 Cloud Sync
    func updateSettings(_ newSettings: AppSettings, pushToServer: Bool = true) {
        settings = newSettings
        PrefsStore.shared.saveSettings(newSettings)
        if pushToServer, let client = activeClient {
            syncSettingsTask?.cancel()
            syncSettingsTask = Task {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled else { return }
                let json = PrefsStore.shared.exportSettingsJson(newSettings)
                _ = await client.saveUserSettingsToServer(json)
            }
        }
    }

    func backupSettingsToServer(client: SubsonicClient) async -> Result<Void, Error> {
        let json = PrefsStore.shared.exportSettingsJson(settings)
        return await client.saveUserSettingsToServer(json)
    }

    func restoreSettingsFromServer(client: SubsonicClient, onlyIfFreshInstall: Bool = false) async -> Result<Bool, Error> {
        if onlyIfFreshInstall && PrefsStore.shared.hasSavedSettings() {
            return .success(false)
        }
        let res = await client.loadUserSettingsFromServer()
        switch res {
        case .failure(let err):
            return .failure(err)
        case .success(let raw):
            guard let rawJson = raw, let restored = PrefsStore.shared.importSettingsJson(rawJson, fallback: settings) else {
                return .success(false)
            }
            updateSettings(restored, pushToServer: false)
            return .success(true)
        }
    }

    func resumeRemotePlayQueue(client: SubsonicClient) {
        guard let rq = remotePlayQueue else { return }
        let idx = rq.songs.firstIndex(where: { $0.id == rq.currentId }) ?? 0
        playQueue(client: client, songs: rq.songs, startIndex: idx, startPosSec: Double(rq.positionMs) / 1000.0)
        remotePlayQueue = nil
    }

    func stopAndClear() {
        radioTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        currentSong = nil
        queue = []
        currentIndex = -1
        isPlaying = false
        positionSec = 0
        durationSec = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: - Artwork & Dynamic Accent Color + Lock Screen Metadata
    private func loadArtwork(for song: Song, client: SubsonicClient) {
        guard let cid = song.coverArtId, let url = client.coverArtURL(id: cid, size: 400) else {
            currentArtwork = nil
            return
        }
        if let cached = artworkCache[cid] {
            currentArtwork = cached
            applyDynamicColor(from: cached)
            updateNowPlayingInfo()
            return
        }
        Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let img = UIImage(data: data) else { return }
            artworkCache[cid] = img
            if currentSong?.id == song.id {
                currentArtwork = img
                applyDynamicColor(from: img)
                updateNowPlayingInfo()
            }
        }
    }

    private func applyDynamicColor(from image: UIImage) {
        guard settings.themeId == "cover_art" else { return }
        guard let cgImage = image.cgImage else { return }
        let width = 12
        let height = 12
        var raw = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &raw,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var rSum: Double = 0, gSum: Double = 0, bSum: Double = 0, count: Double = 0
        // Skip top 25% so bright red YTM corner badges never pollute the color
        for y in 3..<height {
            for x in 0..<width {
                let idx = (y * width + x) * 4
                let r = Double(raw[idx]) / 255.0
                let g = Double(raw[idx + 1]) / 255.0
                let b = Double(raw[idx + 2]) / 255.0
                let luma = 0.299 * r + 0.587 * g + 0.114 * b
                if luma > 0.12 && luma < 0.90 {
                    rSum += r; gSum += g; bSum += b; count += 1
                }
            }
        }
        guard count > 0 else { return }
        let avgR = min(1.0, max(0.28, (rSum / count) * 1.18))
        let avgG = min(1.0, max(0.28, (gSum / count) * 1.18))
        let avgB = min(1.0, max(0.28, (bSum / count) * 1.18))
        withAnimation(.easeInOut(duration: 0.45)) {
            dynamicAccentColor = Color(red: avgR, green: avgG, blue: avgB)
        }
    }

    private func updateNowPlayingInfo() {
        guard let song = currentSong else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album.isEmpty ? song.artist : song.album,
            MPMediaItemPropertyPlaybackDuration: durationSec,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: positionSec,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let img = currentArtwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
