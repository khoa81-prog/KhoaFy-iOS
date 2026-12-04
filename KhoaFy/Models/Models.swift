import Foundation
import SwiftUI

enum MusicSource: String, Codable, Equatable {
    case hdd
    case youtubeMusic
    case youtube
}

struct ServerConfig: Codable, Equatable {
    var url: String
    var username: String
    var password: String

    var isValid: Bool {
        !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !password.isEmpty
    }

    var isAdmin: Bool {
        username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "admin"
    }
}

struct AppSettings: Codable, Equatable {
    var wifiBitRateKbps: Int = 0         // 0 = Lossless / Original (default on Wi-Fi), -1 = Automatic
    var mobileBitRateKbps: Int = -1      // -1 = Automatic (default on Mobile), 0 = Lossless, 128..320
    var autoPlaySimilar: Bool = true
    var language: String = "vi"          // "vi" or "en"
    var uiStyle: String = "material_you" // "classic", "liquid_glass", "material_you"
    var themeId: String = "cover_art"    // "cover_art" (default) or preset id
    var waveformSeekBar: Bool = true
    var crossfadeSeconds: Int = 0        // 0, 2, 4, 6, 8
    var syncPlayQueue: Bool = false
    var audioCacheMaxMb: Int = 1536      // 512, 1024, 1536, 2048, 3072
    var aurralUrl: String = ""
    var enableLrcLib: Bool = true
    var hiddenPlaylistIds: [String] = []
}

struct Song: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var title: String
    var artist: String
    var album: String
    var coverArtId: String?
    var durationSec: Int
    var suffix: String = ""
    var bitRate: Int = 0
    var samplingRate: Int = 0
    var bitDepth: Int = 0
    var contentType: String = ""
    var path: String = ""
    var albumId: String = ""
    var artistId: String = ""
    var year: Int = 0
    var genre: String = ""

    var normalizedFormat: String {
        let s = suffix.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if !s.isEmpty { return s }
        let ct = contentType.lowercased()
        if ct.contains("flac") { return "FLAC" }
        if ct.contains("wav") { return "WAV" }
        if ct.contains("alac") { return "ALAC" }
        if ct.contains("opus") { return "OPUS" }
        if ct.contains("mp4") || ct.contains("aac") || ct.contains("m4a") { return "M4A" }
        if ct.contains("mpeg") || ct.contains("mp3") { return "MP3" }
        if ct.contains("ogg") { return "OGG" }
        return ""
    }

    var isLossless: Bool {
        let fmt = normalizedFormat
        if ["FLAC", "WAV", "ALAC", "AIFF", "APE", "DSF", "DFF", "WV"].contains(fmt) { return true }
        let lp = path.lowercased()
        if [".flac", ".wav", ".alac", ".aiff", ".ape", ".dsf", ".dff", ".wv"].contains(where: { lp.hasSuffix($0) }) {
            return true
        }
        return bitRate >= 500
    }

    var isOnlineSource: Bool {
        let lowId = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lowCov = (coverArtId ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lowId.hasPrefix("hdd") || lowCov.hasPrefix("hdd") { return false }
        let lowGenre = genre.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isYtVidId = lowId.count == 11 && lowId.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        return lowId.hasPrefix("yt") || lowCov.hasPrefix("yt") ||
            lowId.hasPrefix("youtube") || lowId.hasPrefix("sc_") ||
            lowId.hasPrefix("ext_") || lowGenre.contains("youtube") || isYtVidId
    }

    var musicSource: MusicSource {
        let lowId = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lowCov = (coverArtId ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lowId.hasPrefix("hdd") || lowCov.hasPrefix("hdd") || !isOnlineSource {
            return .hdd
        }
        let lowGenre = genre.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lowPath = path.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lowGenre.contains("youtube music") || lowPath.contains("youtube music") || lowId.hasPrefix("ytm_") {
            return .youtubeMusic
        }
        let isYt = lowGenre == "youtube" ||
            lowId.hasPrefix("yt_") ||
            (lowPath.contains("youtube/") && !lowPath.contains("youtube music"))
        return isYt ? .youtube : .youtubeMusic
    }

    func qualityBadgeLabel(maxBitRateSetting: Int = 0) -> String {
        if maxBitRateSetting > 0 && (bitRate == 0 || bitRate > maxBitRateSetting) {
            return "TRANSCODE • \(maxBitRateSetting) kbps"
        }
        var parts: [String] = []
        let fmt = normalizedFormat
        if !fmt.isEmpty { parts.append(fmt) }
        if bitDepth > 0 && samplingRate > 0 {
            let khz = (samplingRate % 1000 == 0) ? "\(samplingRate / 1000)" : String(format: "%.1f", Double(samplingRate) / 1000.0)
            parts.append("\(bitDepth)-bit / \(khz) kHz")
        }
        if bitRate > 0 {
            parts.append("\(bitRate) kbps")
        } else if isLossless {
            parts.append("Lossless")
        }
        return parts.isEmpty ? "AUDIO" : parts.joined(separator: " • ")
    }
}

struct AlbumItem: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var name: String
    var artist: String
    var coverArtId: String?
    var songCount: Int = 0
}

struct ArtistItem: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var name: String
    var albumCount: Int = 0
    var coverArtId: String?
}

struct PlaylistItem: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var name: String
    var songCount: Int = 0
    var coverArtId: String?
}

struct StarredData: Equatable {
    var songs: [Song] = []
    var albums: [AlbumItem] = []
    var artists: [ArtistItem] = []
}

struct HddLibraryData: Equatable {
    var albums: [AlbumItem] = []
    var artists: [ArtistItem] = []
    var songs: [Song] = []
}

struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    let timeMs: Int
    let text: String
}

struct RemotePlayQueue: Equatable {
    var currentId: String
    var positionMs: Int
    var songs: [Song]
    var changedBy: String
}

enum RepeatMode: Int, Codable {
    case off = 0
    case all = 1
    case one = 2
}

enum PlayNextResult {
    case added
    case movedNext
    case alreadyNext
}

enum AddToPlaylistResult {
    case added
    case alreadyExists
}

func formatDuration(_ seconds: Int) -> String {
    let s = max(0, seconds)
    let m = s / 60
    let rem = s % 60
    return String(format: "%02d:%02d", m, rem)
}

func stripHddPrefix(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.lowercased().hasPrefix("[hdd]") {
        return String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return trimmed
}

func normalizeVnSearch(_ input: String) -> String {
    let lowered = input
        .lowercased()
        .replacingOccurrences(of: "đ", with: "d")
        .folding(options: [.diacriticInsensitive, .widthInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
    return lowered.trimmingCharacters(in: .whitespacesAndNewlines)
}

struct AppStrings {
    let isEn: Bool
    init(language: String) {
        self.isEn = (language.lowercased() == "en")
    }

    var tabHome: String { isEn ? "Home" : "Trang chủ" }
    var tabSearch: String { isEn ? "Search" : "Tìm kiếm" }
    var tabLibrary: String { isEn ? "Library" : "Thư viện" }
    var tabAurral: String { "Aurral" }
    var settingsTitle: String { isEn ? "Settings" : "Cài đặt" }
    var sectionServer: String { isEn ? "MIRASONIC SERVER" : "MÁY CHỦ MIRASONIC" }
    var testConnection: String { isEn ? "Test connection" : "Kiểm tra kết nối" }
    var signOut: String { isEn ? "Sign out" : "Đăng xuất" }
    var saveToServer: String { isEn ? "Save to Server" : "Lưu lên Server" }
    var restoreFromServer: String { isEn ? "Restore" : "Khôi phục" }
    var savedSettingsMsg: String { isEn ? "Account settings backed up to server." : "Đã lưu cấu hình tài khoản lên máy chủ." }
    var restoredSettingsMsg: String { isEn ? "Account settings restored from server." : "Đã khôi phục toàn bộ cấu hình từ máy chủ." }
    var emptySettingsBackupMsg: String { isEn ? "No saved settings backup found on server." : "Chưa có bản sao lưu cấu hình nào trên máy chủ." }
    var sectionLanguage: String { isEn ? "LANGUAGE / NGÔN NGỮ" : "NGÔN NGỮ / LANGUAGE" }
    var sectionTheme: String { isEn ? "THEME & UI STYLE" : "GIAO DIỆN & MÀU SẮC" }
    var uiStyleTitle: String { isEn ? "UI Style" : "Phong cách giao diện" }
    var styleClassic: String { isEn ? "Classic" : "Cổ điển" }
    var styleLiquidGlass: String { "Liquid Glass" }
    var styleMaterialYou: String { "Material You" }
    var autoCoverColorTitle: String { isEn ? "Auto Color from Cover Art" : "Màu tự động theo Ảnh bìa" }
    var autoCoverColorSub: String { isEn ? "Soft theme adapting smoothly to every track" : "Tông màu dịu mắt tự đổi theo từng bài hát" }
    var seekBarStyleTitle: String { isEn ? "Seek Bar Style" : "Kiểu thanh tua nhạc" }
    var seekClassic: String { isEn ? "Classic Line" : "Đường thẳng" }
    var seekWaveform: String { isEn ? "Waveform" : "Sóng nhạc" }
    var sectionAudioQuality: String { isEn ? "AUDIO QUALITY" : "CHẤT LƯỢNG ÂM THANH" }
    var qualityMobileTitle: String { isEn ? "Audio quality on mobile network" : "Chất lượng âm thanh trên mạng di động" }
    var qualityWifiTitle: String { isEn ? "Audio quality on Wi-Fi" : "Chất lượng âm thanh trên mạng Wi-Fi" }
    var qualityOriginal: String { isEn ? "Lossless / Original" : "Gốc (Lossless / Không nén)" }
    var qualityAutomatic: String { isEn ? "Automatic" : "Tự động (Automatic)" }
    var qualityVeryHigh: String { isEn ? "Very High (320 kbps)" : "Rất cao (320 kbps)" }
    var qualityHigh: String { isEn ? "High (256 kbps)" : "Cao (256 kbps)" }
    var qualityStandard: String { isEn ? "Standard (192 kbps)" : "Tiêu chuẩn (192 kbps)" }
    var qualitySaver: String { isEn ? "Data Saver (128 kbps)" : "Tiết kiệm (128 kbps)" }
    var sectionPlayback: String { isEn ? "PLAYBACK" : "PHÁT NHẠC" }
    var autoRadioTitle: String { isEn ? "Auto-play similar tracks (Radio)" : "Tự phát bài tương tự (Radio)" }
    var autoRadioSub: String { isEn ? "Automatically queue 20–25 matching songs from same source" : "Tự nối 20–25 bài tương tự cùng nguồn nhạc" }
    var crossfadeTitle: String { isEn ? "Crossfade" : "Nối bài mượt (Crossfade)" }
    var crossfadeOff: String { isEn ? "Off (Gapless)" : "Tắt (Gapless)" }
    var syncQueueTitle: String { isEn ? "Sync Play Queue" : "Đồng bộ hàng chờ" }
    var syncQueueSub: String { isEn ? "Continue playback across Android, Car & iOS" : "Tiếp tục nghe giữa điện thoại, màn hình xe & iOS" }
    var lrcLibTitle: String { isEn ? "Online Synced Lyrics (LRCLIB)" : "Lời bài hát trực tuyến (LRCLIB)" }
    var sleepTimerTitle: String { isEn ? "Sleep Timer" : "Hẹn giờ tắt nhạc" }
    var sleepOff: String { isEn ? "Off" : "Đang tắt" }
    var sectionCache: String { isEn ? "OFFLINE & AUDIO CACHE" : "BỘ NHỚ ĐỆM & TẢI OFFLINE" }
    var clearCacheBtn: String { isEn ? "Clear offline & cache" : "Xóa bộ nhớ đệm & nhạc đã tải" }
    var recentlyPlayed: String { isEn ? "Recently Played" : "Nghe gần đây" }
    var quickPicks: String { isEn ? "Quick Picks" : "Gợi ý nhanh" }
    var losslessHdd: String { isEn ? "Lossless HDD Library" : "Thư viện chất lượng cao (HDD)" }
    var recentAlbums: String { isEn ? "Recent Albums" : "Album nghe gần đây" }
    var mostPlayed: String { isEn ? "Most Played" : "Nghe nhiều nhất" }
    var newestAlbums: String { isEn ? "Newest Albums" : "Album mới nhất" }
    var playAll: String { isEn ? "Play All" : "Phát tất cả" }
    var searchPlaceholder: String { isEn ? "Search songs, artists, albums..." : "Tìm bài hát, ca sĩ, album..." }
    var hddSearchPlaceholder: String { isEn ? "Search Lossless HDD (song, artist, genre...)" : "Tìm nhạc HDD (bài hát, ca sĩ, thể loại...)" }
    var libPlaylists: String { "Playlists" }
    var libHdd: String { isEn ? "Lossless HDD" : "Nhạc HDD" }
    var libLiked: String { isEn ? "Liked" : "Đã thích" }
    var libOffline: String { isEn ? "Offline" : "Đã tải" }
    var libArtists: String { isEn ? "Artists" : "Nghệ sĩ" }
    var libAlbums: String { isEn ? "Albums" : "Album" }
    var queueTitle: String { isEn ? "Up Next" : "Hàng chờ phát" }
    var lyricsTitle: String { isEn ? "Lyrics" : "Lời bài hát" }
    var albumInfoTitle: String { isEn ? "Album Info" : "Thông tin Album" }
    var songRadioTitle: String { isEn ? "Song Radio" : "Radio bài hát" }
    var menuPlayNext: String { isEn ? "Play next" : "Phát tiếp theo" }
    var menuSaveToPlaylist: String { isEn ? "Save to playlist" : "Lưu vào playlist" }
    var menuDownload: String { isEn ? "Download" : "Tải xuống" }
    var menuStartRadio: String { isEn ? "Start Radio" : "Bắt đầu phát Radio" }
    var menuAddToQueue: String { isEn ? "Add to queue" : "Thêm vào danh sách chờ" }
    var menuSaveToLibrary: String { isEn ? "Save to library" : "Lưu vào thư viện" }
    var menuRemoveFromLibrary: String { isEn ? "Remove from library" : "Xóa khỏi thư viện" }
    var menuRemoveFromPlaylist: String { isEn ? "Remove from playlist" : "Xóa khỏi danh sách phát" }
    var menuGoToAlbum: String { isEn ? "Go to album" : "Chuyển đến đĩa nhạc" }
    var menuGoToArtist: String { isEn ? "Go to artist" : "Chuyển đến trang nghệ sĩ" }
    var menuDeleteHdd: String { isEn ? "Permanently delete from HDD" : "Xóa vĩnh viễn khỏi ổ cứng HDD" }
    var deleteHddTitle: String { isEn ? "Delete HDD Audio File?" : "Xóa vĩnh viễn file trên HDD?" }
    var deleteHddBody: String { isEn ? "This audio file will be permanently deleted from the server HDD (cannot be undone)." : "Tệp âm thanh sẽ bị xóa vĩnh viễn khỏi ổ cứng HDD trên máy chủ (không thể hoàn tác)." }
    var addedToQueueMsg: String { isEn ? "Added to play queue" : "Đã thêm vào danh sách phát" }
    var movedToNextMsg: String { isEn ? "Moved up to play next" : "Đã đưa lên ưu tiên phát tiếp theo" }
    var alreadyNextMsg: String { isEn ? "Already playing or queued next" : "Bài hát đang phát hoặc đã ở vị trí kế tiếp" }
    var alreadyInPlaylistMsg: String { isEn ? "Song is already in this playlist" : "Bài hát đã có trong danh sách" }
    var removedFromPlaylistMsg: String { isEn ? "Removed from playlist" : "Đã xóa bài hát khỏi playlist" }
    var removeDuplicatesBtn: String { isEn ? "Remove duplicates" : "Dọn bài trùng" }
    var removedDuplicatesMsg: String { isEn ? "Removed duplicate tracks" : "Đã dọn sạch bài trùng khỏi playlist" }
    var addedToPlaylistMsg: String { isEn ? "Added to playlist" : "Đã thêm vào playlist" }
    var cancel: String { isEn ? "Cancel" : "Hủy" }
    var delete: String { isEn ? "Delete" : "Xóa" }
    var close: String { isEn ? "Close" : "Đóng" }
}
