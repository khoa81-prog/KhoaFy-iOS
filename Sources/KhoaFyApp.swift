import SwiftUI
import AVKit

@main
struct KhoaFyApp: App {
    @StateObject private var player = PlayerManager()
    @State private var config: ServerConfig? = PrefsStore.shared.loadConfig()

    var body: some Scene {
        WindowGroup {
            let accent = AppThemeColor.fromId(player.settings.themeId).color
            Group {
                if let cfg = config {
                    MainShellView(
                        client: SubsonicClient(config: cfg),
                        player: player,
                        onLogout: {
                            player.resetForAccountSwitch()
                            PrefsStore.shared.clearConfig()
                            config = nil
                        }
                    )
                } else {
                    LoginView(accent: accent) { newCfg in
                        PrefsStore.shared.saveConfig(newCfg)
                        player.reloadForActiveAccount()
                        config = newCfg
                    }
                }
            }
            .preferredColorScheme(.dark)
            .tint(accent)
        }
    }
}

struct AirPlayRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = .white
        v.activeTintColor = .systemGreen
        v.prioritizesVideoDevices = false
        return v
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

struct CoverImageView: View {
    let url: URL?
    var fallbackIcon: String = "music.note"

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ZStack {
                    Color.appSurfaceLight
                    Image(systemName: fallbackIcon)
                        .foregroundColor(.textSecondary)
                        .font(.title3)
                }
            }
        }
        .clipped()
    }
}

struct LoginView: View {
    let accent: Color
    let onSuccess: (ServerConfig) -> Void

    @State private var url = "https://mira.nhacuakhoa.online"
    @State private var username = ""
    @State private var password = ""
    @State private var loading = false
    @State private var errorMsg: String?

    var body: some View {
        ZStack {
            LinearGradient(colors: [accent.opacity(0.32), Color.appBg], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "music.note.house.fill")
                    .font(.system(size: 56))
                    .foregroundColor(accent)
                Text("KhoaFy iOS")
                    .font(.largeTitle.bold())
                    .foregroundColor(.white)
                Text("Mirasonic Native Music Player")
                    .font(.subheadline)
                    .foregroundColor(.textSecondary)

                VStack(spacing: 12) {
                    TextField("Server URL", text: $url)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(14)
                        .background(Color.appSurface)
                        .cornerRadius(12)
                    TextField("Username", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(14)
                        .background(Color.appSurface)
                        .cornerRadius(12)
                    SecureField("Password", text: $password)
                        .padding(14)
                        .background(Color.appSurface)
                        .cornerRadius(12)
                }

                if let err = errorMsg {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.red)
                }

                Button {
                    Task {
                        loading = true
                        errorMsg = nil
                        let cfg = ServerConfig(url: url, username: username, password: password)
                        let res = await SubsonicClient(config: cfg).ping()
                        loading = false
                        switch res {
                        case .success:
                            onSuccess(cfg)
                        case .failure(let e):
                            errorMsg = e.localizedDescription
                        }
                    }
                } label: {
                    if loading {
                        ProgressView().tint(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    } else {
                        Text("ĐĂNG NHẬP / SIGN IN")
                            .font(.headline.bold())
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                }
                .background(accent)
                .cornerRadius(24)
                .disabled(loading || username.isEmpty || password.isEmpty)
            }
            .padding(28)
        }
    }
}

struct DetailPagePayload: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let coverUrl: URL?
    let songs: [Song]
}

struct MainShellView: View {
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let onLogout: () -> Void

    @State private var selectedTab = 0
    @State private var randomSongs: [Song] = []
    @State private var losslessSongs: [Song] = []
    @State private var recentAlbums: [AlbumItem] = []
    @State private var frequentAlbums: [AlbumItem] = []
    @State private var playlists: [PlaylistItem] = []
    @State private var starred = StarredData()
    @State private var artists: [ArtistItem] = []
    @State private var isRefreshing = false

    @State private var showNowPlaying = false
    @State private var showSettings = false
    @State private var detailPayload: DetailPagePayload?

    private var accent: Color { AppThemeColor.fromId(player.settings.themeId).color }
    private var str: AppStrings { AppStrings(isEn: player.settings.language == "en") }
    private var visiblePlaylists: [PlaylistItem] {
        let hidden = Set(player.settings.hiddenPlaylistIds)
        return playlists.filter { !hidden.contains($0.id) }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    HomeTabView(
                        client: client,
                        player: player,
                        str: str,
                        accent: accent,
                        randomSongs: randomSongs,
                        losslessSongs: losslessSongs,
                        recentAlbums: recentAlbums,
                        frequentAlbums: frequentAlbums,
                        playlists: visiblePlaylists,
                        starred: starred,
                        artists: artists,
                        isRefreshing: isRefreshing,
                        onRefresh: { Task { await loadAllData() } },
                        onOpenSettings: { showSettings = true },
                        onOpenDetail: { detailPayload = $0 }
                    )
                }
                .tabItem { Label(str.navHome, systemImage: "house.fill") }
                .tag(0)

                NavigationStack {
                    SearchTabView(client: client, player: player, str: str, accent: accent)
                }
                .tabItem { Label(str.navSearch, systemImage: "magnifyingglass") }
                .tag(1)

                NavigationStack {
                    LibraryTabView(
                        client: client,
                        player: player,
                        str: str,
                        accent: accent,
                        playlists: visiblePlaylists,
                        starred: starred,
                        artists: artists,
                        albums: recentAlbums + frequentAlbums,
                        onDeletePlaylist: { pl in
                            var updated = player.settings
                            if !updated.hiddenPlaylistIds.contains(pl.id) {
                                updated.hiddenPlaylistIds.append(pl.id)
                                player.updateSettings(updated)
                            }
                            playlists.removeAll { $0.id == pl.id }
                            Task { await client.deletePlaylist(id: pl.id) }
                        },
                        onOpenDetail: { detailPayload = $0 }
                    )
                }
                .tabItem { Label(str.navLibrary, systemImage: "music.note.list") }
                .tag(2)
            }

            VStack(spacing: 6) {
                if let toast = player.toastMessage {
                    HStack(spacing: 8) {
                        Image(systemName: player.toastPositive ? "checkmark.circle.fill" : "info.circle.fill")
                            .foregroundColor(player.toastPositive ? accent : .losslessGold)
                        Text(toast)
                            .font(.footnote.weight(.semibold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(player.toastPositive ? Color(hex: 0x1F3B28) : Color(hex: 0x3A2D16))
                    .cornerRadius(22)
                }

                if let song = player.currentSong {
                    MiniPlayerView(
                        client: client,
                        player: player,
                        song: song,
                        accent: accent,
                        onTap: { showNowPlaying = true }
                    )
                    .padding(.horizontal, 8)
                    .padding(.bottom, 54)
                }
            }
        }
        .task {
            player.reloadForActiveAccount()
            await loadAllData()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(
                client: client,
                player: player,
                str: str,
                accent: accent,
                onRefresh: { Task { await loadAllData() } },
                onLogout: {
                    showSettings = false
                    onLogout()
                }
            )
        }
        .sheet(item: $detailPayload) { payload in
            SongDetailSheet(
                payload: payload,
                client: client,
                player: player,
                str: str,
                accent: accent
            )
        }
        .fullScreenCover(isPresented: $showNowPlaying) {
            NowPlayingView(
                client: client,
                player: player,
                str: str,
                accent: accent,
                onOpenArtist: { song in
                    showNowPlaying = false
                    Task {
                        let matched = artists.first { $0.name.caseInsensitiveCompare(song.artist) == .orderedSame }
                        let aid = song.artistId.isEmpty ? (matched?.id ?? "") : song.artistId
                        let songs = await client.getArtistSongs(artistId: aid, artistName: song.artist)
                        detailPayload = DetailPagePayload(
                            title: song.artist,
                            subtitle: "\(str.artistLabel) • \(str.songsCount(songs.count))",
                            coverUrl: client.getCoverArtURL(song.coverArtId, size: 500),
                            songs: songs
                        )
                    }
                }
            )
        }
    }

    private func loadAllData() async {
        isRefreshing = true
        async let r = client.getRandomSongs(size: 20)
        async let l = client.getRandomSelfHostedLosslessSongs(size: 20)
        async let rec = client.getAlbumList(type: "recent", size: 15)
        async let freq = client.getAlbumList(type: "frequent", size: 15)
        async let pls = client.getPlaylists()
        async let st = client.getStarred2()
        async let ars = client.getArtists()

        let (fR, fL, fRec, fFreq, fPls, fSt, fArs) = await (r, l, rec, freq, pls, st, ars)
        if !fR.isEmpty { randomSongs = fR }
        if !fL.isEmpty { losslessSongs = fL }
        recentAlbums = fRec
        frequentAlbums = fFreq
        playlists = fPls
        starred = fSt
        player.updateStarredIds(Set(fSt.songs.map { $0.id }))
        if !fArs.isEmpty { artists = fArs }
        isRefreshing = false

        if player.recentlyPlayed.isEmpty && !fRec.isEmpty {
            var seeded: [Song] = []
            for al in fRec.prefix(4) {
                let tracks = await client.getAlbumSongs(albumId: al.id)
                seeded.append(contentsOf: tracks.prefix(4))
                if seeded.count >= 15 { break }
            }
            player.seedRecentFromServerIfEmpty(seeded)
        }
    }
}

struct SectionTitleBar: View {
    let title: String
    let accent: Color
    var actionLabel: String? = nil
    var onAction: (() -> Void)? = nil

    var body: some View {
        HStack {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(accent)
                    .frame(width: 4, height: 22)
                Text(title)
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            Spacer()
            if let lbl = actionLabel, let act = onAction {
                Button(action: act) {
                    Text(lbl)
                        .font(.caption.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
                }
            }
        }
    }
}

struct HomeTabView: View {
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let str: AppStrings
    let accent: Color
    let randomSongs: [Song]
    let losslessSongs: [Song]
    let recentAlbums: [AlbumItem]
    let frequentAlbums: [AlbumItem]
    let playlists: [PlaylistItem]
    let starred: StarredData
    let artists: [ArtistItem]
    let isRefreshing: Bool
    let onRefresh: () -> Void
    let onOpenSettings: () -> Void
    let onOpenDetail: (DetailPagePayload) -> Void

    @State private var selectedFilter = 0

    private var mixes: [MixCardItem] {
        let pool = Array(Set(player.recentlyPlayed + starred.songs + losslessSongs + randomSongs))
        guard pool.count >= 4 else { return [] }
        let mixColors: [UInt32] = [0x1DB954, 0x2196F3, 0xFF9800, 0xA855F7]
        let radioColors: [UInt32] = [0xEB5432, 0x00BCD4, 0xEC4899, 0xF5C542]
        var result: [MixCardItem] = []

        for i in 0..<4 {
            let chunk = Array(pool.dropFirst(i * 4).prefix(18))
            if !chunk.isEmpty {
                let names = Array(Set(chunk.map { $0.artist })).prefix(3).joined(separator: ", ")
                result.append(MixCardItem(
                    id: "mix_\(i+1)",
                    number: i + 1,
                    title: "Daily Mix \(i + 1)",
                    subtitle: names,
                    coverArtId: chunk.first?.coverArtId,
                    badgeHex: mixColors[i],
                    songs: chunk,
                    isArtistRadio: false,
                    artistName: "",
                    seedSong: nil
                ))
            }
        }

        // Top 4 frequent artists -> Artist Radio cards
        var counts: [String: [Song]] = [:]
        for s in (player.recentlyPlayed + starred.songs) where !s.artist.isEmpty {
            let primary = s.artist.components(separatedBy: CharacterSet(charactersIn: ",&|")).first?.trimmingCharacters(in: .whitespaces) ?? s.artist
            counts[primary, default: []].append(s)
        }
        let topArtists = counts.sorted { $0.value.count > $1.value.count }.prefix(4)
        for (idx, item) in topArtists.enumerated() {
            if let seed = item.value.first {
                result.append(MixCardItem(
                    id: "radio_\(item.key)_\(idx)",
                    number: idx + 1,
                    title: "\(item.key) Radio",
                    subtitle: "\(item.key) & similar artists...",
                    coverArtId: seed.coverArtId,
                    badgeHex: radioColors[idx % radioColors.count],
                    songs: item.value,
                    isArtistRadio: true,
                    artistName: item.key,
                    seedSong: seed
                ))
            }
        }
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                // Header
                HStack {
                    Text(str.greeting)
                        .font(.title.bold())
                        .foregroundColor(.white)
                    Spacer()
                    AirPlayRoutePicker().frame(width: 32, height: 32)
                    Button(action: onRefresh) {
                        Image(systemName: "arrow.clockwise")
                            .font(.title3)
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 6)
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape.fill")
                            .font(.title3)
                            .foregroundColor(.white)
                    }
                }

                // Filter Chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        let labels = [str.filterAll, str.filterYourMixes, str.filterRecent, str.filterMostPlayed, str.filterSelfHosted, str.filterFavorites]
                        ForEach(labels.indices, id: \.self) { idx in
                            Button { selectedFilter = idx } label: {
                                Text(labels[idx])
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(selectedFilter == idx ? .black : .white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(selectedFilter == idx ? accent : Color.appSurfaceLight)
                                    .cornerRadius(20)
                            }
                        }
                    }
                }

                // Quick Grid
                if selectedFilter == 0 && (!playlists.isEmpty || !starred.songs.isEmpty) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        if !starred.songs.isEmpty {
                            Button {
                                onOpenDetail(DetailPagePayload(title: str.likedSongs, subtitle: str.songsCount(starred.songs.count), coverUrl: nil, songs: starred.songs))
                            } label: {
                                HStack(spacing: 10) {
                                    LinearGradient(colors: [Color(hex: 0x450AF5), Color(hex: 0xC4EFD9)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                        .frame(width: 52, height: 52)
                                        .overlay(Image(systemName: "heart.fill").foregroundColor(.white))
                                    Text(str.likedSongs)
                                        .font(.caption.bold())
                                        .foregroundColor(.white)
                                        .lineLimit(2)
                                    Spacer()
                                }
                                .background(Color.appSurfaceLight)
                                .cornerRadius(6)
                            }
                        }
                        ForEach(playlists.prefix(starred.songs.isEmpty ? 4 : 3)) { pl in
                            Button {
                                Task {
                                    let songs = await client.getPlaylistSongs(playlistId: pl.id)
                                    onOpenDetail(DetailPagePayload(title: pl.name, subtitle: str.songsCount(songs.count), coverUrl: client.getCoverArtURL(pl.coverArtId, size: 400), songs: songs))
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    CoverImageView(url: client.getCoverArtURL(pl.coverArtId, size: 200), fallbackIcon: "music.note.list")
                                        .frame(width: 52, height: 52)
                                    Text(pl.name)
                                        .font(.caption.bold())
                                        .foregroundColor(.white)
                                        .lineLimit(2)
                                    Spacer()
                                }
                                .background(Color.appSurfaceLight)
                                .cornerRadius(6)
                            }
                        }
                    }
                }

                // Your mixes (4 Daily Mix + 4 Artist Radio Hero Cards)
                if (selectedFilter == 0 || selectedFilter == 1) && !mixes.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitleBar(title: str.filterYourMixes, accent: accent)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(mixes) { mix in
                                    let badgeColor = Color(hex: mix.badgeHex)
                                    ZStack {
                                        CoverImageView(url: client.getCoverArtURL(mix.coverArtId, size: 600))
                                        LinearGradient(
                                            colors: [Color.black.opacity(0.7), Color.black.opacity(0.15), Color.black.opacity(0.85)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                        VStack(alignment: .leading) {
                                            HStack(alignment: .top) {
                                                VStack(alignment: .leading, spacing: 4) {
                                                    Text(mix.isArtistRadio ? "RADIO" : "MIX \(mix.number)")
                                                        .font(.caption2.weight(.heavy))
                                                        .foregroundColor(.black)
                                                        .padding(.horizontal, 8)
                                                        .padding(.vertical, 3)
                                                        .background(badgeColor)
                                                        .cornerRadius(6)
                                                    Text(mix.title)
                                                        .font(.title3.weight(.heavy))
                                                        .foregroundColor(.white)
                                                        .lineLimit(1)
                                                    Text(mix.isArtistRadio ? str.songsCount(50) : str.songsCount(mix.songs.count))
                                                        .font(.caption)
                                                        .foregroundColor(.white.opacity(0.85))
                                                }
                                                Spacer()
                                                Button {
                                                    if mix.isArtistRadio, let seed = mix.seedSong {
                                                        player.playSingleWithRadio(client: client, song: seed)
                                                    } else {
                                                        player.playQueue(client: client, songs: mix.songs, startIndex: 0)
                                                    }
                                                } label: {
                                                    Image(systemName: "play.fill")
                                                        .foregroundColor(.white)
                                                        .frame(width: 42, height: 42)
                                                        .background(Color.black.opacity(0.55))
                                                        .clipShape(Circle())
                                                }
                                            }
                                            Spacer()
                                            Text(mix.subtitle)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundColor(.white.opacity(0.92))
                                                .lineLimit(2)
                                        }
                                        .padding(16)
                                        VStack {
                                            Spacer()
                                            Rectangle().fill(badgeColor).frame(height: 4)
                                        }
                                    }
                                    .frame(width: 280, height: 280)
                                    .cornerRadius(16)
                                    .onTapGesture {
                                        if mix.isArtistRadio, let seed = mix.seedSong {
                                            Task {
                                                let artistSongs = await client.getArtistSongs(artistId: seed.artistId, artistName: mix.artistName)
                                                let sim = await client.getSimilarSongs(seed: seed, count: 30)
                                                var seen = Set<String>()
                                                let combined = (artistSongs + sim).filter { seen.insert($0.id).inserted }
                                                onOpenDetail(DetailPagePayload(
                                                    title: mix.title,
                                                    subtitle: str.songsCount(combined.count),
                                                    coverUrl: client.getCoverArtURL(mix.coverArtId, size: 500),
                                                    songs: Array(combined.prefix(50))
                                                ))
                                            }
                                        } else {
                                            onOpenDetail(DetailPagePayload(
                                                title: mix.title,
                                                subtitle: mix.subtitle,
                                                coverUrl: client.getCoverArtURL(mix.coverArtId, size: 500),
                                                songs: mix.songs
                                            ))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Recently Played
                if (selectedFilter == 0 || selectedFilter == 2) && !player.recentlyPlayed.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitleBar(title: str.recentlyPlayed, accent: accent)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(player.recentlyPlayed.prefix(15)) { song in
                                    SongSquareCard(
                                        client: client,
                                        song: song,
                                        isCurrent: player.currentSong?.id == song.id,
                                        accent: accent,
                                        showLosslessTag: false
                                    ) {
                                        player.playSingleWithRadio(client: client, song: song)
                                    }
                                }
                            }
                        }
                    }
                }

                // Self-Hosted Lossless
                if (selectedFilter == 0 || selectedFilter == 4) && !losslessSongs.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitleBar(title: str.selfHostedMusic, accent: accent)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(Array(losslessSongs.enumerated()), id: \.element.id) { idx, song in
                                    SongSquareCard(
                                        client: client,
                                        song: song,
                                        isCurrent: player.currentSong?.id == song.id,
                                        accent: accent,
                                        showLosslessTag: true
                                    ) {
                                        player.playQueue(client: client, songs: losslessSongs, startIndex: idx)
                                    }
                                }
                            }
                        }
                    }
                }

                // Recent Albums
                if (selectedFilter == 0 || selectedFilter == 2) && !recentAlbums.isEmpty {
                    AlbumRowSection(title: str.recentAlbums, albums: recentAlbums, client: client, accent: accent, str: str, onOpenDetail: onOpenDetail)
                }

                // Most Played Albums
                if (selectedFilter == 0 || selectedFilter == 3) && !frequentAlbums.isEmpty {
                    AlbumRowSection(title: str.mostPlayed, albums: frequentAlbums, client: client, accent: accent, str: str, onOpenDetail: onOpenDetail)
                }

                // Favorite Songs (4-row swipeable columns!)
                if (selectedFilter == 0 || selectedFilter == 5) && !starred.songs.isEmpty {
                    SwipeableSongGridSection(
                        title: str.favoriteSongs,
                        songs: Array(starred.songs.prefix(20)),
                        client: client,
                        player: player,
                        accent: accent,
                        str: str,
                        actionLabel: str.seeAll,
                        onAction: {
                            onOpenDetail(DetailPagePayload(title: str.likedSongs, subtitle: str.songsCount(starred.songs.count), coverUrl: nil, songs: starred.songs))
                        },
                        onTapSong: { idx, _ in
                            player.playQueue(client: client, songs: starred.songs, startIndex: idx)
                        }
                    )
                }

                // Quick Picks (4-row x 5-col swipeable!)
                if selectedFilter == 0 && !randomSongs.isEmpty {
                    SwipeableSongGridSection(
                        title: str.quickPicks,
                        songs: Array(randomSongs.prefix(20)),
                        client: client,
                        player: player,
                        accent: accent,
                        str: str,
                        actionLabel: str.playAll,
                        onAction: {
                            player.playQueue(client: client, songs: randomSongs, startIndex: 0)
                        },
                        onTapSong: { _, song in
                            player.playSingleWithRadio(client: client, song: song)
                        }
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 130)
        }
        .background(Color.appBg.ignoresSafeArea())
        .navigationBarHidden(true)
    }
}

struct SongSquareCard: View {
    let client: SubsonicClient
    let song: Song
    let isCurrent: Bool
    let accent: Color
    let showLosslessTag: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .bottomLeading) {
                    CoverImageView(url: client.getCoverArtURL(song.coverArtId, size: 400))
                        .frame(width: 136, height: 136)
                        .cornerRadius(8)
                    if showLosslessTag {
                        Text(song.normalizedFormat.isEmpty ? "LOSSLESS" : song.normalizedFormat)
                            .font(.caption2.bold())
                            .foregroundColor(.losslessGold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.75))
                            .cornerRadius(4)
                            .padding(6)
                    }
                }
                Text(song.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(isCurrent ? accent : .white)
                    .lineLimit(1)
                Text(song.artist)
                    .font(.caption)
                    .foregroundColor(.textSecondary)
                    .lineLimit(1)
            }
            .frame(width: 136)
        }
    }
}

struct AlbumRowSection: View {
    let title: String
    let albums: [AlbumItem]
    let client: SubsonicClient
    let accent: Color
    let str: AppStrings
    let onOpenDetail: (DetailPagePayload) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitleBar(title: title, accent: accent)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(albums) { al in
                        Button {
                            Task {
                                let songs = await client.getAlbumSongs(albumId: al.id)
                                onOpenDetail(DetailPagePayload(
                                    title: al.name,
                                    subtitle: al.artist,
                                    coverUrl: client.getCoverArtURL(al.coverArtId, size: 400),
                                    songs: songs
                                ))
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                CoverImageView(url: client.getCoverArtURL(al.coverArtId, size: 400))
                                    .frame(width: 136, height: 136)
                                    .cornerRadius(8)
                                Text(al.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text(al.artist)
                                    .font(.caption)
                                    .foregroundColor(.textSecondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 136)
                        }
                    }
                }
            }
        }
    }
}

struct SwipeableSongGridSection: View {
    let title: String
    let songs: [Song]
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let accent: Color
    let str: AppStrings
    let actionLabel: String
    let onAction: () -> Void
    let onTapSong: (Int, Song) -> Void

    var body: some View {
        let colCount = (songs.count + 3) / 4
        VStack(alignment: .leading, spacing: 14) {
            SectionTitleBar(title: title, accent: accent, actionLabel: actionLabel, onAction: onAction)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(0..<colCount, id: \.self) { colIdx in
                        let start = colIdx * 4
                        let end = min(start + 4, songs.count)
                        VStack(spacing: 10) {
                            ForEach(start..<end, id: \.self) { idx in
                                let song = songs[idx]
                                SongRowView(
                                    client: client,
                                    song: song,
                                    isCurrent: player.currentSong?.id == song.id,
                                    accent: accent,
                                    onTap: { onTapSong(idx, song) },
                                    onAddQueue: {
                                        let added = player.playNextInQueue(client: client, song: song)
                                        player.showToast(added ? str.addedToQueue : str.alreadyInQueue, positive: added)
                                    }
                                )
                            }
                        }
                        .frame(width: 300)
                    }
                }
            }
        }
    }
}

struct SongRowView: View {
    let client: SubsonicClient
    let song: Song
    let isCurrent: Bool
    let accent: Color
    let onTap: () -> Void
    let onAddQueue: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            CoverImageView(url: client.getCoverArtURL(song.coverArtId, size: 200))
                .frame(width: 52, height: 52)
                .cornerRadius(6)
            VStack(alignment: .leading, spacing: 3) {
                Text(song.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(isCurrent ? accent : .white)
                    .lineLimit(1)
                Text(song.durationSec > 0 ? "\(song.artist) • \(formatDuration(song.durationSec))" : song.artist)
                    .font(.caption)
                    .foregroundColor(.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Button(action: onAddQueue) {
                Image(systemName: "text.badge.plus")
                    .foregroundColor(.textSecondary)
                    .padding(8)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

struct SearchTabView: View {
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let str: AppStrings
    let accent: Color

    @State private var query = ""
    @State private var results: [Song] = []
    @State private var history: [String] = PrefsStore.shared.loadSearchHistory()
    @State private var searching = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(str.navSearch)
                .font(.largeTitle.bold())
                .foregroundColor(.white)

            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.textSecondary)
                TextField(str.searchPlaceholder, text: $query)
                    .foregroundColor(.white)
                    .onSubmit { performSearch(query) }
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.textSecondary)
                    }
                }
            }
            .padding(12)
            .background(Color.appSurfaceLight)
            .cornerRadius(12)

            if results.isEmpty && !history.isEmpty && !searching {
                Text(str.recentSearches)
                    .font(.caption.bold())
                    .foregroundColor(.textSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(history, id: \.self) { term in
                            Button {
                                query = term
                                performSearch(term)
                            } label: {
                                Text(term)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.appSurfaceLight)
                                    .cornerRadius(16)
                            }
                        }
                    }
                }
            }

            if searching {
                ProgressView().tint(accent).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(results) { song in
                            SongRowView(
                                client: client,
                                song: song,
                                isCurrent: player.currentSong?.id == song.id,
                                accent: accent,
                                onTap: { player.playSingleWithRadio(client: client, song: song) },
                                onAddQueue: {
                                    let added = player.playNextInQueue(client: client, song: song)
                                    player.showToast(added ? str.addedToQueue : str.alreadyInQueue, positive: added)
                                }
                            )
                        }
                    }
                    .padding(.bottom, 120)
                }
            }
        }
        .padding(16)
        .background(Color.appBg.ignoresSafeArea())
        .navigationBarHidden(true)
    }

    private func performSearch(_ term: String) {
        let q = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        PrefsStore.shared.addSearchHistory(q)
        history = PrefsStore.shared.loadSearchHistory()
        Task {
            searching = true
            results = await client.searchOnline(query: q, songCount: 30)
            searching = false
        }
    }
}

struct LibraryTabView: View {
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let str: AppStrings
    let accent: Color
    let playlists: [PlaylistItem]
    let starred: StarredData
    let artists: [ArtistItem]
    let albums: [AlbumItem]
    let onDeletePlaylist: (PlaylistItem) -> Void
    let onOpenDetail: (DetailPagePayload) -> Void

    @State private var segment = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(str.navLibrary)
                .font(.largeTitle.bold())
                .foregroundColor(.white)

            Picker("", selection: $segment) {
                Text("Playlist").tag(0)
                Text(str.filterFavorites).tag(1)
                Text(str.filterArtists).tag(2)
            }
            .pickerStyle(.segmented)

            ScrollView {
                LazyVStack(spacing: 10) {
                    if segment == 0 {
                        ForEach(playlists) { pl in
                            HStack(spacing: 12) {
                                CoverImageView(url: client.getCoverArtURL(pl.coverArtId, size: 200), fallbackIcon: "music.note.list")
                                    .frame(width: 56, height: 56)
                                    .cornerRadius(8)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(pl.name).font(.headline).foregroundColor(.white).lineLimit(1)
                                    Text(str.songsCount(pl.songCount)).font(.caption).foregroundColor(.textSecondary)
                                }
                                Spacer()
                            }
                            .padding(8)
                            .background(Color.appSurface)
                            .cornerRadius(10)
                            .onTapGesture {
                                Task {
                                    let songs = await client.getPlaylistSongs(playlistId: pl.id)
                                    onOpenDetail(DetailPagePayload(title: pl.name, subtitle: str.songsCount(songs.count), coverUrl: client.getCoverArtURL(pl.coverArtId, size: 400), songs: songs))
                                }
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    onDeletePlaylist(pl)
                                } label: {
                                    Label(str.deletePlaylistLabel, systemImage: "trash")
                                }
                            }
                        }
                    } else if segment == 1 {
                        ForEach(Array(starred.songs.enumerated()), id: \.element.id) { idx, song in
                            SongRowView(
                                client: client,
                                song: song,
                                isCurrent: player.currentSong?.id == song.id,
                                accent: accent,
                                onTap: { player.playQueue(client: client, songs: starred.songs, startIndex: idx) },
                                onAddQueue: {
                                    let added = player.playNextInQueue(client: client, song: song)
                                    player.showToast(added ? str.addedToQueue : str.alreadyInQueue, positive: added)
                                }
                            )
                        }
                    } else {
                        ForEach(artists) { ar in
                            HStack(spacing: 12) {
                                CoverImageView(url: client.getCoverArtURL(ar.coverArtId, size: 200), fallbackIcon: "person.fill")
                                    .frame(width: 52, height: 52)
                                    .clipShape(Circle())
                                Text(ar.name).font(.headline).foregroundColor(.white)
                                Spacer()
                            }
                            .padding(8)
                            .background(Color.appSurface)
                            .cornerRadius(10)
                            .onTapGesture {
                                Task {
                                    let songs = await client.getArtistSongs(artistId: ar.id, artistName: ar.name)
                                    onOpenDetail(DetailPagePayload(title: ar.name, subtitle: str.songsCount(songs.count), coverUrl: client.getCoverArtURL(ar.coverArtId, size: 500), songs: songs))
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 120)
            }
        }
        .padding(16)
        .background(Color.appBg.ignoresSafeArea())
        .navigationBarHidden(true)
    }
}

struct MiniPlayerView: View {
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let song: Song
    let accent: Color
    let onTap: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                CoverImageView(url: client.getCoverArtURL(song.coverArtId, size: 200))
                    .frame(width: 44, height: 44)
                    .cornerRadius(6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.subheadline.weight(.semibold)).foregroundColor(.white).lineLimit(1)
                    Text(song.artist).font(.caption).foregroundColor(.textSecondary).lineLimit(1)
                }
                Spacer()
                Button { player.previous() } label: {
                    Image(systemName: "backward.end.fill").foregroundColor(.white).padding(6)
                }
                Button { player.togglePlayPause() } label: {
                    if player.isBuffering && !player.isPlaying {
                        ProgressView().tint(accent).frame(width: 28, height: 28)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .foregroundColor(.white)
                            .padding(6)
                    }
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.end.fill").foregroundColor(.white).padding(6)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            GeometryReader { geo in
                let pct = player.durationSec > 0 ? min(1, max(0, player.positionSec / player.durationSec)) : 0
                ZStack(alignment: .leading) {
                    Color.white.opacity(0.15)
                    accent.frame(width: geo.size.width * pct)
                }
            }
            .frame(height: 2.5)
        }
        .background(Color.appSurfaceLight)
        .cornerRadius(10)
        .onTapGesture(perform: onTap)
    }
}

struct NowPlayingView: View {
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let str: AppStrings
    let accent: Color
    let onOpenArtist: (Song) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showLyrics = false
    @State private var lyrics: [LyricLine] = []
    @State private var loadingLyrics = false
    @State private var showQueueSheet = false
    @State private var showRelatedSheet = false
    @State private var showAlbumInfoSheet = false
    @State private var showSleepMenu = false
    @State private var dragOffsetX: CGFloat = 0

    var body: some View {
        guard let song = player.currentSong else {
            return AnyView(EmptyView())
        }
        let isStarred = player.starredSongIds.contains(song.id)
        let nextPreview = (player.currentIndex + 1 < player.queue.count) ? player.queue[player.currentIndex + 1] : nil

        return AnyView(
            ZStack {
                LinearGradient(colors: [accent.opacity(0.35), Color.appBg], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()

                VStack(spacing: 14) {
                    // Top Bar
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.down")
                                .font(.title2.bold())
                                .foregroundColor(.white)
                        }
                        Text("\(str.playingFrom) • \(song.album.isEmpty ? "Mirasonic" : song.album)")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.textSecondary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 6)
                        Button {
                            showLyrics.toggle()
                            if showLyrics {
                                Task {
                                    loadingLyrics = true
                                    lyrics = await client.getLyrics(song: song)
                                    loadingLyrics = false
                                }
                            }
                        } label: {
                            Image(systemName: "quote.bubble")
                                .foregroundColor(showLyrics ? accent : .white)
                        }
                        Button { showSleepMenu = true } label: {
                            Image(systemName: "moon.fill")
                                .foregroundColor(player.sleepTimerRemainingSec > 0 ? accent : .white)
                        }
                        .padding(.horizontal, 6)
                        AirPlayRoutePicker().frame(width: 28, height: 28)
                    }

                    Spacer()

                    if showLyrics {
                        if loadingLyrics {
                            ProgressView().tint(accent)
                        } else if lyrics.isEmpty {
                            Text(str.noLyrics).foregroundColor(.textSecondary)
                        } else {
                            ScrollView {
                                VStack(spacing: 14) {
                                    ForEach(lyrics) { line in
                                        Text(line.text)
                                            .font(.title3.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.9))
                                            .multilineTextAlignment(.center)
                                    }
                                }
                                .padding()
                            }
                        }
                    } else {
                        ZStack(alignment: .bottomTrailing) {
                            CoverImageView(url: client.getCoverArtURL(song.coverArtId, size: 600))
                                .aspectRatio(1, contentMode: .fit)
                                .cornerRadius(14)
                                .offset(x: dragOffsetX)
                                .gesture(
                                    DragGesture()
                                        .onChanged { v in
                                            if abs(v.translation.width) > abs(v.translation.height) {
                                                dragOffsetX = v.translation.width * 0.45
                                            }
                                        }
                                        .onEnded { v in
                                            if v.translation.width < -80 {
                                                player.next()
                                            } else if v.translation.width > 80 {
                                                player.previous()
                                            }
                                            withAnimation(.spring()) { dragOffsetX = 0 }
                                        }
                                )
                            Button { showAlbumInfoSheet = true } label: {
                                Image(systemName: "info.circle.fill")
                                    .font(.title2)
                                    .foregroundColor(.white)
                                    .background(Color.black.opacity(0.55).clipShape(Circle()))
                            }
                            .padding(10)
                        }
                        .padding(.horizontal, 12)
                    }

                    Spacer()

                    // Title + Artist + Favorite
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Button { showRelatedSheet = true } label: {
                                    HStack(spacing: 4) {
                                        Text(song.title)
                                            .font(.title2.bold())
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Image(systemName: "chevron.right")
                                            .font(.subheadline)
                                            .foregroundColor(.textSecondary)
                                    }
                                }
                                Button { onOpenArtist(song) } label: {
                                    Text(song.artist)
                                        .font(.subheadline)
                                        .foregroundColor(.textSecondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            Button { player.toggleStar(client: client, song: song) } label: {
                                Image(systemName: isStarred ? "heart.fill" : "heart")
                                    .font(.title2)
                                    .foregroundColor(isStarred ? accent : .white)
                            }
                        }

                        Text(song.qualityBadgeText)
                            .font(.caption2.bold())
                            .foregroundColor(song.isLossless ? .losslessGold : .white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.12))
                            .cornerRadius(12)
                    }

                    // Seek Slider
                    VStack(spacing: 4) {
                        Slider(
                            value: Binding(
                                get: { player.positionSec },
                                set: { player.seek(to: $0) }
                            ),
                            in: 0...max(player.durationSec, 1)
                        )
                        .tint(.white)
                        HStack {
                            Text(formatDuration(Int(player.positionSec)))
                                .font(.caption2).foregroundColor(.textSecondary)
                            Spacer()
                            Text(formatDuration(Int(player.durationSec)))
                                .font(.caption2).foregroundColor(.textSecondary)
                        }
                    }

                    // Transport Controls
                    HStack {
                        Button { player.shuffleEnabled.toggle() } label: {
                            Image(systemName: "shuffle")
                                .font(.title3)
                                .foregroundColor(player.shuffleEnabled ? accent : .textSecondary)
                        }
                        Spacer()
                        Button { player.previous() } label: {
                            Image(systemName: "backward.end.fill").font(.title).foregroundColor(.white)
                        }
                        Spacer()
                        Button { player.togglePlayPause() } label: {
                            ZStack {
                                Circle().fill(Color.white).frame(width: 64, height: 64)
                                if player.isBuffering && !player.isPlaying {
                                    ProgressView().tint(.black)
                                } else {
                                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.title)
                                        .foregroundColor(.black)
                                }
                            }
                        }
                        Spacer()
                        Button { player.next() } label: {
                            Image(systemName: "forward.end.fill").font(.title).foregroundColor(.white)
                        }
                        Spacer()
                        Button { player.repeatMode.cycle() } label: {
                            Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.title3)
                                .foregroundColor(player.repeatMode == .off ? .textSecondary : accent)
                        }
                    }
                    .padding(.vertical, 4)

                    // Bottom Swipe-Up Queue Bar
                    VStack(spacing: 6) {
                        Capsule().fill(Color.white.opacity(0.4)).frame(width: 36, height: 4)
                        Text(nextPreview != nil ? "\(str.upNext): \(nextPreview!.title) • \(nextPreview!.artist)" : str.swipeUpQueueHint)
                            .font(.caption)
                            .foregroundColor(.textSecondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(14)
                    .onTapGesture { showQueueSheet = true }
                    .gesture(
                        DragGesture().onEnded { v in
                            if v.translation.height < -35 { showQueueSheet = true }
                        }
                    )
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .sheet(isPresented: $showQueueSheet) {
                QueueSheetView(client: client, player: player, str: str, accent: accent)
            }
            .sheet(isPresented: $showRelatedSheet) {
                RelatedSongsSheetView(seed: song, client: client, player: player, str: str, accent: accent)
            }
            .sheet(isPresented: $showAlbumInfoSheet) {
                AlbumInfoSheetView(song: song, client: client, player: player, str: str, accent: accent)
            }
            .confirmationDialog(str.sleepTimerTitle, isPresented: $showSleepMenu) {
                Button("15 min") { player.setSleepTimer(minutes: 15) }
                Button("30 min") { player.setSleepTimer(minutes: 30) }
                Button("45 min") { player.setSleepTimer(minutes: 45) }
                Button("60 min") { player.setSleepTimer(minutes: 60) }
                if player.sleepTimerRemainingSec > 0 {
                    Button(str.sleepTimerOff, role: .destructive) { player.setSleepTimer(minutes: 0) }
                }
            }
        )
    }
}

struct QueueSheetView: View {
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let str: AppStrings
    let accent: Color
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 6) {
                Text(str.queueHint)
                    .font(.caption)
                    .foregroundColor(.textSecondary)
                    .padding(.horizontal, 16)

                ScrollViewReader { proxy in
                    List {
                        ForEach(Array(player.queue.enumerated()), id: \.element.id) { idx, song in
                            let isCurrent = (idx == player.currentIndex)
                            let isPlayed = (player.currentIndex >= 0 && idx < player.currentIndex)
                            HStack(spacing: 10) {
                                ZStack {
                                    CoverImageView(url: client.getCoverArtURL(song.coverArtId, size: 200))
                                    if isPlayed {
                                        Color.black.opacity(0.62)
                                    }
                                }
                                .frame(width: 44, height: 44)
                                .cornerRadius(6)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(isCurrent ? accent : (isPlayed ? .textSecondary.opacity(0.45) : .white))
                                        .lineLimit(1)
                                    Text(song.artist)
                                        .font(.caption)
                                        .foregroundColor(isPlayed ? .textSecondary.opacity(0.32) : .textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .id(idx)
                            .listRowBackground(isCurrent ? accent.opacity(0.18) : (isPlayed ? Color(hex: 0x0A0A0A) : Color.appSurface))
                            .contentShape(Rectangle())
                            .onTapGesture { player.jumpToQueueIndex(idx) }
                        }
                        .onDelete { offsets in
                            if let first = offsets.first {
                                player.removeQueueAtAndRefill(first)
                            }
                        }
                        .onMove { src, dst in
                            player.moveQueueItems(from: src, to: dst)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .onAppear {
                        if player.currentIndex >= 0 {
                            proxy.scrollTo(player.currentIndex, anchor: .top)
                        }
                    }
                    .onChange(of: player.currentIndex) { newIdx in
                        if newIdx >= 0 {
                            withAnimation { proxy.scrollTo(newIdx, anchor: .top) }
                        }
                    }
                }
            }
            .background(Color.appBg.ignoresSafeArea())
            .navigationTitle("\(str.upNext) (\(player.queue.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { EditButton() }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(str.closeLabel) { dismiss() }
                }
            }
        }
    }
}

struct RelatedSongsSheetView: View {
    let seed: Song
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let str: AppStrings
    let accent: Color
    @Environment(\.dismiss) private var dismiss
    @State private var related: [Song] = []
    @State private var loading = true

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    ProgressView().tint(accent)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(Array(related.enumerated()), id: \.element.id) { idx, song in
                                SongRowView(
                                    client: client,
                                    song: song,
                                    isCurrent: player.currentSong?.id == song.id,
                                    accent: accent,
                                    onTap: {
                                        player.playQueue(client: client, songs: related, startIndex: idx)
                                        dismiss()
                                    },
                                    onAddQueue: {
                                        let added = player.playNextInQueue(client: client, song: song)
                                        player.showToast(added ? str.addedToQueue : str.alreadyInQueue, positive: added)
                                    }
                                )
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(Color.appBg.ignoresSafeArea())
            .navigationTitle(str.relatedTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(str.closeLabel) { dismiss() } } }
            .task {
                related = await client.getSimilarSongs(seed: seed, count: 18)
                loading = false
            }
        }
    }
}

struct AlbumInfoSheetView: View {
    let song: Song
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let str: AppStrings
    let accent: Color
    @Environment(\.dismiss) private var dismiss
    @State private var tracks: [Song] = []
    @State private var loading = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        CoverImageView(url: client.getCoverArtURL(song.coverArtId, size: 400))
                            .frame(width: 84, height: 84)
                            .cornerRadius(10)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(song.album.isEmpty ? song.title : song.album)
                                .font(.headline.bold()).foregroundColor(.white)
                            Text(song.artist).font(.subheadline).foregroundColor(.textSecondary)
                            Text(song.qualityBadgeText).font(.caption2.bold()).foregroundColor(.losslessGold)
                        }
                    }
                    if !tracks.isEmpty {
                        Button {
                            player.playQueue(client: client, songs: tracks, startIndex: 0)
                            dismiss()
                        } label: {
                            Label(str.playAlbum, systemImage: "play.fill")
                                .font(.subheadline.bold())
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(accent)
                                .cornerRadius(20)
                        }
                    }
                    if loading {
                        ProgressView().tint(accent).frame(maxWidth: .infinity)
                    } else {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, t in
                            SongRowView(
                                client: client,
                                song: t,
                                isCurrent: player.currentSong?.id == t.id,
                                accent: accent,
                                onTap: {
                                    player.playQueue(client: client, songs: tracks, startIndex: idx)
                                    dismiss()
                                },
                                onAddQueue: {
                                    let added = player.playNextInQueue(client: client, song: t)
                                    player.showToast(added ? str.addedToQueue : str.alreadyInQueue, positive: added)
                                }
                            )
                        }
                    }
                }
                .padding(16)
            }
            .background(Color.appBg.ignoresSafeArea())
            .navigationTitle(str.albumInfoTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(str.closeLabel) { dismiss() } } }
            .task {
                if !song.albumId.isEmpty {
                    tracks = await client.getAlbumSongs(albumId: song.albumId)
                } else {
                    tracks = [song]
                }
                loading = false
            }
        }
    }
}

struct SongDetailSheet: View {
    let payload: DetailPagePayload
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let str: AppStrings
    let accent: Color
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let url = payload.coverUrl {
                        CoverImageView(url: url)
                            .frame(width: 180, height: 180)
                            .cornerRadius(12)
                            .frame(maxWidth: .infinity)
                    }
                    VStack(spacing: 4) {
                        Text(payload.title).font(.title2.bold()).foregroundColor(.white).multilineTextAlignment(.center)
                        Text(payload.subtitle).font(.caption).foregroundColor(.textSecondary)
                    }
                    .frame(maxWidth: .infinity)

                    if !payload.songs.isEmpty {
                        Button {
                            player.playQueue(client: client, songs: payload.songs, startIndex: 0)
                            dismiss()
                        } label: {
                            Label(str.playAll, systemImage: "play.fill")
                                .font(.subheadline.bold())
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(accent)
                                .cornerRadius(22)
                        }
                    }

                    LazyVStack(spacing: 10) {
                        ForEach(Array(payload.songs.enumerated()), id: \.element.id) { idx, song in
                            SongRowView(
                                client: client,
                                song: song,
                                isCurrent: player.currentSong?.id == song.id,
                                accent: accent,
                                onTap: {
                                    player.playQueue(client: client, songs: payload.songs, startIndex: idx)
                                    dismiss()
                                },
                                onAddQueue: {
                                    let added = player.playNextInQueue(client: client, song: song)
                                    player.showToast(added ? str.addedToQueue : str.alreadyInQueue, positive: added)
                                }
                            )
                        }
                    }
                }
                .padding(16)
            }
            .background(Color.appBg.ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(str.closeLabel) { dismiss() } } }
        }
    }
}

struct SettingsView: View {
    let client: SubsonicClient
    @ObservedObject var player: PlayerManager
    let str: AppStrings
    let accent: Color
    let onRefresh: () -> Void
    let onLogout: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(str.serverSection) {
                    Text(client.config.cleanUrl).font(.footnote)
                    Text("\(str.accountLabel): \(client.config.username)").foregroundColor(.textSecondary)
                    Button(str.logoutLabel, role: .destructive) { onLogout() }
                }

                Section(str.languageSection) {
                    Picker(str.languageSection, selection: Binding(
                        get: { player.settings.language },
                        set: { var s = player.settings; s.language = $0; player.updateSettings(s) }
                    )) {
                        Text("Tiếng Việt").tag("vi")
                        Text("English").tag("en")
                    }
                    .pickerStyle(.segmented)
                }

                Section(str.themeSection) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(AppThemeColor.allCases) { t in
                                let selected = player.settings.themeId == t.id
                                Circle()
                                    .fill(t.color)
                                    .frame(width: 36, height: 36)
                                    .overlay(
                                        selected ? Circle().stroke(Color.white, lineWidth: 3) : nil
                                    )
                                    .overlay(
                                        selected ? Image(systemName: "checkmark").foregroundColor(.black).font(.caption.bold()) : nil
                                    )
                                    .onTapGesture {
                                        var s = player.settings
                                        s.themeId = t.id
                                        player.updateSettings(s)
                                    }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section(str.qualitySection) {
                    Picker(str.qualitySection, selection: Binding(
                        get: { player.settings.maxBitRateKbps },
                        set: { var s = player.settings; s.maxBitRateKbps = $0; player.updateSettings(s) }
                    )) {
                        Text(str.qualityOriginal).tag(0)
                        Text(str.quality320).tag(320)
                        Text(str.quality256).tag(256)
                        Text(str.quality192).tag(192)
                        Text(str.quality128).tag(128)
                    }
                }

                Section {
                    Toggle(str.autoRadioTitle, isOn: Binding(
                        get: { player.settings.autoPlaySimilar },
                        set: { var s = player.settings; s.autoPlaySimilar = $0; player.updateSettings(s) }
                    ))
                    Button(str.clearHistoryBtn) {
                        player.clearLocalHistory()
                    }
                    if !player.settings.hiddenPlaylistIds.isEmpty {
                        Button(str.restoreHiddenPlaylists(player.settings.hiddenPlaylistIds.count)) {
                            var s = player.settings
                            s.hiddenPlaylistIds = []
                            player.updateSettings(s)
                            onRefresh()
                        }
                    }
                }

                Section {
                    Text("KhoaFy iOS v1.0.0 • Native SwiftUI + AVPlayer + Mirasonic")
                        .font(.caption)
                        .foregroundColor(.textSecondary)
                }
            }
            .navigationTitle(str.settingsTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(str.closeLabel) { dismiss() } } }
        }
    }
}
