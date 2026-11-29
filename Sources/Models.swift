import Foundation
import SwiftUI

struct ServerConfig: Codable, Equatable {
    var url: String
    var username: String
    var password: String

    var isValid: Bool {
        !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !password.isEmpty
    }

    var cleanUrl: String {
        var u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        while u.hasSuffix("/") { u.removeLast() }
        return u
    }
}

struct AppSettings: Codable, Equatable {
    var maxBitRateKbps: Int = 0 // 0 = Lossless / Original
    var autoPlaySimilar: Bool = true
    var language: String = "vi" // "vi" or "en"
    var themeId: String = "green"
    var hiddenPlaylistIds: [String] = []
}

struct Song: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let coverArtId: String?
    let durationSec: Int
    let suffix: String
    let bitRate: Int
    let samplingRate: Int
    let bitDepth: Int
    let contentType: String
    let albumId: String
    let artistId: String
    let year: Int
    let genre: String

    var normalizedFormat: String {
        let s = suffix.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if !s.isEmpty { return s }
        let ct = contentType.lowercased()
        if ct.contains("flac") { return "FLAC" }
        if ct.contains("wav") { return "WAV" }
        if ct.contains("opus") { return "OPUS" }
        if ct.contains("mp4") || ct.contains("aac") || ct.contains("m4a") { return "M4A" }
        if ct.contains("mpeg") || ct.contains("mp3") { return "MP3" }
        return ""
    }

    var isLossless: Bool {
        let fmt = normalizedFormat
        return fmt == "FLAC" || fmt == "WAV" || fmt == "ALAC" || fmt == "AIFF" || fmt == "DSF" || fmt == "DFF"
    }

    var qualityBadgeText: String {
        var parts: [String] = []
        if !normalizedFormat.isEmpty { parts.append(normalizedFormat) }
        if bitDepth > 0 && samplingRate > 0 {
            let khz = String(format: "%.1f kHz", Double(samplingRate) / 1000.0)
            parts.append("\(bitDepth)-bit / \(khz)")
        } else if samplingRate > 0 {
            let khz = String(format: "%.1f kHz", Double(samplingRate) / 1000.0)
            parts.append(khz)
        }
        if bitRate > 0 {
            parts.append("\(bitRate) kbps")
        }
        return parts.isEmpty ? "MIRASONIC AUDIO" : parts.joined(separator: " • ")
    }
}

struct AlbumItem: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let artist: String
    let coverArtId: String?
    let songCount: Int
}

struct PlaylistItem: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let songCount: Int
    let coverArtId: String?
}

struct ArtistItem: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let albumCount: Int
    let coverArtId: String?
}

struct StarredData: Codable, Equatable {
    var songs: [Song] = []
    var albums: [AlbumItem] = []
    var artists: [ArtistItem] = []
}

struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    let timeMs: Int64?
    let text: String
}

struct MixCardItem: Identifiable, Equatable {
    let id: String
    let number: Int
    let title: String
    let subtitle: String
    let coverArtId: String?
    let badgeHex: UInt32
    let songs: [Song]
    let isArtistRadio: Bool
    let artistName: String
    let seedSong: Song?
}

enum RepeatMode: Int, Codable {
    case off = 0
    case all = 1
    case one = 2

    mutating func cycle() {
        switch self {
        case .off: self = .all
        case .all: self = .one
        case .one: self = .off
        }
    }
}

enum AppThemeColor: String, CaseIterable, Identifiable {
    case green, blue, cyan, orange, red, purple, pink

    var id: String { rawValue }

    var nameVi: String {
        switch self {
        case .green: return "Xanh lá"
        case .blue: return "Xanh dương"
        case .cyan: return "Xanh ngọc"
        case .orange: return "Cam vàng"
        case .red: return "Đỏ ruby"
        case .purple: return "Tím hoàng gia"
        case .pink: return "Hồng cánh sen"
        }
    }

    var nameEn: String {
        switch self {
        case .green: return "Spotify Green"
        case .blue: return "Ocean Blue"
        case .cyan: return "Cyber Teal"
        case .orange: return "Sunset Gold"
        case .red: return "Crimson Red"
        case .purple: return "Royal Purple"
        case .pink: return "Rose Pink"
        }
    }

    var color: Color {
        switch self {
        case .green: return Color(hex: 0x1DB954)
        case .blue: return Color(hex: 0x2196F3)
        case .cyan: return Color(hex: 0x00BCD4)
        case .orange: return Color(hex: 0xFF9800)
        case .red: return Color(hex: 0xE53935)
        case .purple: return Color(hex: 0xA855F7)
        case .pink: return Color(hex: 0xEC4899)
        }
    }

    static func fromId(_ id: String) -> AppThemeColor {
        AppThemeColor(rawValue: id) ?? .green
    }
}

extension Color {
    static let appBg = Color(hex: 0x121212)
    static let appSurface = Color(hex: 0x181818)
    static let appSurfaceLight = Color(hex: 0x282828)
    static let losslessGold = Color(hex: 0xF5C542)
    static let textSecondary = Color(hex: 0xB3B3B3)

    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

func formatDuration(_ sec: Int) -> String {
    let clamped = max(0, sec)
    let m = clamped / 60
    let s = clamped % 60
    return String(format: "%02d:%02d", m, s)
}
