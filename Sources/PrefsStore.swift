import Foundation

final class PrefsStore {
    static let shared = PrefsStore()
    private let defaults = UserDefaults.standard

    private init() {}

    func saveConfig(_ config: ServerConfig) {
        if let data = try? JSONEncoder().encode(config) {
            defaults.set(data, forKey: "khoafy_server_config")
        }
    }

    func loadConfig() -> ServerConfig? {
        guard let data = defaults.data(forKey: "khoafy_server_config"),
              let cfg = try? JSONDecoder().decode(ServerConfig.self, from: data),
              cfg.isValid else {
            return nil
        }
        return cfg
    }

    func clearConfig() {
        defaults.removeObject(forKey: "khoafy_server_config")
    }

    func currentUserKey() -> String {
        guard let cfg = loadConfig() else { return "default" }
        let safeUser = cfg.username.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        return "\(cfg.cleanUrl.lowercased().hashValue)_\(safeUser)"
    }

    func saveSettings(_ settings: AppSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: "khoafy_settings_\(currentUserKey())")
        }
    }

    func loadSettings() -> AppSettings {
        guard let data = defaults.data(forKey: "khoafy_settings_\(currentUserKey())"),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return s
    }

    func loadRecentlyPlayed() -> [Song] {
        guard let data = defaults.data(forKey: "khoafy_recent_\(currentUserKey())"),
              let list = try? JSONDecoder().decode([Song].self, from: data) else {
            return []
        }
        return list
    }

    func addRecentlyPlayed(_ song: Song) {
        var current = loadRecentlyPlayed()
        current.removeAll { $0.id == song.id }
        current.insert(song, at: 0)
        let trimmed = Array(current.prefix(25))
        if let data = try? JSONEncoder().encode(trimmed) {
            defaults.set(data, forKey: "khoafy_recent_\(currentUserKey())")
        }
    }

    func seedRecentlyPlayedIfEmpty(_ songs: [Song]) -> [Song] {
        let existing = loadRecentlyPlayed()
        if !existing.isEmpty || songs.isEmpty { return existing }
        var seen = Set<String>()
        let unique = songs.filter { seen.insert($0.id).inserted }
        let trimmed = Array(unique.prefix(20))
        if let data = try? JSONEncoder().encode(trimmed) {
            defaults.set(data, forKey: "khoafy_recent_\(currentUserKey())")
        }
        return trimmed
    }

    func clearRecentlyPlayed() {
        defaults.removeObject(forKey: "khoafy_recent_\(currentUserKey())")
    }

    func loadSearchHistory() -> [String] {
        defaults.stringArray(forKey: "khoafy_search_\(currentUserKey())") ?? []
    }

    func addSearchHistory(_ query: String) {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        var current = loadSearchHistory()
        current.removeAll { $0.caseInsensitiveCompare(clean) == .orderedSame }
        current.insert(clean, at: 0)
        defaults.set(Array(current.prefix(10)), forKey: "khoafy_search_\(currentUserKey())")
    }

    func clearSearchHistory() {
        defaults.removeObject(forKey: "khoafy_search_\(currentUserKey())")
    }
}
