import Foundation
import CryptoKit

final class SubsonicClient {
    let config: ServerConfig
    private let session: URLSession
    private let salt: String
    private let token: String
    private var hddCache: (Date, HddLibraryData)?

    var isAdminUser: Bool { config.isAdmin }

    init(config: ServerConfig) {
        self.config = config
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 18
        cfg.timeoutIntervalForResource = 60
        cfg.httpAdditionalHeaders = ["User-Agent": "KhoaFy/1.8.7 (iOS)"]
        self.session = URLSession(configuration: cfg)
        let s = UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10)
        self.salt = String(s)
        self.token = Self.md5(config.password + self.salt)
    }

    private static func md5(_ str: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(str.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func buildUrl(endpoint: String, params: [(String, String)] = []) -> URL? {
        let base = config.url.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard var comps = URLComponents(string: "\(base)/rest/\(endpoint)") else { return nil }
        var items: [URLQueryItem] = [
            URLQueryItem(name: "u", value: config.username),
            URLQueryItem(name: "t", value: token),
            URLQueryItem(name: "s", value: salt),
            URLQueryItem(name: "v", value: "1.16.1"),
            URLQueryItem(name: "c", value: "KhoaFyIOS"),
            URLQueryItem(name: "f", value: "json")
        ]
        for (k, v) in params {
            items.append(URLQueryItem(name: k, value: v))
        }
        comps.queryItems = items
        return comps.url
    }

    func coverArtURL(id: String?, size: Int = 300) -> URL? {
        guard let cid = id, !cid.isEmpty else { return nil }
        return buildUrl(endpoint: "getCoverArt.view", params: [("id", cid), ("size", "\(size)")])
    }

    func streamURL(songId: String, maxBitRateKbps: Int) -> URL? {
        var params: [(String, String)] = [("id", songId)]
        if maxBitRateKbps > 0 {
            params.append(("maxBitRate", "\(maxBitRateKbps)"))
        }
        return buildUrl(endpoint: "stream.view", params: params)
    }

    private func getJson(endpoint: String, params: [(String, String)] = []) async throws -> [String: Any] {
        guard let url = buildUrl(endpoint: endpoint, params: params) else {
            throw NSError(domain: "KhoaFy", code: -1, userInfo: [NSLocalizedDescriptionKey: "URL máy chủ không hợp lệ"])
        }
        let (data, resp) = try await session.data(from: url)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "KhoaFy", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sub = root["subsonic-response"] as? [String: Any] else {
            throw NSError(domain: "KhoaFy", code: -2, userInfo: [NSLocalizedDescriptionKey: "Phản hồi Subsonic không hợp lệ"])
        }
        if (sub["status"] as? String) != "ok" {
            let errObj = sub["error"] as? [String: Any]
            let msg = (errObj?["message"] as? String) ?? "Lỗi máy chủ"
            throw NSError(domain: "KhoaFy", code: -3, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        return sub
    }

    func ping() async -> Result<Int, Error> {
        let start = Date()
        do {
            _ = try await getJson(endpoint: "ping.view")
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            return .success(ms)
        } catch {
            return .failure(error)
        }
    }

    func saveUserSettingsToServer(_ settingsJson: String) async -> Result<Void, Error> {
        guard let url = buildUrl(endpoint: "saveUserPrefs.view") else {
            return .failure(NSError(domain: "KhoaFy", code: -1, userInfo: [NSLocalizedDescriptionKey: "URL không hợp lệ"]))
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let encoded = settingsJson.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? settingsJson
        req.httpBody = "data=\(encoded)".data(using: .utf8)
        do {
            let (data, resp) = try await session.data(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw NSError(domain: "KhoaFy", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
            }
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let sub = root["subsonic-response"] as? [String: Any],
                  (sub["status"] as? String) == "ok" else {
                throw NSError(domain: "KhoaFy", code: -4, userInfo: [NSLocalizedDescriptionKey: "Máy chủ chưa bật tính năng lưu cấu hình (K36)"])
            }
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    func loadUserSettingsFromServer() async -> Result<String?, Error> {
        do {
            let sub = try await getJson(endpoint: "getUserPrefs.view")
            let raw = (sub["data"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return .success(raw.hasPrefix("{") ? raw : nil)
        } catch {
            return .failure(error)
        }
    }

    func getAlbumList(type: String, size: Int = 15) async -> [AlbumItem] {
        guard let sub = try? await getJson(endpoint: "getAlbumList2.view", params: [("type", type), ("size", "\(size)")]),
              let al2 = sub["albumList2"] as? [String: Any],
              let arr = al2["album"] as? [[String: Any]] else { return [] }
        return parseAlbums(arr)
    }

    private func isCompilationLabel(artist: String, albumName: String) -> Bool {
        let aLow = artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let nLow = albumName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if aLow.isEmpty { return true }
        let vaArtists = ["various", "various artists", "v.a", "va", "nhiều ca sĩ", "nhieu ca si", "tổng hợp", "tong hop", "unknown", "unknown artist", "album", "nghệ sĩ"]
        if vaArtists.contains(aLow) || aLow.contains("various") || aLow.contains("nhiều ca sĩ") || aLow.contains("nhieu ca si") { return true }
        let hints = ["tuyển tập", "tuyen tap", "liên khúc", "lien khuc", "various", "compilation", "nhiều ca sĩ", "nhieu ca si", "soundtrack", "nhạc phim", "nhac phim"]
        return hints.contains(where: { nLow.contains($0) })
    }

    func songMatchesArtist(_ song: Song, targetArtist: String) -> Bool {
        let target = targetArtist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if target.isEmpty { return true }
        let af = song.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if af == target || af.contains(target) { return true }
        let tf = song.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if tf.hasPrefix("\(target) |") || tf.hasPrefix("\(target) -") { return true }
        return false
    }

    func getAlbumSongs(albumId: String, expectedArtist: String = "", expectedAlbumName: String = "") async -> [Song] {
        guard let sub = try? await getJson(endpoint: "getAlbum.view", params: [("id", albumId)]),
              let alObj = sub["album"] as? [String: Any],
              let arr = alObj["song"] as? [[String: Any]] else { return [] }
        let songs = parseSongs(arr).map { s -> Song in
            var copy = s
            copy.title = stripHddPrefix(s.title)
            copy.album = stripHddPrefix(s.album)
            return copy
        }
        let effArtist = expectedArtist.isEmpty ? ((alObj["artist"] as? String) ?? "") : expectedArtist
        let effAlbum = stripHddPrefix(expectedAlbumName.isEmpty ? ((alObj["name"] as? String) ?? "") : expectedAlbumName)
        if songs.count <= 1 || isCompilationLabel(artist: effArtist, albumName: effAlbum) {
            return songs
        }
        let matched = songs.filter { songMatchesArtist($0, targetArtist: effArtist) }
        let unmatched = songs.filter { !songMatchesArtist($0, targetArtist: effArtist) }
        if matched.isEmpty || unmatched.isEmpty { return songs }
        let distinctUnrelated = Set(unmatched.map { $0.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty }).count
        let hasForeignAlbum = !effAlbum.isEmpty && unmatched.contains { !$0.album.isEmpty && $0.album.caseInsensitiveCompare(effAlbum) != .orderedSame }
        return (distinctUnrelated >= 2 || hasForeignAlbum) ? matched : songs
    }

    func getPlaylists() async -> [PlaylistItem] {
        guard let sub = try? await getJson(endpoint: "getPlaylists.view"),
              let pls = sub["playlists"] as? [String: Any],
              let arr = pls["playlist"] as? [[String: Any]] else { return [] }
        return arr.compactMap { o in
            guard let id = o["id"] as? String, !id.isEmpty else { return nil }
            return PlaylistItem(
                id: id,
                name: (o["name"] as? String) ?? "Playlist",
                songCount: (o["songCount"] as? Int) ?? 0,
                coverArtId: (o["coverArt"] as? String)
            )
        }
    }

    func getPlaylistSongs(playlistId: String) async -> [Song] {
        guard let sub = try? await getJson(endpoint: "getPlaylist.view", params: [("id", playlistId)]),
              let pl = sub["playlist"] as? [String: Any],
              let arr = pl["entry"] as? [[String: Any]] else { return [] }
        return parseSongs(arr)
    }

    func getStarred2() async -> StarredData {
        guard let sub = try? await getJson(endpoint: "getStarred2.view"),
              let st = sub["starred2"] as? [String: Any] else { return StarredData() }
        return StarredData(
            songs: parseSongs(st["song"] as? [[String: Any]] ?? []),
            albums: parseAlbums(st["album"] as? [[String: Any]] ?? []),
            artists: parseArtists(st["artist"] as? [[String: Any]] ?? [])
        )
    }

    func getArtists() async -> [ArtistItem] {
        guard let sub = try? await getJson(endpoint: "getArtists.view"),
              let arts = sub["artists"] as? [String: Any],
              let idxs = arts["index"] as? [[String: Any]] else { return [] }
        var out: [ArtistItem] = []
        for idx in idxs {
            if let arr = idx["artist"] as? [[String: Any]] {
                out.append(contentsOf: parseArtists(arr))
            }
        }
        return out
    }

    func getArtistSongs(artistId: String, artistName: String) async -> [Song] {
        var collected: [Song] = []
        var seenIds = Set<String>()
        if !artistName.isEmpty,
           let sub = try? await getJson(endpoint: "getTopSongs.view", params: [("artist", artistName), ("count", "50")]),
           let ts = sub["topSongs"] as? [String: Any],
           let arr = ts["song"] as? [[String: Any]] {
            for s in parseSongs(arr) where songMatchesArtist(s, targetArtist: artistName) {
                if seenIds.insert(s.id).inserted { collected.append(s) }
            }
        }
        if collected.count < 15 && !artistId.isEmpty,
           let sub = try? await getJson(endpoint: "getArtist.view", params: [("id", artistId)]),
           let ar = sub["artist"] as? [String: Any],
           let alArr = ar["album"] as? [[String: Any]] {
            for al in parseAlbums(alArr).prefix(4) {
                let songs = await getAlbumSongs(albumId: al.id, expectedArtist: artistName, expectedAlbumName: al.name)
                for s in songs where seenIds.insert(s.id).inserted {
                    collected.append(s)
                }
            }
        }
        return collected
    }

    func getRandomSongs(size: Int = 25) async -> [Song] {
        guard let sub = try? await getJson(endpoint: "getRandomSongs.view", params: [("size", "\(size)")]),
              let rs = sub["randomSongs"] as? [String: Any],
              let arr = rs["song"] as? [[String: Any]] else { return [] }
        return parseSongs(arr)
    }

    func searchOnline(query: String, songCount: Int = 35) async -> [Song] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        guard let sub = try? await getJson(endpoint: "search3.view", params: [
            ("query", q), ("songCount", "\(songCount)"), ("albumCount", "0"), ("artistCount", "0")
        ]),
              let sr = sub["searchResult3"] as? [String: Any],
              let arr = sr["song"] as? [[String: Any]] else { return [] }
        return parseSongs(arr)
    }

    func searchAll(query: String) async -> (albums: [AlbumItem], artists: [ArtistItem], songs: [Song]) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return ([], [], []) }
        guard let sub = try? await getJson(endpoint: "search3.view", params: [
            ("query", q), ("songCount", "40"), ("albumCount", "20"), ("artistCount", "15")
        ]),
              let sr = sub["searchResult3"] as? [String: Any] else { return ([], [], []) }
        let albums = parseAlbums(sr["album"] as? [[String: Any]] ?? [])
        let artists = parseArtists(sr["artist"] as? [[String: Any]] ?? [])
        let songs = parseSongs(sr["song"] as? [[String: Any]] ?? [])
        return (albums, artists, songs)
    }

    private func isHddId(_ id: String, coverArtId: String?) -> Bool {
        let li = id.lowercased()
        let lc = (coverArtId ?? "").lowercased()
        return li.hasPrefix("hdd") || lc.hasPrefix("hdd")
    }

    func getHddLibrary(forceRefresh: Bool = false) async -> HddLibraryData {
        if !forceRefresh, let (ts, cached) = hddCache, Date().timeIntervalSince(ts) < 900, (!cached.songs.isEmpty || !cached.albums.isEmpty) {
            return cached
        }
        var albumMap: [String: AlbumItem] = [:]
        var artistMap: [String: ArtistItem] = [:]
        var songMap: [String: Song] = [:]

        let pageSize = 500
        var offset = 0
        while offset < 2500 {
            guard let sub = try? await getJson(endpoint: "search3.view", params: [
                ("query", ""),
                ("artistCount", "\(pageSize)"), ("artistOffset", "\(offset)"),
                ("albumCount", "\(pageSize)"), ("albumOffset", "\(offset)"),
                ("songCount", "\(pageSize)"), ("songOffset", "\(offset)")
            ]),
                  let sr = sub["searchResult3"] as? [String: Any] else { break }

            let als = parseAlbums(sr["album"] as? [[String: Any]] ?? [])
            let ars = parseArtists(sr["artist"] as? [[String: Any]] ?? [])
            let sgs = parseSongs(sr["song"] as? [[String: Any]] ?? [])

            for a in als where isHddId(a.id, coverArtId: a.coverArtId) {
                var c = a; c.name = stripHddPrefix(a.name); albumMap[c.id] = c
            }
            for ar in ars where isHddId(ar.id, coverArtId: ar.coverArtId) {
                artistMap[ar.id] = ar
            }
            for s in sgs where !s.isOnlineSource || isHddId(s.id, coverArtId: s.coverArtId) {
                var c = s; c.title = stripHddPrefix(s.title); c.album = stripHddPrefix(s.album); songMap[c.id] = c
            }
            if als.count < pageSize && sgs.count < pageSize { break }
            offset += pageSize
        }

        let sortedSongs = songMap.values.sorted { normalizeVnSearch($0.title) < normalizeVnSearch($1.title) }
        var sortedAlbums = albumMap.values.sorted { normalizeVnSearch($0.name) < normalizeVnSearch($1.name) }
        if sortedAlbums.isEmpty {
            let grouped = Dictionary(grouping: sortedSongs.filter { !$0.albumId.isEmpty && !$0.album.isEmpty }, by: { $0.albumId })
            sortedAlbums = grouped.compactMap { (alId, list) -> AlbumItem? in
                guard let first = list.first else { return nil }
                return AlbumItem(id: alId, name: first.album, artist: first.artist, coverArtId: first.coverArtId, songCount: list.count)
            }.sorted { normalizeVnSearch($0.name) < normalizeVnSearch($1.name) }
        }
        let sortedArtists = artistMap.values.sorted { normalizeVnSearch($0.name) < normalizeVnSearch($1.name) }
        let data = HddLibraryData(albums: sortedAlbums, artists: sortedArtists, songs: sortedSongs)
        if !sortedSongs.isEmpty || !sortedAlbums.isEmpty {
            hddCache = (Date(), data)
        }
        return data
    }

    private func extractHddFolderKeys(_ path: String) -> (String, String) {
        let parts = path.replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard parts.count >= 2 else { return ("", "") }
        let generic: Set<String> = ["music", "audio", "hdd", "data", "media", "flac", "lossless", "share", "mnt", "storage", "downloads", "download", "library", "songs", "albums"]
        let dirs = parts.dropLast()
        let leaf = dirs.last.map { $0.lowercased() }.flatMap { generic.contains($0) ? nil : $0 } ?? ""
        let parent = dirs.dropLast().last.map { $0.lowercased() }.flatMap { generic.contains($0) ? nil : $0 } ?? ""
        return (leaf, parent)
    }

    func getSimilarSongs(seed: Song, count: Int = 25) async -> [Song] {
        let targetSource = seed.musicSource
        let seedArtist = seed.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasValidArtist = !seedArtist.isEmpty && !["nghệ sĩ không rõ", "unknown artist", "various artists"].contains(seedArtist.lowercased())

        func normTitle(_ t: String) -> String {
            normalizeVnSearch(stripHddPrefix(t))
        }
        let seedTitleNorm = normTitle(seed.title)

        if targetSource == .hdd {
            let lib = await getHddLibrary(forceRefresh: false)
            let allHdd = lib.songs.filter { $0.musicSource == .hdd && $0.id != seed.id }
            let (seedLeaf, seedParent) = extractHddFolderKeys(seed.path)
            let seedGenre = seed.genre.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let genericGenres: Set<String> = ["", "unknown", "other", "misc", "music", "audio"]

            var seenTitles: Set<String> = [seedTitleNorm]
            var sameArtistPool: [Song] = []
            var secondaryPool: [Song] = []

            if hasValidArtist {
                for s in allHdd.filter({ songMatchesArtist($0, targetArtist: seedArtist) }).shuffled() {
                    let tn = normTitle(s.title)
                    if seenTitles.insert(tn).inserted { sameArtistPool.append(s) }
                }
            }
            if !seedLeaf.isEmpty || !seedParent.isEmpty {
                var cap: [String: Int] = [:]
                for s in allHdd.shuffled() {
                    let tn = normTitle(s.title)
                    if seenTitles.contains(tn) { continue }
                    let (leaf, parent) = extractHddFolderKeys(s.path)
                    let sameDir = (!seedLeaf.isEmpty && (leaf == seedLeaf || parent == seedLeaf)) ||
                        (!seedParent.isEmpty && (parent == seedParent || leaf == seedParent))
                    if sameDir {
                        let ak = s.artist.lowercased()
                        if (cap[ak] ?? 0) < 3 {
                            cap[ak] = (cap[ak] ?? 0) + 1
                            seenTitles.insert(tn)
                            secondaryPool.append(s)
                        }
                    }
                }
            }
            if !genericGenres.contains(seedGenre) {
                var cap: [String: Int] = [:]
                for s in allHdd.filter({ $0.genre.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == seedGenre }).shuffled() {
                    let tn = normTitle(s.title)
                    if seenTitles.contains(tn) { continue }
                    let ak = s.artist.lowercased()
                    if (cap[ak] ?? 0) < 2 {
                        cap[ak] = (cap[ak] ?? 0) + 1
                        seenTitles.insert(tn)
                        secondaryPool.append(s)
                    }
                }
            }
            if sameArtistPool.count + secondaryPool.count < count,
               let sub = try? await getJson(endpoint: "getSimilarSongs2.view", params: [("id", seed.id), ("count", "\(count * 2)")]),
               let sim = sub["similarSongs2"] as? [String: Any],
               let arr = sim["song"] as? [[String: Any]] {
                for s in parseSongs(arr) where s.musicSource == .hdd && s.id != seed.id {
                    let tn = normTitle(s.title)
                    if seenTitles.insert(tn).inserted {
                        if hasValidArtist && songMatchesArtist(s, targetArtist: seedArtist) {
                            sameArtistPool.append(s)
                        } else {
                            secondaryPool.append(s)
                        }
                    }
                }
            }
            return interleave(primary: sameArtistPool, secondary: secondaryPool, limit: count)
        }

        func prioritizeOnline(_ list: [Song]) -> [Song] {
            let onlineOnly = list.filter { $0.musicSource != .hdd }
            let exact = onlineOnly.filter { $0.musicSource == targetSource }
            let other = onlineOnly.filter { $0.musicSource != targetSource }
            return exact.count >= 12 ? exact : (exact + other)
        }

        var artistPool: [Song] = []
        var rawSimilar: [Song] = []

        if hasValidArtist,
           let topSub = try? await getJson(endpoint: "getTopSongs.view", params: [("artist", seedArtist), ("count", "30")]),
           let ts = topSub["topSongs"] as? [String: Any],
           let arr = ts["song"] as? [[String: Any]] {
            artistPool = prioritizeOnline(parseSongs(arr)).filter {
                $0.id != seed.id && normTitle($0.title) != seedTitleNorm && songMatchesArtist($0, targetArtist: seedArtist)
            }
        }

        if let simSub = try? await getJson(endpoint: "getSimilarSongs2.view", params: [("id", seed.id), ("count", "\(max(35, count * 2))")]),
           let sim = simSub["similarSongs2"] as? [String: Any],
           let arr = sim["song"] as? [[String: Any]] {
            rawSimilar = prioritizeOnline(parseSongs(arr)).filter {
                $0.id != seed.id && normTitle($0.title) != seedTitleNorm
            }
        }

        var seenTitles: Set<String> = [seedTitleNorm]
        var cleanSimilar: [Song] = []
        var perArtistCap: [String: Int] = [:]

        for s in rawSimilar {
            let tn = normTitle(s.title)
            if seenTitles.contains(tn) { continue }
            if hasValidArtist && songMatchesArtist(s, targetArtist: seedArtist) {
                seenTitles.insert(tn)
                artistPool.append(s)
                continue
            }
            let ak = s.artist.lowercased()
            if (perArtistCap[ak] ?? 0) >= 2 { continue }
            perArtistCap[ak] = (perArtistCap[ak] ?? 0) + 1
            seenTitles.insert(tn)
            cleanSimilar.append(s)
        }

        if artistPool.count + cleanSimilar.count < count && hasValidArtist {
            let extra = prioritizeOnline(await searchOnline(query: seedArtist, songCount: 35))
            for s in extra where s.id != seed.id {
                let tn = normTitle(s.title)
                if seenTitles.contains(tn) { continue }
                seenTitles.insert(tn)
                if songMatchesArtist(s, targetArtist: seedArtist) {
                    artistPool.append(s)
                } else {
                    cleanSimilar.append(s)
                }
            }
        }

        var uniqueArtist: [Song] = []
        var seenA = Set<String>()
        for s in artistPool.shuffled() where seenA.insert(s.id).inserted {
            uniqueArtist.append(s)
        }
        return interleave(primary: uniqueArtist, secondary: cleanSimilar, limit: count)
    }

    private func interleave(primary: [Song], secondary: [Song], limit: Int) -> [Song] {
        var result: [Song] = []
        var seen = Set<String>()
        var ai = 0
        var si = 0
        while result.count < limit && (ai < primary.count || si < secondary.count) {
            if ai < primary.count {
                let t = primary[ai]; ai += 1
                if seen.insert(t.id).inserted { result.append(t) }
            }
            if result.count >= limit { break }
            for _ in 0..<2 {
                if result.count < limit && si < secondary.count {
                    let t = secondary[si]; si += 1
                    if seen.insert(t.id).inserted { result.append(t) }
                }
            }
        }
        return result
    }

    func starSong(_ songId: String) async -> Bool {
        (try? await getJson(endpoint: "star.view", params: [("id", songId)])) != nil
    }

    func unstarSong(_ songId: String) async -> Bool {
        (try? await getJson(endpoint: "unstar.view", params: [("id", songId)])) != nil
    }

    func addSongToPlaylist(playlistId: String, song: Song) async -> Result<AddToPlaylistResult, Error> {
        let existing = await getPlaylistSongs(playlistId: playlistId)
        let targetTitle = stripHddPrefix(song.title).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let targetArtist = song.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isDup = existing.contains { ex in
            ex.id == song.id || (!targetTitle.isEmpty &&
                stripHddPrefix(ex.title).trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == targetTitle &&
                ex.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == targetArtist)
        }
        if isDup { return .success(.alreadyExists) }
        do {
            _ = try await getJson(endpoint: "updatePlaylist.view", params: [("playlistId", playlistId), ("songIdToAdd", song.id)])
            return .success(.added)
        } catch {
            return .failure(error)
        }
    }

    func createPlaylist(name: String, songIds: [String]) async -> Result<Void, Error> {
        var params: [(String, String)] = [("name", name.trimmingCharacters(in: .whitespacesAndNewlines))]
        for id in songIds { params.append(("songId", id)) }
        do {
            _ = try await getJson(endpoint: "createPlaylist.view", params: params)
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    func removeSongFromPlaylist(playlistId: String, songIndex: Int) async -> Result<Void, Error> {
        do {
            _ = try await getJson(endpoint: "updatePlaylist.view", params: [
                ("playlistId", playlistId),
                ("songIndexToRemove", "\(songIndex)")
            ])
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    func removeDuplicatesFromPlaylist(playlistId: String, currentSongs: [Song]) async -> Result<Int, Error> {
        var seenIds = Set<String>()
        var seenMeta = Set<String>()
        var dupIndices: [Int] = []
        for (idx, s) in currentSongs.enumerated() {
            let tk = stripHddPrefix(s.title).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let ak = s.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let mk = tk.isEmpty ? "" : "\(tk)|||\(ak)"
            let dup = !seenIds.insert(s.id).inserted || (!mk.isEmpty && !seenMeta.insert(mk).inserted)
            if dup { dupIndices.append(idx) }
        }
        if dupIndices.isEmpty { return .success(0) }
        var params: [(String, String)] = [("playlistId", playlistId)]
        for idx in dupIndices { params.append(("songIndexToRemove", "\(idx)")) }
        do {
            _ = try await getJson(endpoint: "updatePlaylist.view", params: params)
            return .success(dupIndices.count)
        } catch {
            return .failure(error)
        }
    }

    func deletePlaylist(playlistId: String) async -> Bool {
        (try? await getJson(endpoint: "deletePlaylist.view", params: [("id", playlistId)])) != nil
    }

    func deleteHddSong(songId: String, songPath: String) async -> Result<Void, Error> {
        guard isAdminUser else {
            return .failure(NSError(domain: "KhoaFy", code: 403, userInfo: [NSLocalizedDescriptionKey: "Chỉ tài khoản admin mới có quyền xóa nhạc trên HDD"]))
        }
        var params: [(String, String)] = [("id", songId)]
        if !songPath.isEmpty { params.append(("path", songPath)) }
        do {
            _ = try await getJson(endpoint: "deleteHddSong.view", params: params)
            hddCache = nil
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    func savePlayQueue(songIds: [String], currentId: String, positionMs: Int) async {
        guard !songIds.isEmpty, !currentId.isEmpty else { return }
        var params: [(String, String)] = songIds.prefix(40).map { ("id", $0) }
        params.append(("current", currentId))
        params.append(("position", "\(max(0, positionMs))"))
        _ = try? await getJson(endpoint: "savePlayQueue.view", params: params)
    }

    func getPlayQueue() async -> RemotePlayQueue? {
        guard let sub = try? await getJson(endpoint: "getPlayQueue.view"),
              let pq = sub["playQueue"] as? [String: Any],
              let arr = pq["entry"] as? [[String: Any]] else { return nil }
        let songs = parseSongs(arr)
        guard !songs.isEmpty else { return nil }
        return RemotePlayQueue(
            currentId: (pq["current"] as? String) ?? songs[0].id,
            positionMs: (pq["position"] as? Int) ?? 0,
            songs: songs,
            changedBy: (pq["changedBy"] as? String) ?? ""
        )
    }

    func fetchLyrics(for song: Song, enableLrcLib: Bool) async -> [LyricLine] {
        if let sub = try? await getJson(endpoint: "getLyricsBySongId.view", params: [("id", song.id)]),
           let list = sub["lyricsList"] as? [String: Any],
           let arr = list["structuredLyrics"] as? [[String: Any]],
           let first = arr.first,
           let lines = first["line"] as? [[String: Any]] {
            let parsed: [LyricLine] = lines.compactMap { l in
                guard let txt = l["value"] as? String, !txt.isEmpty else { return nil }
                let start = (l["start"] as? Int) ?? 0
                return LyricLine(timeMs: start, text: txt)
            }
            if !parsed.isEmpty { return parsed }
        }
        guard enableLrcLib else { return [] }
        let cleanTitle = stripHddPrefix(song.title)
        var comps = URLComponents(string: "https://lrclib.net/api/get")
        comps?.queryItems = [
            URLQueryItem(name: "track_name", value: cleanTitle),
            URLQueryItem(name: "artist_name", value: song.artist)
        ]
        if let url = comps?.url,
           let (data, _) = try? await session.data(from: url),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let synced = obj["syncedLyrics"] as? String, !synced.isEmpty {
                let parsed = parseLrc(synced)
                if !parsed.isEmpty { return parsed }
            }
            if let plain = obj["plainLyrics"] as? String, !plain.isEmpty {
                return plain.components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .map { LyricLine(timeMs: 0, text: $0) }
            }
        }
        return []
    }

    private func parseLrc(_ lrc: String) -> [LyricLine] {
        var result: [LyricLine] = []
        let pattern = #"\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\](.*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        for rawLine in lrc.components(separatedBy: .newlines) {
            let ns = rawLine as NSString
            let matches = regex.matches(in: rawLine, range: NSRange(location: 0, length: ns.length))
            for m in matches {
                let minVal = Int(ns.substring(with: m.range(at: 1))) ?? 0
                let secVal = Int(ns.substring(with: m.range(at: 2))) ?? 0
                var msVal = 0
                if m.range(at: 3).location != NSNotFound {
                    let frac = ns.substring(with: m.range(at: 3))
                    msVal = frac.count == 2 ? (Int(frac) ?? 0) * 10 : (Int(frac) ?? 0)
                }
                let text = ns.substring(with: m.range(at: 4)).trimmingCharacters(in: .whitespaces)
                if !text.isEmpty {
                    result.append(LyricLine(timeMs: (minVal * 60 + secVal) * 1000 + msVal, text: text))
                }
            }
        }
        return result.sorted { $0.timeMs < $1.timeMs }
    }

    private func parseSongs(_ arr: [[String: Any]]) -> [Song] {
        arr.compactMap { o in
            guard let id = o["id"] as? String, !id.isEmpty else { return nil }
            return Song(
                id: id,
                title: (o["title"] as? String) ?? "Unknown",
                artist: (o["artist"] as? String) ?? "Unknown Artist",
                album: (o["album"] as? String) ?? "",
                coverArtId: o["coverArt"] as? String,
                durationSec: (o["duration"] as? Int) ?? 0,
                suffix: (o["suffix"] as? String) ?? "",
                bitRate: (o["bitRate"] as? Int) ?? 0,
                samplingRate: (o["samplingRate"] as? Int) ?? 0,
                bitDepth: (o["bitDepth"] as? Int) ?? 0,
                contentType: (o["contentType"] as? String) ?? "",
                path: (o["path"] as? String) ?? "",
                albumId: (o["albumId"] as? String) ?? "",
                artistId: (o["artistId"] as? String) ?? "",
                year: (o["year"] as? Int) ?? 0,
                genre: (o["genre"] as? String) ?? ""
            )
        }
    }

    private func parseAlbums(_ arr: [[String: Any]]) -> [AlbumItem] {
        arr.compactMap { o in
            guard let id = o["id"] as? String, !id.isEmpty else { return nil }
            return AlbumItem(
                id: id,
                name: (o["name"] as? String) ?? (o["title"] as? String) ?? "Album",
                artist: (o["artist"] as? String) ?? "",
                coverArtId: o["coverArt"] as? String,
                songCount: (o["songCount"] as? Int) ?? 0
            )
        }
    }

    private func parseArtists(_ arr: [[String: Any]]) -> [ArtistItem] {
        arr.compactMap { o in
            guard let id = o["id"] as? String, !id.isEmpty else { return nil }
            return ArtistItem(
                id: id,
                name: (o["name"] as? String) ?? "Nghệ sĩ",
                albumCount: (o["albumCount"] as? Int) ?? 0,
                coverArtId: o["coverArt"] as? String
            )
        }
    }
}
