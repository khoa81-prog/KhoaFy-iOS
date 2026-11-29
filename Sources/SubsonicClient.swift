import Foundation
import CryptoKit

final class SubsonicClient {
    let config: ServerConfig
    private let session: URLSession

    init(config: ServerConfig) {
        self.config = config
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 18
        cfg.timeoutIntervalForResource = 60
        cfg.httpMaximumConnectionsPerHost = 6
        self.session = URLSession(configuration: cfg)
    }

    private func md5Hex(_ text: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func authQueryItems() -> [URLQueryItem] {
        let salt = String(UUID().uuidString.prefix(8)).lowercased()
        let token = md5Hex(config.password + salt)
        return [
            URLQueryItem(name: "u", value: config.username),
            URLQueryItem(name: "t", value: token),
            URLQueryItem(name: "s", value: salt),
            URLQueryItem(name: "v", value: "1.16.1"),
            URLQueryItem(name: "c", value: "KhoaFy-iOS"),
            URLQueryItem(name: "f", value: "json")
        ]
    }

    private func buildURL(endpoint: String, extra: [String: String] = [:]) -> URL? {
        guard var comps = URLComponents(string: "\(config.cleanUrl)/rest/\(endpoint)") else { return nil }
        var items = authQueryItems()
        for (k, v) in extra {
            items.append(URLQueryItem(name: k, value: v))
        }
        comps.queryItems = items
        return comps.url
    }

    func getCoverArtURL(_ coverArtId: String?, size: Int = 400) -> URL? {
        guard let id = coverArtId, !id.isEmpty else { return nil }
        return buildURL(endpoint: "getCoverArt.view", extra: ["id": id, "size": "\(size)"])
    }

    func getStreamURL(songId: String, maxBitRateKbps: Int = 0) -> URL? {
        var extra: [String: String] = ["id": songId]
        if maxBitRateKbps > 0 {
            extra["maxBitRate"] = "\(maxBitRateKbps)"
            extra["format"] = "mp3"
        }
        return buildURL(endpoint: "stream.view", extra: extra)
    }

    private func getSubsonicJSON(endpoint: String, extra: [String: String] = [:]) async throws -> [String: Any] {
        guard let url = buildURL(endpoint: endpoint, extra: extra) else {
            throw URLError(.badURL)
        }
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "Subsonic", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sub = json["subsonic-response"] as? [String: Any] else {
            throw NSError(domain: "Subsonic", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid JSON response"])
        }
        if (sub["status"] as? String) != "ok" {
            let errObj = sub["error"] as? [String: Any]
            let msg = errObj?["message"] as? String ?? "Authentication failed"
            throw NSError(domain: "Subsonic", code: -2, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        return sub
    }

    func ping() async -> Result<Void, Error> {
        do {
            _ = try await getSubsonicJSON(endpoint: "ping.view")
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    func scrobble(songId: String) async {
        _ = try? await getSubsonicJSON(endpoint: "scrobble.view", extra: ["id": songId, "submission": "true"])
    }

    func starSong(songId: String) async {
        _ = try? await getSubsonicJSON(endpoint: "star.view", extra: ["id": songId])
    }

    func unstarSong(songId: String) async {
        _ = try? await getSubsonicJSON(endpoint: "unstar.view", extra: ["id": songId])
    }

    func deletePlaylist(id: String) async {
        _ = try? await getSubsonicJSON(endpoint: "deletePlaylist.view", extra: ["id": id])
    }

    func getRandomSongs(size: Int = 20) async -> [Song] {
        guard let sub = try? await getSubsonicJSON(endpoint: "getRandomSongs.view", extra: ["size": "\(size)"]),
              let obj = sub["randomSongs"] as? [String: Any],
              let arr = obj["song"] as? [[String: Any]] else { return [] }
        return parseSongs(arr)
    }

    func getRandomSelfHostedLosslessSongs(size: Int = 20) async -> [Song] {
        let pool = await getRandomSongs(size: 160)
        var seen = Set<String>()
        let lossless = pool.filter { $0.isLossless && seen.insert($0.id).inserted }
        return Array(lossless.prefix(size))
    }

    func getAlbumList(type: String, size: Int = 15) async -> [AlbumItem] {
        guard let sub = try? await getSubsonicJSON(endpoint: "getAlbumList2.view", extra: ["type": type, "size": "\(size)"]),
              let obj = sub["albumList2"] as? [String: Any],
              let arr = obj["album"] as? [[String: Any]] else { return [] }
        return parseAlbums(arr)
    }

    func getAlbumSongs(albumId: String) async -> [Song] {
        guard let sub = try? await getSubsonicJSON(endpoint: "getAlbum.view", extra: ["id": albumId]),
              let obj = sub["album"] as? [String: Any],
              let arr = obj["song"] as? [[String: Any]] else { return [] }
        return parseSongs(arr)
    }

    func getPlaylists() async -> [PlaylistItem] {
        guard let sub = try? await getSubsonicJSON(endpoint: "getPlaylists.view"),
              let obj = sub["playlists"] as? [String: Any],
              let arr = obj["playlist"] as? [[String: Any]] else { return [] }
        return arr.compactMap { o in
            guard let id = o["id"] as? String, !id.isEmpty else { return nil }
            let name = (o["name"] as? String) ?? "Playlist"
            let count = (o["songCount"] as? Int) ?? 0
            let cover = (o["coverArt"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return PlaylistItem(id: id, name: name, songCount: count, coverArtId: cover)
        }
    }

    func getPlaylistSongs(playlistId: String) async -> [Song] {
        guard let sub = try? await getSubsonicJSON(endpoint: "getPlaylist.view", extra: ["id": playlistId]),
              let obj = sub["playlist"] as? [String: Any],
              let arr = obj["entry"] as? [[String: Any]] else { return [] }
        return parseSongs(arr)
    }

    func getStarred2() async -> StarredData {
        guard let sub = try? await getSubsonicJSON(endpoint: "getStarred2.view"),
              let obj = sub["starred2"] as? [String: Any] else { return StarredData() }
        let songs = parseSongs(obj["song"] as? [[String: Any]] ?? [])
        let albums = parseAlbums(obj["album"] as? [[String: Any]] ?? [])
        let artists = parseArtists(obj["artist"] as? [[String: Any]] ?? [])
        return StarredData(songs: songs, albums: albums, artists: artists)
    }

    func getArtists() async -> [ArtistItem] {
        guard let sub = try? await getSubsonicJSON(endpoint: "getArtists.view"),
              let obj = sub["artists"] as? [String: Any],
              let indices = obj["index"] as? [[String: Any]] else { return [] }
        var result: [ArtistItem] = []
        for idx in indices {
            if let arr = idx["artist"] as? [[String: Any]] {
                result.append(contentsOf: parseArtists(arr))
            }
        }
        return result
    }

    func searchOnline(query: String, songCount: Int = 30) async -> [Song] {
        guard let sub = try? await getSubsonicJSON(
            endpoint: "search3.view",
            extra: ["query": query, "songCount": "\(songCount)", "albumCount": "0", "artistCount": "0"]
        ),
        let obj = sub["searchResult3"] as? [String: Any],
        let arr = obj["song"] as? [[String: Any]] else { return [] }
        return parseSongs(arr)
    }

    func getSimilarSongs(seed: Song, count: Int = 20) async -> [Song] {
        var collected: [Song] = []
        var seen = Set<String>([seed.id])

        func appendUnique(_ list: [Song]) {
            for s in list {
                if seen.insert(s.id).inserted {
                    collected.append(s)
                }
            }
        }

        if let sub = try? await getSubsonicJSON(endpoint: "getSimilarSongs2.view", extra: ["id": seed.id, "count": "\(count)"]),
           let obj = sub["similarSongs2"] as? [String: Any],
           let arr = obj["song"] as? [[String: Any]] {
            appendUnique(parseSongs(arr))
        }

        if collected.count < 5,
           let sub = try? await getSubsonicJSON(endpoint: "getSimilarSongs.view", extra: ["id": seed.id, "count": "\(count)"]),
           let obj = sub["similarSongs"] as? [String: Any],
           let arr = obj["song"] as? [[String: Any]] {
            appendUnique(parseSongs(arr))
        }

        if collected.count < 8 && !seed.artist.isEmpty {
            let searched = await searchOnline(query: seed.artist, songCount: 20)
            appendUnique(searched)
        }

        if collected.count < 5 {
            let randoms = await getRandomSongs(size: count)
            appendUnique(randoms)
        }

        return Array(collected.prefix(count))
    }

    private func songMatchesArtist(_ song: Song, targetArtist: String) -> Bool {
        let target = targetArtist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if target.isEmpty { return true }
        let af = song.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if af == target { return true }
        if af.contains(target) { return true }
        let tf = song.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if tf.hasPrefix("\(target) |") || tf.hasPrefix("\(target) -") { return true }
        return false
    }

    func getArtistSongs(artistId: String, artistName: String) async -> [Song] {
        var collected: [Song] = []
        var seen = Set<String>()

        func addFiltered(_ list: [Song]) {
            for s in list where songMatchesArtist(s, targetArtist: artistName) {
                if seen.insert(s.id).inserted {
                    collected.append(s)
                }
            }
        }

        if !artistName.isEmpty,
           let sub = try? await getSubsonicJSON(endpoint: "getTopSongs.view", extra: ["artist": artistName, "count": "40"]),
           let obj = sub["topSongs"] as? [String: Any],
           let arr = obj["song"] as? [[String: Any]] {
            addFiltered(parseSongs(arr))
        }

        if !artistId.isEmpty,
           let sub = try? await getSubsonicJSON(endpoint: "getArtist.view", extra: ["id": artistId]),
           let obj = sub["artist"] as? [String: Any],
           let albumsArr = obj["album"] as? [[String: Any]] {
            let albums = parseAlbums(albumsArr)
            for al in albums.prefix(8) {
                let songs = await getAlbumSongs(albumId: al.id)
                addFiltered(songs)
            }
        }

        if collected.count < 15 && !artistName.isEmpty {
            let searched = await searchOnline(query: artistName, songCount: 35)
            addFiltered(searched)
        }

        return collected
    }

    func getLyrics(song: Song) async -> [LyricLine] {
        // 1. OpenSubsonic getLyricsBySongId.view
        if let sub = try? await getSubsonicJSON(endpoint: "getLyricsBySongId.view", extra: ["id": song.id]),
           let lyricsList = sub["lyricsList"] as? [String: Any],
           let structured = lyricsList["structuredLyrics"] as? [[String: Any]],
           let first = structured.first,
           let lines = first["line"] as? [[String: Any]] {
            let parsed: [LyricLine] = lines.compactMap { l in
                guard let text = l["value"] as? String else { return nil }
                let start = (l["start"] as? NSNumber)?.int64Value
                return LyricLine(timeMs: start, text: text)
            }
            if !parsed.isEmpty { return parsed }
        }

        // 2. Legacy getLyrics.view
        if let sub = try? await getSubsonicJSON(endpoint: "getLyrics.view", extra: ["artist": song.artist, "title": song.title]),
           let lyricsObj = sub["lyrics"] as? [String: Any],
           let raw = lyricsObj["value"] as? String, !raw.isEmpty {
            return raw.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .map { LyricLine(timeMs: nil, text: $0) }
        }
        return []
    }

    private func parseSongs(_ arr: [[String: Any]]) -> [Song] {
        arr.compactMap { o in
            guard let id = o["id"] as? String, !id.isEmpty else { return nil }
            let cover = (o["coverArt"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? id
            return Song(
                id: id,
                title: (o["title"] as? String) ?? "Untitled",
                artist: (o["artist"] as? String) ?? "Unknown Artist",
                album: (o["album"] as? String) ?? "",
                coverArtId: cover,
                durationSec: (o["duration"] as? Int) ?? 0,
                suffix: (o["suffix"] as? String) ?? "",
                bitRate: (o["bitRate"] as? Int) ?? 0,
                samplingRate: (o["samplingRate"] as? Int) ?? 0,
                bitDepth: (o["bitDepth"] as? Int) ?? 0,
                contentType: (o["contentType"] as? String) ?? "",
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
            let name = (o["name"] as? String) ?? (o["title"] as? String) ?? "Album"
            let artist = (o["artist"] as? String) ?? ""
            let cover = (o["coverArt"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? id
            let count = (o["songCount"] as? Int) ?? 0
            return AlbumItem(id: id, name: name, artist: artist, coverArtId: cover, songCount: count)
        }
    }

    private func parseArtists(_ arr: [[String: Any]]) -> [ArtistItem] {
        arr.compactMap { o in
            guard let id = o["id"] as? String, !id.isEmpty else { return nil }
            let name = (o["name"] as? String) ?? "Artist"
            let count = (o["albumCount"] as? Int) ?? 0
            let cover = (o["coverArt"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return ArtistItem(id: id, name: name, albumCount: count, coverArtId: cover)
        }
    }
}
