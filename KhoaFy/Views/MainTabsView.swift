import SwiftUI
import WebKit

struct LoginView: View {
    let onLoggedIn: (ServerConfig) -> Void
    @State private var url = "https://mira.nhacuakhoa.online"
    @State private var username = ""
    @State private var password = ""
    @State private var loading = false
    @State private var errorMsg: String?

    var body: some View {
        ZStack {
            KhoaFyColors.bg.ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "headphones.circle.fill")
                    .font(.system(size: 68))
                    .foregroundColor(KhoaFyColors.defaultAccent)
                Text("KhoaFy iOS").font(.largeTitle.weight(.bold)).foregroundColor(KhoaFyColors.textPrimary)
                Text("Kết nối máy chủ Mirasonic / Navidrome")
                    .font(.subheadline).foregroundColor(KhoaFyColors.textSecondary)

                VStack(spacing: 12) {
                    TextField("https://mira.nhacuakhoa.online", text: $url)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .padding(12)
                        .background(KhoaFyColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    TextField("Tên đăng nhập", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(KhoaFyColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    SecureField("Mật khẩu", text: $password)
                        .padding(12)
                        .background(KhoaFyColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .foregroundColor(KhoaFyColors.textPrimary)

                if let err = errorMsg {
                    Text(err).font(.caption).foregroundColor(.red).multilineTextAlignment(.center)
                }

                Button(action: signIn) {
                    if loading {
                        ProgressView().tint(.black).frame(maxWidth: .infinity).padding(.vertical, 14)
                    } else {
                        Text("Đăng nhập")
                            .font(.headline.weight(.bold))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                }
                .background(KhoaFyColors.defaultAccent)
                .clipShape(Capsule())
                .disabled(loading || url.isEmpty || username.isEmpty || password.isEmpty)
            }
            .padding(28)
        }
    }

    private func signIn() {
        loading = true
        errorMsg = nil
        var norm = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if !norm.lowercased().hasPrefix("http://") && !norm.lowercased().hasPrefix("https://") {
            norm = "https://" + norm
        }
        let cfg = ServerConfig(url: norm.trimmingCharacters(in: CharacterSet(charactersIn: "/")), username: username.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
        Task {
            let client = SubsonicClient(config: cfg)
            let res = await client.ping()
            loading = false
            switch res {
            case .success:
                PrefsStore.shared.saveConfig(cfg)
                onLoggedIn(cfg)
            case .failure(let e):
                errorMsg = e.localizedDescription
            }
        }
    }
}

struct RootShellView: View {
    let client: SubsonicClient
    let onLogout: () -> Void
    @StateObject private var player = AudioPlayerManager.shared

    @State private var selectedTab = 0
    @State private var showSettings = false
    @State private var showNowPlaying = false

    @State private var playlists: [PlaylistItem] = []
    @State private var starred = StarredData()
    @State private var recentAlbums: [AlbumItem] = []
    @State private var mostPlayedAlbums: [AlbumItem] = []
    @State private var newestAlbums: [AlbumItem] = []
    @State private var randomSongs: [Song] = []
    @State private var artists: [ArtistItem] = []
    @State private var hddLibrary = HddLibraryData()

    @State private var contextSong: Song?
    @State private var contextPlaylistId: String?
    @State private var contextPlaylistIdx: Int?
    @State private var songForPlaylist: Song?
    @State private var pendingDeleteHddSong: Song?
    @State private var toastMsg: (String, Bool)?
    @State private var detailRefreshNonce = 0

    var body: some View {
        let str = AppStrings(language: player.settings.language)
        let accent = KhoaFyColors.accent(for: player)

        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    HomeTabView(
                        client: client,
                        player: player,
                        str: str,
                        accent: accent,
                        recentAlbums: recentAlbums,
                        mostPlayedAlbums: mostPlayedAlbums,
                        newestAlbums: newestAlbums,
                        randomSongs: randomSongs,
                        hddSongs: Array(hddLibrary.songs.prefix(20)),
                        onOpenSettings: { showSettings = true },
                        onRefresh: { await loadAllData() },
                        onPlayNext: { handlePlayNext($0, str: str) },
                        onLongPressSong: { s in contextPlaylistId = nil; contextPlaylistIdx = nil; contextSong = s },
                        onLongPressPlaylistSong: { plId, idx, s in contextPlaylistId = plId; contextPlaylistIdx = idx; contextSong = s },
                        onShowToast: showToast,
                        refreshNonce: detailRefreshNonce
                    )
                }
                .tabItem { Label(str.tabHome, systemImage: "house.fill") }
                .tag(0)

                NavigationStack {
                    SearchTabView(
                        client: client,
                        player: player,
                        str: str,
                        accent: accent,
                        onPlayNext: { handlePlayNext($0, str: str) },
                        onLongPressSong: { s in contextPlaylistId = nil; contextPlaylistIdx = nil; contextSong = s },
                        onLongPressPlaylistSong: { plId, idx, s in contextPlaylistId = plId; contextPlaylistIdx = idx; contextSong = s },
                        onShowToast: showToast,
                        refreshNonce: detailRefreshNonce
                    )
                }
                .tabItem { Label(str.tabSearch, systemImage: "magnifyingglass") }
                .tag(1)

                NavigationStack {
                    LibraryTabView(
                        client: client,
                        player: player,
                        str: str,
                        accent: accent,
                        playlists: playlists.filter { !player.settings.hiddenPlaylistIds.contains($0.id) },
                        starred: starred,
                        artists: artists,
                        newestAlbums: newestAlbums,
                        hddLibrary: hddLibrary,
                        onRefreshHdd: {
                            hddLibrary = await client.getHddLibrary(forceRefresh: true)
                        },
                        onPlayNext: { handlePlayNext($0, str: str) },
                        onLongPressSong: { s in contextPlaylistId = nil; contextPlaylistIdx = nil; contextSong = s },
                        onLongPressPlaylistSong: { plId, idx, s in contextPlaylistId = plId; contextPlaylistIdx = idx; contextSong = s },
                        onShowToast: showToast,
                        refreshNonce: detailRefreshNonce
                    )
                }
                .tabItem { Label(str.tabLibrary, systemImage: "music.note.house.fill") }
                .tag(2)

                if client.isAdminUser {
                    AurralTabView(urlString: player.settings.aurralUrl)
                        .tabItem { Label(str.tabAurral, systemImage: "icloud.and.arrow.down.fill") }
                        .tag(3)
                }
            }
            .tint(accent)

            VStack(spacing: 6) {
                if let (msg, ok) = toastMsg {
                    Text(msg)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(ok ? Color(red: 0.12, green: 0.45, blue: 0.35) : Color(red: 0.55, green: 0.25, blue: 0.16))
                        .clipShape(Capsule())
                        .transition(.opacity)
                }
                MiniPlayerBarView(player: player, client: client, accent: accent) {
                    showNowPlaying = true
                }
            }
            .padding(.bottom, 52)
        }
        .task {
            player.attachClient(client)
            _ = await player.restoreSettingsFromServer(client: client, onlyIfFreshInstall: true)
            await loadAllData()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(player: player, client: client, str: str, accent: accent, onLogout: {
                player.stopAndClear()
                PrefsStore.shared.clearConfig()
                onLogout()
            })
        }
        .fullScreenCover(isPresented: $showNowPlaying) {
            NowPlayingView(
                player: player,
                client: client,
                str: str,
                accent: accent,
                onClose: { showNowPlaying = false },
                onAddToPlaylist: { s in showNowPlaying = false; songForPlaylist = s },
                onShowToast: showToast
            )
        }
        .sheet(item: $contextSong) { song in
            SongContextSheetView(
                song: song,
                client: client,
                str: str,
                accent: accent,
                isStarred: player.starredSongIds.contains(song.id),
                isDownloaded: player.downloadedSongs.contains(where: { $0.id == song.id }),
                onPlayNext: {
                    contextSong = nil
                    handlePlayNext(song, str: str)
                },
                onSaveToPlaylist: {
                    contextSong = nil
                    songForPlaylist = song
                },
                onDownload: {
                    contextSong = nil
                    Task {
                        let ok = await player.downloadSong(client: client, song: song)
                        showToast(ok ? "Đã tải xuống: \(song.title)" : "Lỗi tải xuống", ok)
                    }
                },
                onStartRadio: {
                    contextSong = nil
                    player.playSingleWithRadio(client: client, song: song, forceRadio: true)
                },
                onAddToQueue: {
                    contextSong = nil
                    let ok = player.addToQueueEnd(client: client, song: song)
                    showToast(ok ? str.addedToQueueMsg : str.alreadyNextMsg, ok)
                },
                onToggleFavorite: {
                    player.toggleStar(client: client, song: song)
                },
                onRemoveFromPlaylist: (contextPlaylistId != nil && contextPlaylistIdx != nil) ? {
                    let plId = contextPlaylistId!
                    let idx = contextPlaylistIdx!
                    contextSong = nil
                    Task {
                        let res = await client.removeSongFromPlaylist(playlistId: plId, songIndex: idx)
                        if case .success = res {
                            showToast(str.removedFromPlaylistMsg, true)
                            detailRefreshNonce += 1
                            await loadAllData()
                        } else {
                            showToast("Lỗi xóa bài khỏi playlist", false)
                        }
                    }
                } : nil,
                onDeleteFromHdd: (client.isAdminUser && !song.isOnlineSource) ? {
                    contextSong = nil
                    pendingDeleteHddSong = song
                } : nil,
                onDismiss: { contextSong = nil }
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $songForPlaylist) { song in
            AddToPlaylistSheetView(
                song: song,
                playlists: playlists.filter { !player.settings.hiddenPlaylistIds.contains($0.id) },
                str: str,
                accent: accent,
                onSelect: { pl in
                    songForPlaylist = nil
                    Task {
                        let res = await client.addSongToPlaylist(playlistId: pl.id, song: song)
                        switch res {
                        case .success(.added):
                            showToast("\(str.addedToPlaylistMsg): \(pl.name)", true)
                            await loadAllData()
                        case .success(.alreadyExists):
                            showToast(str.alreadyInPlaylistMsg, false)
                        case .failure:
                            showToast("Lỗi thêm vào playlist", false)
                        }
                    }
                },
                onCreate: { name in
                    songForPlaylist = nil
                    Task {
                        let res = await client.createPlaylist(name: name, songIds: [song.id])
                        if case .success = res {
                            showToast("\(str.addedToPlaylistMsg): \(name)", true)
                            await loadAllData()
                        }
                    }
                }
            )
            .presentationDetents([.medium])
        }
        .alert(str.deleteHddTitle, isPresented: Binding(
            get: { pendingDeleteHddSong != nil },
            set: { if !$0 { pendingDeleteHddSong = nil } }
        )) {
            Button(str.cancel, role: .cancel) { pendingDeleteHddSong = nil }
            Button(str.delete, role: .destructive) {
                guard let target = pendingDeleteHddSong else { return }
                pendingDeleteHddSong = nil
                Task {
                    let res = await client.deleteHddSong(songId: target.id, songPath: target.path)
                    switch res {
                    case .success:
                        showToast("Đã xóa vĩnh viễn: \(target.title)", true)
                        detailRefreshNonce += 1
                        await loadAllData()
                    case .failure(let e):
                        showToast(e.localizedDescription, false)
                    }
                }
            }
        } message: {
            if let t = pendingDeleteHddSong {
                Text("\(t.title) — \(t.artist)\n\(t.path)\n\n\(str.deleteHddBody)")
            }
        }
    }

    private func handlePlayNext(_ song: Song, str: AppStrings) {
        switch player.playNextInQueue(client: client, song: song) {
        case .added: showToast(str.addedToQueueMsg, true)
        case .movedNext: showToast(str.movedToNextMsg, true)
        case .alreadyNext: showToast(str.alreadyNextMsg, false)
        }
    }

    private func showToast(_ msg: String, _ ok: Bool) {
        withAnimation { toastMsg = (msg, ok) }
        Task {
            try? await Task.sleep(nanoseconds: 2_300_000_000)
            withAnimation { toastMsg = nil }
        }
    }

    private func loadAllData() async {
        async let dPl = client.getPlaylists()
        async let dSt = client.getStarred2()
        async let dRec = client.getAlbumList(type: "recent", size: 15)
        async let dFreq = client.getAlbumList(type: "frequent", size: 15)
        async let dNew = client.getAlbumList(type: "newest", size: 20)
        async let dRand = client.getRandomSongs(size: 24)
        async let dArt = client.getArtists()
        async let dHdd = client.getHddLibrary(forceRefresh: false)

        playlists = await dPl
        starred = await dSt
        recentAlbums = await dRec
        mostPlayedAlbums = await dFreq
        newestAlbums = await dNew
        randomSongs = await dRand
        artists = await dArt
        hddLibrary = await dHdd
    }
}

struct HomeTabView: View {
    let client: SubsonicClient
    @ObservedObject var player: AudioPlayerManager
    let str: AppStrings
    let accent: Color
    let recentAlbums: [AlbumItem]
    let mostPlayedAlbums: [AlbumItem]
    let newestAlbums: [AlbumItem]
    let randomSongs: [Song]
    let hddSongs: [Song]
    let onOpenSettings: () -> Void
    let onRefresh: () async -> Void
    let onPlayNext: (Song) -> Void
    let onLongPressSong: (Song) -> Void
    let onLongPressPlaylistSong: (String, Int, Song) -> Void
    let onShowToast: (String, Bool) -> Void
    let refreshNonce: Int

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Remote Play Queue Resume Card
                if let rq = player.remotePlayQueue {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(str.syncQueueTitle).font(.caption.weight(.bold)).foregroundColor(accent)
                            Text(rq.songs.first(where: { $0.id == rq.currentId })?.title ?? rq.songs[0].title)
                                .font(.subheadline.weight(.semibold)).foregroundColor(KhoaFyColors.textPrimary).lineLimit(1)
                        }
                        Spacer()
                        Button(str.isEn ? "Resume" : "Tiếp tục") {
                            player.resumeRemotePlayQueue(client: client)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(accent).clipShape(Capsule())
                    }
                    .padding(12)
                    .background(KhoaFyColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 16)
                }

                if !player.recentlyPlayed.isEmpty {
                    sectionTitle(str.recentlyPlayed)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(Array(player.recentlyPlayed.prefix(12))) { s in
                                VStack(alignment: .leading, spacing: 5) {
                                    CoverArtView(url: client.coverArtURL(id: s.coverArtId, size: 220), size: 112, cornerRadius: 12)
                                    Text(s.title).font(.caption.weight(.semibold)).foregroundColor(KhoaFyColors.textPrimary).lineLimit(1)
                                    Text(s.artist).font(.caption2).foregroundColor(KhoaFyColors.textSecondary).lineLimit(1)
                                }
                                .frame(width: 112)
                                .onTapGesture { player.playSingleWithRadio(client: client, song: s, forceRadio: true) }
                                .onLongPressGesture { onLongPressSong(s) }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }

                if !randomSongs.isEmpty {
                    sectionTitle(str.quickPicks)
                    VStack(spacing: 4) {
                        ForEach(Array(randomSongs.prefix(8))) { s in
                            SongRowView(
                                song: s,
                                coverURL: client.coverArtURL(id: s.coverArtId, size: 160),
                                isPlayingThis: s.id == player.currentSong?.id,
                                accent: accent,
                                onTap: { player.playSingleWithRadio(client: client, song: s, forceRadio: true) },
                                onPlayNext: { onPlayNext(s) },
                                onLongPress: { onLongPressSong(s) }
                            )
                        }
                    }
                    .padding(.horizontal, 8)
                }

                if !hddSongs.isEmpty {
                    sectionTitle(str.losslessHdd)
                    VStack(spacing: 4) {
                        ForEach(Array(hddSongs.prefix(6))) { s in
                            SongRowView(
                                song: s,
                                coverURL: client.coverArtURL(id: s.coverArtId, size: 160),
                                isPlayingThis: s.id == player.currentSong?.id,
                                accent: accent,
                                onTap: { player.playSingleWithRadio(client: client, song: s, forceRadio: true) },
                                onPlayNext: { onPlayNext(s) },
                                onLongPress: { onLongPressSong(s) }
                            )
                        }
                    }
                    .padding(.horizontal, 8)
                }

                if !recentAlbums.isEmpty {
                    albumShelf(title: str.recentAlbums, albums: recentAlbums)
                }
                if !mostPlayedAlbums.isEmpty {
                    albumShelf(title: str.mostPlayed, albums: mostPlayedAlbums)
                }
                if !newestAlbums.isEmpty {
                    albumShelf(title: str.newestAlbums, albums: newestAlbums)
                }
            }
            .padding(.bottom, 100)
        }
        .refreshable { await onRefresh() }
        .background(KhoaFyColors.bg.ignoresSafeArea())
        .navigationTitle("KhoaFy")
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                AirPlayPickerButton(tintColor: .white).frame(width: 26, height: 26)
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape.fill").foregroundColor(accent)
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.title3.weight(.bold))
            .foregroundColor(KhoaFyColors.textPrimary)
            .padding(.horizontal, 16)
    }

    private func albumShelf(title: String, albums: [AlbumItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(title)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(albums) { al in
                        NavigationLink {
                            SongListDetailView(
                                title: al.name,
                                subtitle: al.artist,
                                coverArtId: al.coverArtId,
                                playlistId: nil,
                                albumId: al.id,
                                artistId: nil,
                                expectedArtist: al.artist,
                                client: client,
                                player: player,
                                str: str,
                                accent: accent,
                                onPlayNext: onPlayNext,
                                onLongPressSong: onLongPressSong,
                                onLongPressPlaylistSong: onLongPressPlaylistSong,
                                onShowToast: onShowToast,
                                refreshNonce: refreshNonce
                            )
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                CoverArtView(url: client.coverArtURL(id: al.coverArtId, size: 260), size: 132, cornerRadius: 12)
                                Text(al.name).font(.caption.weight(.semibold)).foregroundColor(KhoaFyColors.textPrimary).lineLimit(1)
                                Text(al.artist).font(.caption2).foregroundColor(KhoaFyColors.textSecondary).lineLimit(1)
                            }
                            .frame(width: 132)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

struct SearchTabView: View {
    let client: SubsonicClient
    @ObservedObject var player: AudioPlayerManager
    let str: AppStrings
    let accent: Color
    let onPlayNext: (Song) -> Void
    let onLongPressSong: (Song) -> Void
    let onLongPressPlaylistSong: (String, Int, Song) -> Void
    let onShowToast: (String, Bool) -> Void
    let refreshNonce: Int

    @State private var query = ""
    @State private var songs: [Song] = []
    @State private var albums: [AlbumItem] = []
    @State private var artists: [ArtistItem] = []
    @State private var searching = false
    @State private var recent = PrefsStore.shared.loadRecentSearches()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(accent)
                    TextField(str.searchPlaceholder, text: $query)
                        .foregroundColor(KhoaFyColors.textPrimary)
                        .submitLabel(.search)
                        .onSubmit { runSearch() }
                    if !query.isEmpty {
                        Button(action: { query = ""; songs = []; albums = []; artists = [] }) {
                            Image(systemName: "xmark.circle.fill").foregroundColor(KhoaFyColors.textSecondary)
                        }
                    }
                }
                .padding(12)
                .background(KhoaFyColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 16)

                if searching {
                    HStack { Spacer(); ProgressView().tint(accent); Spacer() }.padding(.top, 24)
                } else if query.isEmpty && !recent.isEmpty {
                    Text(str.isEn ? "Recent searches" : "Tìm kiếm gần đây")
                        .font(.caption.weight(.bold)).foregroundColor(KhoaFyColors.textSecondary)
                        .padding(.horizontal, 16)
                    ForEach(recent, id: \.self) { term in
                        Button(action: { query = term; runSearch() }) {
                            HStack {
                                Image(systemName: "clock.arrow.circlepath").foregroundColor(KhoaFyColors.textSecondary)
                                Text(term).foregroundColor(KhoaFyColors.textPrimary)
                                Spacer()
                            }
                            .padding(.horizontal, 18).padding(.vertical, 6)
                        }
                    }
                } else {
                    if !songs.isEmpty {
                        VStack(spacing: 4) {
                            ForEach(songs) { s in
                                HStack(spacing: 6) {
                                    SourcePillView(source: s.musicSource)
                                    SongRowView(
                                        song: s,
                                        coverURL: client.coverArtURL(id: s.coverArtId, size: 160),
                                        isPlayingThis: s.id == player.currentSong?.id,
                                        accent: accent,
                                        onTap: { player.playSingleWithRadio(client: client, song: s) },
                                        onPlayNext: { onPlayNext(s) },
                                        onLongPress: { onLongPressSong(s) }
                                    )
                                }
                                .padding(.horizontal, 10)
                            }
                        }
                    }
                    if !albums.isEmpty {
                        Text(str.libAlbums).font(.headline).foregroundColor(accent).padding(.horizontal, 16)
                        ForEach(Array(albums.prefix(10))) { al in
                            NavigationLink {
                                SongListDetailView(
                                    title: al.name, subtitle: al.artist, coverArtId: al.coverArtId,
                                    playlistId: nil, albumId: al.id, artistId: nil, expectedArtist: al.artist,
                                    client: client, player: player, str: str, accent: accent,
                                    onPlayNext: onPlayNext, onLongPressSong: onLongPressSong,
                                    onLongPressPlaylistSong: onLongPressPlaylistSong, onShowToast: onShowToast, refreshNonce: refreshNonce
                                )
                            } label: {
                                HStack(spacing: 12) {
                                    CoverArtView(url: client.coverArtURL(id: al.coverArtId, size: 160), size: 48, cornerRadius: 8)
                                    VStack(alignment: .leading) {
                                        Text(al.name).foregroundColor(KhoaFyColors.textPrimary).lineLimit(1)
                                        Text(al.artist).font(.caption).foregroundColor(KhoaFyColors.textSecondary).lineLimit(1)
                                    }
                                    Spacer()
                                }.padding(.horizontal, 16).padding(.vertical, 4)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.bottom, 100)
        }
        .background(KhoaFyColors.bg.ignoresSafeArea())
        .navigationTitle(str.tabSearch)
    }

    private func runSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        PrefsStore.shared.addRecentSearch(q)
        recent = PrefsStore.shared.loadRecentSearches()
        Task {
            searching = true
            let res = await client.searchAll(query: q)
            albums = res.albums
            artists = res.artists
            songs = res.songs
            searching = false
        }
    }
}

struct LibraryTabView: View {
    let client: SubsonicClient
    @ObservedObject var player: AudioPlayerManager
    let str: AppStrings
    let accent: Color
    let playlists: [PlaylistItem]
    let starred: StarredData
    let artists: [ArtistItem]
    let newestAlbums: [AlbumItem]
    let hddLibrary: HddLibraryData
    let onRefreshHdd: () async -> Void
    let onPlayNext: (Song) -> Void
    let onLongPressSong: (Song) -> Void
    let onLongPressPlaylistSong: (String, Int, Song) -> Void
    let onShowToast: (String, Bool) -> Void
    let refreshNonce: Int

    @State private var filter = 0 // 0=Playlists, 1=HDD, 2=Liked, 3=Offline, 4=Artists, 5=Albums
    @State private var hddQuery = ""

    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip(str.libPlaylists, idx: 0)
                    filterChip(str.libHdd, idx: 1)
                    filterChip(str.libLiked, idx: 2)
                    filterChip("\(str.libOffline) (\(player.downloadedSongs.count))", idx: 3)
                    filterChip(str.libArtists, idx: 4)
                    filterChip(str.libAlbums, idx: 5)
                }
                .padding(.horizontal, 16)
            }

            ScrollView {
                VStack(spacing: 8) {
                    switch filter {
                    case 0:
                        ForEach(playlists) { pl in
                            NavigationLink {
                                SongListDetailView(
                                    title: pl.name, subtitle: "Playlist • \(pl.songCount)", coverArtId: pl.coverArtId,
                                    playlistId: pl.id, albumId: nil, artistId: nil, expectedArtist: "",
                                    client: client, player: player, str: str, accent: accent,
                                    onPlayNext: onPlayNext, onLongPressSong: onLongPressSong,
                                    onLongPressPlaylistSong: onLongPressPlaylistSong, onShowToast: onShowToast, refreshNonce: refreshNonce
                                )
                            } label: {
                                HStack(spacing: 12) {
                                    CoverArtView(url: client.coverArtURL(id: pl.coverArtId, size: 160), size: 52, cornerRadius: 10, fallbackIcon: "music.note.list")
                                    VStack(alignment: .leading) {
                                        Text(pl.name).font(.subheadline.weight(.semibold)).foregroundColor(KhoaFyColors.textPrimary)
                                        Text("\(pl.songCount) \(str.isEn ? "songs" : "bài hát")").font(.caption).foregroundColor(KhoaFyColors.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundColor(KhoaFyColors.textSecondary)
                                }
                                .padding(10)
                                .background(KhoaFyColors.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .padding(.horizontal, 16)
                            }.buttonStyle(.plain)
                        }

                    case 1:
                        hddLibrarySection

                    case 2:
                        ForEach(Array(starred.songs.enumerated()), id: \.element.id) { idx, s in
                            SongRowView(
                                song: s, coverURL: client.coverArtURL(id: s.coverArtId, size: 160),
                                isPlayingThis: s.id == player.currentSong?.id, accent: accent,
                                onTap: { player.playQueue(client: client, songs: starred.songs, startIndex: idx) },
                                onPlayNext: { onPlayNext(s) }, onLongPress: { onLongPressSong(s) }
                            ).padding(.horizontal, 8)
                        }

                    case 3:
                        ForEach(Array(player.downloadedSongs.enumerated()), id: \.element.id) { idx, s in
                            SongRowView(
                                song: s, coverURL: client.coverArtURL(id: s.coverArtId, size: 160),
                                isPlayingThis: s.id == player.currentSong?.id, accent: accent,
                                onTap: { player.playQueue(client: client, songs: player.downloadedSongs, startIndex: idx) },
                                onPlayNext: { onPlayNext(s) }, onLongPress: { onLongPressSong(s) }
                            ).padding(.horizontal, 8)
                        }

                    case 4:
                        ForEach(artists) { ar in
                            NavigationLink {
                                SongListDetailView(
                                    title: ar.name, subtitle: str.libArtists, coverArtId: ar.coverArtId,
                                    playlistId: nil, albumId: nil, artistId: ar.id, expectedArtist: ar.name,
                                    client: client, player: player, str: str, accent: accent,
                                    onPlayNext: onPlayNext, onLongPressSong: onLongPressSong,
                                    onLongPressPlaylistSong: onLongPressPlaylistSong, onShowToast: onShowToast, refreshNonce: refreshNonce
                                )
                            } label: {
                                HStack(spacing: 12) {
                                    CoverArtView(url: client.coverArtURL(id: ar.coverArtId, size: 160), size: 46, cornerRadius: 23, fallbackIcon: "person.fill")
                                    Text(ar.name).foregroundColor(KhoaFyColors.textPrimary)
                                    Spacer()
                                }.padding(.horizontal, 16).padding(.vertical, 4)
                            }.buttonStyle(.plain)
                        }

                    default:
                        ForEach(newestAlbums) { al in
                            NavigationLink {
                                SongListDetailView(
                                    title: al.name, subtitle: al.artist, coverArtId: al.coverArtId,
                                    playlistId: nil, albumId: al.id, artistId: nil, expectedArtist: al.artist,
                                    client: client, player: player, str: str, accent: accent,
                                    onPlayNext: onPlayNext, onLongPressSong: onLongPressSong,
                                    onLongPressPlaylistSong: onLongPressPlaylistSong, onShowToast: onShowToast, refreshNonce: refreshNonce
                                )
                            } label: {
                                HStack(spacing: 12) {
                                    CoverArtView(url: client.coverArtURL(id: al.coverArtId, size: 160), size: 50, cornerRadius: 8)
                                    VStack(alignment: .leading) {
                                        Text(al.name).foregroundColor(KhoaFyColors.textPrimary).lineLimit(1)
                                        Text(al.artist).font(.caption).foregroundColor(KhoaFyColors.textSecondary).lineLimit(1)
                                    }
                                    Spacer()
                                }.padding(.horizontal, 16).padding(.vertical, 4)
                            }.buttonStyle(.plain)
                        }
                    }
                }
                .padding(.bottom, 100)
            }
        }
        .background(KhoaFyColors.bg.ignoresSafeArea())
        .navigationTitle(str.tabLibrary)
    }

    private var hddLibrarySection: some View {
        let qNorm = normalizeVnSearch(hddQuery)
        let tokens = qNorm.split(separator: " ").map(String.init).filter { !$0.isEmpty }
        func matches(_ fields: String...) -> Bool {
            if tokens.isEmpty { return true }
            let hay = normalizeVnSearch(fields.joined(separator: " "))
            return tokens.allSatisfy { hay.contains($0) }
        }
        let filteredAlbums = hddLibrary.albums.filter { matches($0.name, $0.artist) }
        let filteredSongs = qNorm.isEmpty ? [] : hddLibrary.songs.filter { matches($0.title, $0.artist, $0.album, $0.genre, $0.path) }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(accent)
                TextField(str.hddSearchPlaceholder, text: $hddQuery).foregroundColor(KhoaFyColors.textPrimary)
                if !hddQuery.isEmpty {
                    Button(action: { hddQuery = "" }) {
                        Image(systemName: "xmark.circle.fill").foregroundColor(KhoaFyColors.textSecondary)
                    }
                }
                Button(action: { Task { await onRefreshHdd() } }) {
                    Image(systemName: "arrow.clockwise").foregroundColor(accent)
                }
            }
            .padding(10)
            .background(KhoaFyColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 16)

            if !filteredAlbums.isEmpty {
                Text("Album HDD (\(filteredAlbums.count))")
                    .font(.caption.weight(.bold)).foregroundColor(accent).padding(.horizontal, 16)
                ForEach(Array(filteredAlbums.prefix(60))) { al in
                    NavigationLink {
                        SongListDetailView(
                            title: al.name, subtitle: al.artist, coverArtId: al.coverArtId,
                            playlistId: nil, albumId: al.id, artistId: nil, expectedArtist: al.artist,
                            client: client, player: player, str: str, accent: accent,
                            onPlayNext: onPlayNext, onLongPressSong: onLongPressSong,
                            onLongPressPlaylistSong: onLongPressPlaylistSong, onShowToast: onShowToast, refreshNonce: refreshNonce
                        )
                    } label: {
                        HStack(spacing: 12) {
                            CoverArtView(url: client.coverArtURL(id: al.coverArtId, size: 160), size: 50, cornerRadius: 8)
                            VStack(alignment: .leading) {
                                Text(al.name).foregroundColor(KhoaFyColors.textPrimary).lineLimit(1)
                                Text(al.artist).font(.caption).foregroundColor(KhoaFyColors.textSecondary).lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(8)
                        .background(KhoaFyColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .padding(.horizontal, 16)
                    }.buttonStyle(.plain)
                }
            }

            if !filteredSongs.isEmpty {
                Text("Bài hát HDD (\(filteredSongs.count))")
                    .font(.caption.weight(.bold)).foregroundColor(accent).padding(.horizontal, 16)
                ForEach(Array(filteredSongs.prefix(80))) { s in
                    SongRowView(
                        song: s, coverURL: client.coverArtURL(id: s.coverArtId, size: 160),
                        isPlayingThis: s.id == player.currentSong?.id, accent: accent,
                        onTap: { player.playSingleWithRadio(client: client, song: s) },
                        onPlayNext: { onPlayNext(s) }, onLongPress: { onLongPressSong(s) }
                    ).padding(.horizontal, 8)
                }
            }
        }
    }

    private func filterChip(_ title: String, idx: Int) -> some View {
        let sel = (filter == idx)
        return Button(action: { filter = idx }) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundColor(sel ? .black : KhoaFyColors.textPrimary)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(sel ? accent : KhoaFyColors.surface)
                .clipShape(Capsule())
        }
    }
}

struct SongListDetailView: View {
    let title: String
    let subtitle: String
    let coverArtId: String?
    let playlistId: String?
    let albumId: String?
    let artistId: String?
    let expectedArtist: String
    let client: SubsonicClient
    @ObservedObject var player: AudioPlayerManager
    let str: AppStrings
    let accent: Color
    let onPlayNext: (Song) -> Void
    let onLongPressSong: (Song) -> Void
    let onLongPressPlaylistSong: (String, Int, Song) -> Void
    let onShowToast: (String, Bool) -> Void
    let refreshNonce: Int

    @State private var songs: [Song] = []
    @State private var loading = true

    private var duplicateCount: Int {
        guard playlistId != nil else { return 0 }
        var seenIds = Set<String>()
        var seenMeta = Set<String>()
        var dups = 0
        for s in songs {
            let tk = stripHddPrefix(s.title).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let ak = s.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let mk = tk.isEmpty ? "" : "\(tk)|||\(ak)"
            if !seenIds.insert(s.id).inserted || (!mk.isEmpty && !seenMeta.insert(mk).inserted) { dups += 1 }
        }
        return dups
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                CoverArtView(url: client.coverArtURL(id: coverArtId ?? songs.first?.coverArtId, size: 420), size: 170, cornerRadius: 16)
                    .shadow(color: .black.opacity(0.4), radius: 14, y: 8)
                    .padding(.top, 8)

                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.title2.weight(.bold)).foregroundColor(KhoaFyColors.textPrimary).lineLimit(2)
                        Text("\(subtitle) • \(songs.count) \(str.isEn ? "songs" : "bài hát")")
                            .font(.caption).foregroundColor(KhoaFyColors.textSecondary)
                    }
                    Spacer()
                    if !songs.isEmpty {
                        Button(action: {
                            player.downloadAll(client: client, songs: songs)
                            onShowToast("Đang tải \(songs.count) bài...", true)
                        }) {
                            Circle().fill(KhoaFyColors.surfaceLight).frame(width: 42, height: 42)
                                .overlay(Image(systemName: "arrow.down").foregroundColor(accent))
                        }
                        Button(action: { playAt(0) }) {
                            Circle().fill(accent).frame(width: 48, height: 48)
                                .overlay(Image(systemName: "play.fill").foregroundColor(.black))
                        }
                    }
                }
                .padding(.horizontal, 16)

                if let plId = playlistId, duplicateCount > 0, !loading {
                    Button(action: {
                        Task {
                            let res = await client.removeDuplicatesFromPlaylist(playlistId: plId, currentSongs: songs)
                            if case .success(let cnt) = res, cnt > 0 {
                                onShowToast("\(str.removedDuplicatesMsg) (-\(cnt))", true)
                                await loadSongs()
                            }
                        }
                    }) {
                        HStack {
                            Image(systemName: "wand.and.stars").foregroundColor(Color(red: 1, green: 0.54, blue: 0.50))
                            Text("\(str.removeDuplicatesBtn) (\(duplicateCount))")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(Color(red: 1, green: 0.80, blue: 0.82))
                            Spacer()
                            Image(systemName: "trash").foregroundColor(Color(red: 1, green: 0.54, blue: 0.50))
                        }
                        .padding(12)
                        .background(Color(red: 0.23, green: 0.14, blue: 0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .padding(.horizontal, 16)
                    }
                }

                if loading {
                    ProgressView().tint(accent).padding(.top, 40)
                } else {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(songs.enumerated()), id: \.offset) { idx, s in
                            SongRowView(
                                song: s,
                                coverURL: client.coverArtURL(id: s.coverArtId, size: 160),
                                isPlayingThis: s.id == player.currentSong?.id,
                                accent: accent,
                                onTap: { playAt(idx) },
                                onPlayNext: { onPlayNext(s) },
                                onLongPress: {
                                    if let plId = playlistId {
                                        onLongPressPlaylistSong(plId, idx, s)
                                    } else {
                                        onLongPressSong(s)
                                    }
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 8)
                }
            }
            .padding(.bottom, 100)
        }
        .background(KhoaFyColors.bg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .task(id: refreshNonce) { await loadSongs() }
    }

    private func playAt(_ idx: Int) {
        if songs.count == 1 && playlistId == nil {
            player.playSingleWithRadio(client: client, song: songs[0])
        } else {
            player.playQueue(client: client, songs: songs, startIndex: idx)
        }
    }

    private func loadSongs() async {
        loading = true
        if let plId = playlistId {
            songs = await client.getPlaylistSongs(playlistId: plId)
        } else if let alId = albumId {
            songs = await client.getAlbumSongs(albumId: alId, expectedArtist: expectedArtist, expectedAlbumName: title)
        } else if let arId = artistId {
            songs = await client.getArtistSongs(artistId: arId, artistName: expectedArtist.isEmpty ? title : expectedArtist)
        }
        loading = false
    }
}

struct AurralTabView: View {
    let urlString: String
    var body: some View {
        if let url = URL(string: urlString), !urlString.isEmpty {
            WebViewWrapper(url: url).ignoresSafeArea(edges: .bottom)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "icloud.and.arrow.down").font(.largeTitle).foregroundColor(KhoaFyColors.defaultAccent)
                Text("Chưa cấu hình URL Aurral trong Cài đặt").foregroundColor(KhoaFyColors.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KhoaFyColors.bg.ignoresSafeArea())
        }
    }
}

struct WebViewWrapper: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let wv = WKWebView()
        wv.load(URLRequest(url: url))
        return wv
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
