import SwiftUI

struct NowPlayingView: View {
    @ObservedObject var player: AudioPlayerManager
    let client: SubsonicClient
    let str: AppStrings
    let accent: Color
    let onClose: () -> Void
    let onAddToPlaylist: (Song) -> Void
    let onShowToast: (String, Bool) -> Void

    @State private var showLyrics = false
    @State private var lyrics: [LyricLine] = []
    @State private var loadingLyrics = false
    @State private var showQueueSheet = false
    @State private var showAlbumSheet = false
    @State private var showSleepSheet = false

    var body: some View {
        let song = player.currentSong
        ZStack {
            LinearGradient(
                colors: [accent.opacity(0.42), KhoaFyColors.bg, Color.black],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 16) {
                // Top bar
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "chevron.down")
                            .font(.title3.weight(.semibold))
                            .foregroundColor(KhoaFyColors.textPrimary)
                            .frame(width: 38, height: 38)
                    }
                    Spacer()
                    if let s = song {
                        AudioQualityBadgeView(song: s, maxBitRate: player.effectiveBitrateKbps, accent: accent)
                    }
                    Spacer()
                    HStack(spacing: 10) {
                        Button(action: { showSleepSheet = true }) {
                            Image(systemName: player.sleepTimerMinutesRemaining > 0 ? "moon.zzz.fill" : "moon.fill")
                                .font(.system(size: 17))
                                .foregroundColor(player.sleepTimerMinutesRemaining > 0 ? accent : KhoaFyColors.textPrimary)
                        }
                        AirPlayPickerButton(tintColor: .white)
                            .frame(width: 28, height: 28)
                    }
                }
                .padding(.horizontal, 16)

                // Cover Art OR Synced Lyrics
                if showLyrics {
                    lyricsPanel
                } else {
                    CoverArtView(
                        url: client.coverArtURL(id: song?.coverArtId, size: 600),
                        size: min(UIScreen.main.bounds.width - 56, 330),
                        cornerRadius: 18
                    )
                    .shadow(color: .black.opacity(0.45), radius: 22, y: 12)
                    .padding(.vertical, 8)
                }

                // Title, Artist, Quick Actions
                if let s = song {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s.title)
                                .font(.title3.weight(.bold))
                                .foregroundColor(KhoaFyColors.textPrimary)
                                .lineLimit(1)
                            Text(s.artist)
                                .font(.subheadline)
                                .foregroundColor(KhoaFyColors.textSecondary)
                                .lineLimit(1)
                        }
                        .onTapGesture { showAlbumSheet = true }
                        Spacer()
                        Button(action: { onAddToPlaylist(s) }) {
                            Image(systemName: "text.badge.plus")
                                .font(.title3)
                                .foregroundColor(KhoaFyColors.textPrimary)
                                .frame(width: 36, height: 36)
                        }
                        Button(action: { player.toggleStar(client: client, song: s) }) {
                            let starred = player.starredSongIds.contains(s.id)
                            Image(systemName: starred ? "heart.fill" : "heart")
                                .font(.title3)
                                .foregroundColor(starred ? accent : KhoaFyColors.textPrimary)
                                .frame(width: 36, height: 36)
                        }
                    }
                    .padding(.horizontal, 24)
                }

                // Seek Bar
                VStack(spacing: 4) {
                    let prog = player.durationSec > 0 ? (player.positionSec / player.durationSec) : 0
                    WaveformSeekBarView(
                        progress: prog,
                        accent: accent,
                        useWaveform: player.settings.waveformSeekBar
                    ) { pct in
                        player.seek(to: pct * player.durationSec)
                    }
                    HStack {
                        Text(formatDuration(Int(player.positionSec)))
                        Spacer()
                        Text(formatDuration(Int(player.durationSec)))
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(KhoaFyColors.textSecondary)
                }
                .padding(.horizontal, 24)

                // Transport Controls
                HStack(spacing: 26) {
                    Button(action: { player.toggleShuffle() }) {
                        Image(systemName: "shuffle")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(player.shuffleEnabled ? accent : KhoaFyColors.textSecondary)
                    }
                    Button(action: { player.previous() }) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 28))
                            .foregroundColor(KhoaFyColors.textPrimary)
                    }
                    Button(action: { player.togglePlayPause() }) {
                        Circle()
                            .fill(accent)
                            .frame(width: 68, height: 68)
                            .overlay(
                                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 28, weight: .bold))
                                    .foregroundColor(.black)
                            )
                    }
                    Button(action: { player.next() }) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 28))
                            .foregroundColor(KhoaFyColors.textPrimary)
                    }
                    Button(action: { player.cycleRepeat() }) {
                        Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(player.repeatMode != .off ? accent : KhoaFyColors.textSecondary)
                    }
                }
                .padding(.vertical, 4)

                // Bottom Bar: Queue | Lyrics | Album Info & Radio
                HStack {
                    Button(action: { showQueueSheet = true }) {
                        Label("\(str.queueTitle) (\(player.queue.count))", systemImage: "list.bullet")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(KhoaFyColors.textPrimary)
                    }
                    Spacer()
                    Button(action: { showLyrics.toggle() }) {
                        Label(str.lyricsTitle, systemImage: "quote.bubble")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(showLyrics ? accent : KhoaFyColors.textPrimary)
                    }
                    Spacer()
                    Button(action: { showAlbumSheet = true }) {
                        Label(str.albumInfoTitle, systemImage: "opticaldisc")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(KhoaFyColors.textPrimary)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
        }
        .task(id: player.currentSong?.id) {
            guard let s = player.currentSong else { lyrics = []; return }
            loadingLyrics = true
            lyrics = await client.fetchLyrics(for: s, enableLrcLib: player.settings.enableLrcLib)
            loadingLyrics = false
        }
        .sheet(isPresented: $showQueueSheet) {
            QueueSheetView(player: player, client: client, str: str, accent: accent)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showAlbumSheet) {
            if let s = player.currentSong {
                AlbumAndRadioSheetView(
                    song: s,
                    player: player,
                    client: client,
                    str: str,
                    accent: accent,
                    onShowToast: onShowToast
                )
                .presentationDetents([.medium, .large])
            }
        }
        .confirmationDialog(str.sleepTimerTitle, isPresented: $showSleepSheet, titleVisibility: .visible) {
            Button(str.sleepOff) { player.setSleepTimer(minutes: 0) }
            Button("15 phút") { player.setSleepTimer(minutes: 15) }
            Button("30 phút") { player.setSleepTimer(minutes: 30) }
            Button("45 phút") { player.setSleepTimer(minutes: 45) }
            Button("60 phút") { player.setSleepTimer(minutes: 60) }
            Button(str.cancel, role: .cancel) {}
        }
    }

    private var lyricsPanel: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if loadingLyrics {
                    ProgressView().tint(accent).padding(.top, 80)
                } else if lyrics.isEmpty {
                    Text(str.isEn ? "No lyrics found" : "Chưa có lời bài hát")
                        .foregroundColor(KhoaFyColors.textSecondary)
                        .padding(.top, 80)
                } else {
                    let curMs = Int(player.positionSec * 1000)
                    let activeIdx = lyrics.lastIndex(where: { $0.timeMs > 0 && $0.timeMs <= curMs }) ?? -1
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(lyrics.enumerated()), id: \.element.id) { idx, line in
                            Text(line.text)
                                .font(.system(size: idx == activeIdx ? 20 : 16, weight: idx == activeIdx ? .bold : .medium))
                                .foregroundColor(idx == activeIdx ? accent : KhoaFyColors.textSecondary)
                                .id(line.id)
                                .onTapGesture {
                                    if line.timeMs > 0 { player.seek(to: Double(line.timeMs) / 1000.0) }
                                }
                        }
                    }
                    .padding(22)
                    .onChange(of: activeIdx) { newIdx in
                        if newIdx >= 0 && newIdx < lyrics.count {
                            withAnimation { proxy.scrollTo(lyrics[newIdx].id, anchor: .center) }
                        }
                    }
                }
            }
            .frame(maxHeight: 340)
            .background(Color.black.opacity(0.28))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 18)
        }
    }
}

struct QueueSheetView: View {
    @ObservedObject var player: AudioPlayerManager
    let client: SubsonicClient
    let str: AppStrings
    let accent: Color
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.element.id) { idx, song in
                    HStack(spacing: 10) {
                        CoverArtView(url: client.coverArtURL(id: song.coverArtId, size: 120), size: 42, cornerRadius: 6)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(idx == player.currentIndex ? accent : KhoaFyColors.textPrimary)
                                .lineLimit(1)
                            Text(song.artist)
                                .font(.caption)
                                .foregroundColor(KhoaFyColors.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { player.jumpToQueueIndex(idx) }
                }
                .onDelete { offsets in
                    for idx in offsets.sorted(by: >) { player.removeQueueItem(at: idx) }
                }
                .onMove { from, to in
                    if let first = from.first {
                        let dest = to > first ? to - 1 : to
                        player.moveQueueItem(from: first, to: dest)
                    }
                }
            }
            .navigationTitle("\(str.queueTitle) (\(player.queue.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { EditButton() }
                ToolbarItem(placement: .navigationBarTrailing) { Button(str.close) { dismiss() } }
            }
        }
    }
}

struct AlbumAndRadioSheetView: View {
    let song: Song
    @ObservedObject var player: AudioPlayerManager
    let client: SubsonicClient
    let str: AppStrings
    let accent: Color
    let onShowToast: (String, Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var tab = 0
    @State private var albumSongs: [Song] = []
    @State private var radioSongs: [Song] = []
    @State private var loadingAlbum = true
    @State private var loadingRadio = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("", selection: $tab) {
                    Text(str.albumInfoTitle).tag(0)
                    Text(str.songRadioTitle).tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)

                if tab == 0 {
                    if loadingAlbum {
                        Spacer(); ProgressView().tint(accent); Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 4) {
                                ForEach(Array(albumSongs.enumerated()), id: \.element.id) { idx, item in
                                    SongRowView(
                                        song: item,
                                        coverURL: client.coverArtURL(id: item.coverArtId, size: 160),
                                        isPlayingThis: item.id == player.currentSong?.id,
                                        accent: accent,
                                        onTap: {
                                            if albumSongs.count == 1 {
                                                player.playSingleWithRadio(client: client, song: item)
                                            } else {
                                                player.playQueue(client: client, songs: albumSongs, startIndex: idx)
                                            }
                                            dismiss()
                                        },
                                        onPlayNext: {
                                            let res = player.playNextInQueue(client: client, song: item)
                                            switch res {
                                            case .added: onShowToast(str.addedToQueueMsg, true)
                                            case .movedNext: onShowToast(str.movedToNextMsg, true)
                                            case .alreadyNext: onShowToast(str.alreadyNextMsg, false)
                                            }
                                        }
                                    )
                                }
                            }
                            .padding(.horizontal, 10)
                        }
                    }
                } else {
                    if loadingRadio {
                        Spacer(); ProgressView().tint(accent); Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 4) {
                                ForEach(Array(radioSongs.enumerated()), id: \.element.id) { idx, item in
                                    SongRowView(
                                        song: item,
                                        coverURL: client.coverArtURL(id: item.coverArtId, size: 160),
                                        isPlayingThis: item.id == player.currentSong?.id,
                                        accent: accent,
                                        onTap: {
                                            player.playQueue(client: client, songs: radioSongs, startIndex: idx)
                                            dismiss()
                                        }
                                    )
                                }
                            }
                            .padding(.horizontal, 10)
                        }
                    }
                }
            }
            .background(KhoaFyColors.bg.ignoresSafeArea())
            .navigationTitle(tab == 0 ? (song.album.isEmpty ? song.title : song.album) : str.songRadioTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(str.close) { dismiss() } } }
        }
        .task {
            loadingAlbum = true
            if !song.albumId.isEmpty {
                albumSongs = await client.getAlbumSongs(albumId: song.albumId, expectedArtist: song.artist, expectedAlbumName: song.album)
            } else {
                albumSongs = [song]
            }
            if albumSongs.isEmpty { albumSongs = [song] }
            loadingAlbum = false
        }
        .onChange(of: tab) { newTab in
            if newTab == 1 && radioSongs.isEmpty {
                Task {
                    loadingRadio = true
                    radioSongs = await client.getSimilarSongs(seed: song, count: 25)
                    loadingRadio = false
                }
            }
        }
    }
}
