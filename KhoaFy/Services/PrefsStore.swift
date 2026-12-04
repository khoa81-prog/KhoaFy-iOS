import Foundation
import Network

final class NetworkMonitor {
    static let shared = NetworkMonitor()
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.khoa.khoafy.netmon")
    private(set) var isWifiOrWired: Bool = true
    private(set) var isConstrained: Bool = false

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.isWifiOrWired = path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)
            self?.isConstrained = path.isConstrained
        }
        monitor.start(queue: queue)
    }
}

final class PrefsStore {
    static let shared = PrefsStore()
    private let defaults = UserDefaults.standard

    private let kConfig = "khoafy_server_config_v1"
    private let kSettings = "khoafy_app_settings_v1"
    private let kSettingsInit = "khoafy_settings_initialized_v1"
    private let kDownloaded = "khoafy_downloaded_songs_v1"
    private let kRecentSongs = "khoafy_recent_songs_v1"
    private let kRecentSearches = "khoafy_recent_searches_v1"

    private init() {}

    func saveConfig(_ config: ServerConfig) {
        if let data = try? JSONEncoder().encode(config) {
            defaults.set(data, forKey: kConfig)
        }
    }

    func loadConfig() -> ServerConfig? {
        guard let data = defaults.data(forKey: kConfig),
              let cfg = try? JSONDecoder().decode(ServerConfig.self, from: data),
              cfg.isValid else { return nil }
        return cfg
    }

    func clearConfig() {
        defaults.removeObject(forKey: kConfig)
    }

    func hasSavedSettings() -> Bool {
        defaults.bool(forKey: kSettingsInit)
    }

    func saveSettings(_ settings: AppSettings) {
        defaults.set(true, forKey: kSettingsInit)
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: kSettings)
        }
    }

    func loadSettings() -> AppSettings {
        guard let data = defaults.data(forKey: kSettings),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return s
    }

    func loadDownloadedSongs() -> [Song] {
        guard let data = defaults.data(forKey: kDownloaded),
              let list = try? JSONDecoder().decode([Song].self, from: data) else { return [] }
        return list
    }

    func saveDownloadedSong(_ song: Song) {
        var list = loadDownloadedSongs().filter { $0.id != song.id }
        list.insert(song, at: 0)
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: kDownloaded)
        }
    }

    func removeDownloadedSong(_ songId: String) {
        let list = loadDownloadedSongs().filter { $0.id != songId }
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: kDownloaded)
        }
    }

    func clearDownloadedSongs() {
        defaults.removeObject(forKey: kDownloaded)
    }

    func loadRecentlyPlayed() -> [Song] {
        guard let data = defaults.data(forKey: kRecentSongs),
              let list = try? JSONDecoder().decode([Song].self, from: data) else { return [] }
        return list
    }

    func recordRecentlyPlayed(_ song: Song) {
        var list = loadRecentlyPlayed().filter { $0.id != song.id }
        list.insert(song, at: 0)
        if list.count > 30 { list = Array(list.prefix(30)) }
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: kRecentSongs)
        }
    }

    func loadRecentSearches() -> [String] {
        defaults.stringArray(forKey: kRecentSearches) ?? []
    }

    func addRecentSearch(_ q: String) {
        let clean = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        var list = loadRecentSearches().filter { $0.caseInsensitiveCompare(clean) != .orderedSame }
        list.insert(clean, at: 0)
        if list.count > 12 { list = Array(list.prefix(12)) }
        defaults.set(list, forKey: kRecentSearches)
    }

    func resolveEffectiveBitRateKbps(_ settings: AppSettings) -> Int {
        let isWifi = NetworkMonitor.shared.isWifiOrWired
        let configured = isWifi ? settings.wifiBitRateKbps : settings.mobileBitRateKbps
        if configured >= 0 { return configured }
        if isWifi { return 0 }
        return NetworkMonitor.shared.isConstrained ? 192 : 256
    }

    func exportSettingsJson(_ settings: AppSettings) -> String {
        let dict: [String: Any] = [
            "v": 1,
            "wifiBitRateKbps": settings.wifiBitRateKbps,
            "mobileBitRateKbps": settings.mobileBitRateKbps,
            "autoPlaySimilar": settings.autoPlaySimilar,
            "language": settings.language,
            "hiddenPlaylistIds": settings.hiddenPlaylistIds,
            "themeId": settings.themeId,
            "uiStyle": settings.uiStyle,
            "waveformSeekBar": settings.waveformSeekBar,
            "crossfadeSeconds": settings.crossfadeSeconds,
            "syncPlayQueue": settings.syncPlayQueue,
            "audioCacheMaxMb": settings.audioCacheMaxMb,
            "aurralUrl": settings.aurralUrl,
            "enableLrcLib": settings.enableLrcLib
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }

    func importSettingsJson(_ raw: String, fallback: AppSettings) -> AppSettings? {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var s = fallback
        if let v = obj["wifiBitRateKbps"] as? Int { s.wifiBitRateKbps = v }
        if let v = obj["mobileBitRateKbps"] as? Int { s.mobileBitRateKbps = v }
        if let v = obj["autoPlaySimilar"] as? Bool { s.autoPlaySimilar = v }
        if let v = obj["language"] as? String, !v.isEmpty { s.language = v }
        if let v = obj["themeId"] as? String, !v.isEmpty { s.themeId = v }
        if let v = obj["uiStyle"] as? String, !v.isEmpty { s.uiStyle = v }
        if let v = obj["waveformSeekBar"] as? Bool { s.waveformSeekBar = v }
        if let v = obj["crossfadeSeconds"] as? Int { s.crossfadeSeconds = max(0, min(10, v)) }
        if let v = obj["syncPlayQueue"] as? Bool { s.syncPlayQueue = v }
        if let v = obj["audioCacheMaxMb"] as? Int { s.audioCacheMaxMb = v }
        if let v = obj["aurralUrl"] as? String { s.aurralUrl = v }
        if let v = obj["enableLrcLib"] as? Bool { s.enableLrcLib = v }
        if let v = obj["hiddenPlaylistIds"] as? [String] { s.hiddenPlaylistIds = v }
        return s
    }
}
