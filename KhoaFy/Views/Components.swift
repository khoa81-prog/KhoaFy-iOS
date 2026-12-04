import SwiftUI
import AVKit

struct KhoaFyColors {
    static let bg = Color(red: 0.05, green: 0.07, blue: 0.09)
    static let surface = Color(red: 0.09, green: 0.12, blue: 0.15)
    static let surfaceLight = Color(red: 0.14, green: 0.19, blue: 0.23)
    static let defaultAccent = Color(red: 0.15, green: 0.78, blue: 0.85)
    static let goldLossless = Color(red: 1.0, green: 0.83, blue: 0.31)
    static let textPrimary = Color(red: 0.95, green: 0.97, blue: 0.98)
    static let textSecondary = Color(red: 0.63, green: 0.71, blue: 0.76)

    @MainActor
    static func accent(for player: AudioPlayerManager) -> Color {
        if player.settings.themeId == "cover_art" {
            return player.dynamicAccentColor
        }
        switch player.settings.themeId {
        case "emerald": return Color(red: 0.11, green: 0.73, blue: 0.33)
        case "amber": return Color(red: 1.0, green: 0.65, blue: 0.15)
        case "violet": return Color(red: 0.67, green: 0.45, blue: 0.98)
        case "rose": return Color(red: 0.96, green: 0.35, blue: 0.56)
        default: return defaultAccent
        }
    }
}

struct AirPlayPickerButton: UIViewRepresentable {
    var tintColor: UIColor = .white

    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = tintColor
        picker.activeTintColor = UIColor(red: 0.15, green: 0.78, blue: 0.85, alpha: 1)
        picker.prioritizesVideoDevices = false
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.tintColor = tintColor
    }
}

struct CoverArtView: View {
    let url: URL?
    let size: CGFloat
    var cornerRadius: CGFloat = 10
    var fallbackIcon: String = "music.note"

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let img):
                img.resizable().scaledToFill()
            default:
                ZStack {
                    KhoaFyColors.surfaceLight
                    Image(systemName: fallbackIcon)
                        .font(.system(size: size * 0.36))
                        .foregroundColor(KhoaFyColors.textSecondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct AudioQualityBadgeView: View {
    let song: Song
    let maxBitRate: Int
    let accent: Color

    var body: some View {
        let isLosslessActive = song.isLossless && (maxBitRate == 0)
        let color = isLosslessActive ? KhoaFyColors.goldLossless : accent
        Text(song.qualityBadgeLabel(maxBitRateSetting: maxBitRate))
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(color.opacity(0.16))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(color.opacity(0.5), lineWidth: 0.8))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .lineLimit(1)
    }
}

struct SourcePillView: View {
    let source: MusicSource
    var body: some View {
        let (txt, col): (String, Color) = {
            switch source {
            case .hdd: return ("FLAC", KhoaFyColors.goldLossless)
            case .youtubeMusic: return ("YTM", Color(red: 0.90, green: 0.10, blue: 0.18))
            case .youtube: return ("YT", Color.red)
            }
        }()
        Text(txt)
            .font(.system(size: 9, weight: .heavy))
            .foregroundColor(source == .hdd ? .black : .white)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(col)
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

struct SongRowView: View {
    let song: Song
    let coverURL: URL?
    let isPlayingThis: Bool
    let accent: Color
    let onTap: () -> Void
    var onPlayNext: (() -> Void)? = nil
    var onLongPress: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 12) {
            CoverArtView(url: coverURL, size: 50, cornerRadius: 9)
            VStack(alignment: .leading, spacing: 3) {
                Text(song.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(isPlayingThis ? accent : KhoaFyColors.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if song.musicSource == .hdd && song.isLossless {
                        Text(song.normalizedFormat.isEmpty ? "FLAC" : song.normalizedFormat)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(KhoaFyColors.goldLossless)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(KhoaFyColors.goldLossless.opacity(0.18))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    Text(song.artist)
                        .font(.system(size: 12))
                        .foregroundColor(KhoaFyColors.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if song.durationSec > 0 {
                Text(formatDuration(song.durationSec))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(KhoaFyColors.textSecondary)
            }
            if let playNext = onPlayNext {
                Button(action: playNext) {
                    Image(systemName: "text.insert")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(KhoaFyColors.textSecondary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(isPlayingThis ? accent.opacity(0.14) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .onLongPressGesture { onLongPress?() }
    }
}

struct MiniPlayerBarView: View {
    @ObservedObject var player: AudioPlayerManager
    let client: SubsonicClient
    let accent: Color
    let onTap: () -> Void

    var body: some View {
        if let song = player.currentSong {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    CoverArtView(url: client.coverArtURL(id: song.coverArtId, size: 160), size: 42, cornerRadius: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(KhoaFyColors.textPrimary)
                            .lineLimit(1)
                        Text(song.artist)
                            .font(.system(size: 11))
                            .foregroundColor(KhoaFyColors.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button(action: { player.previous() }) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 16))
                            .foregroundColor(KhoaFyColors.textPrimary)
                            .frame(width: 30, height: 30)
                    }
                    Button(action: { player.togglePlayPause() }) {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 19))
                            .foregroundColor(accent)
                            .frame(width: 34, height: 34)
                    }
                    Button(action: { player.next() }) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 16))
                            .foregroundColor(KhoaFyColors.textPrimary)
                            .frame(width: 30, height: 30)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                GeometryReader { geo in
                    let pct = player.durationSec > 0 ? min(1, max(0, player.positionSec / player.durationSec)) : 0
                    ZStack(alignment: .leading) {
                        Color.white.opacity(0.12)
                        accent.frame(width: geo.size.width * pct)
                    }
                }
                .frame(height: 2.5)
            }
            .background(.ultraThinMaterial)
            .background(KhoaFyColors.surface.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent.opacity(0.30), lineWidth: 0.8))
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
            .onTapGesture { onTap() }
        }
    }
}

struct WaveformSeekBarView: View {
    let progress: Double
    let accent: Color
    let useWaveform: Bool
    let onSeek: (Double) -> Void

    private let barHeights: [CGFloat] = [
        0.35, 0.65, 0.45, 0.90, 0.60, 0.80, 0.40, 0.95, 0.70, 0.50,
        0.85, 0.55, 0.75, 0.38, 0.92, 0.62, 0.48, 0.88, 0.72, 0.42,
        0.78, 0.58, 0.96, 0.52, 0.68, 0.44, 0.84, 0.64, 0.46, 0.74
    ]

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let clamped = min(1, max(0, progress))
            ZStack(alignment: .leading) {
                if useWaveform {
                    HStack(alignment: .center, spacing: 3) {
                        ForEach(0..<barHeights.count, id: \.self) { i in
                            let frac = Double(i) / Double(barHeights.count)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(frac <= clamped ? accent : Color.white.opacity(0.24))
                                .frame(height: 28 * barHeights[i])
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Capsule()
                        .fill(Color.white.opacity(0.18))
                        .frame(height: 4)
                    Capsule()
                        .fill(accent)
                        .frame(width: w * clamped, height: 4)
                    Circle()
                        .fill(accent)
                        .frame(width: 14, height: 14)
                        .offset(x: max(0, w * clamped - 7))
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { val in
                        let pct = min(1, max(0, val.location.x / w))
                        onSeek(pct)
                    }
            )
        }
        .frame(height: 32)
    }
}

struct SongContextSheetView: View {
    let song: Song
    let client: SubsonicClient
    let str: AppStrings
    let accent: Color
    let isStarred: Bool
    let isDownloaded: Bool
    let onPlayNext: () -> Void
    let onSaveToPlaylist: () -> Void
    let onDownload: () -> Void
    let onStartRadio: () -> Void
    let onAddToQueue: () -> Void
    let onToggleFavorite: () -> Void
    var onRemoveFromPlaylist: (() -> Void)? = nil
    var onGoToAlbum: (() -> Void)? = nil
    var onGoToArtist: (() -> Void)? = nil
    var onDeleteFromHdd: (() -> Void)? = nil
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                CoverArtView(url: client.coverArtURL(id: song.coverArtId, size: 200), size: 50, cornerRadius: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.headline).foregroundColor(KhoaFyColors.textPrimary).lineLimit(1)
                    Text("\(song.artist) • \(formatDuration(song.durationSec))")
                        .font(.caption).foregroundColor(KhoaFyColors.textSecondary).lineLimit(1)
                }
                Spacer()
                Button(action: onToggleFavorite) {
                    Image(systemName: isStarred ? "heart.fill" : "heart")
                        .font(.title3)
                        .foregroundColor(isStarred ? accent : KhoaFyColors.textPrimary)
                }
            }
            Divider().background(Color.white.opacity(0.1))

            HStack(spacing: 10) {
                quickTile(icon: "text.insert", title: str.menuPlayNext, action: onPlayNext)
                quickTile(icon: "text.badge.plus", title: str.menuSaveToPlaylist, action: onSaveToPlaylist)
                quickTile(icon: isDownloaded ? "checkmark.circle.fill" : "arrow.down.circle", title: str.menuDownload, active: isDownloaded, action: onDownload)
            }

            VStack(spacing: 2) {
                menuRow(icon: "dot.radiowaves.left.and.right", title: str.menuStartRadio, action: onStartRadio)
                menuRow(icon: "text.append", title: str.menuAddToQueue, action: onAddToQueue)
                menuRow(icon: isStarred ? "heart.fill" : "heart", title: isStarred ? str.menuRemoveFromLibrary : str.menuSaveToLibrary, action: onToggleFavorite)
                if let removePl = onRemoveFromPlaylist {
                    menuRow(icon: "trash", title: str.menuRemoveFromPlaylist, action: removePl)
                }
                if let goAl = onGoToAlbum {
                    menuRow(icon: "opticaldisc", title: str.menuGoToAlbum, action: goAl)
                }
                if let goAr = onGoToArtist {
                    menuRow(icon: "person.fill", title: str.menuGoToArtist, action: goAr)
                }
                if let delHdd = onDeleteFromHdd {
                    menuRow(icon: "trash.fill", title: str.menuDeleteHdd, isDanger: true, action: delHdd)
                }
            }
            Spacer(minLength: 8)
        }
        .padding(18)
        .background(KhoaFyColors.surface.ignoresSafeArea())
    }

    private func quickTile(icon: String, title: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(KhoaFyColors.surfaceLight)
                    .frame(height: 50)
                    .overlay(Image(systemName: icon).font(.title3).foregroundColor(active ? accent : KhoaFyColors.textPrimary))
                Text(title)
                    .font(.caption2.weight(.medium))
                    .foregroundColor(active ? accent : KhoaFyColors.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func menuRow(icon: String, title: String, isDanger: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(isDanger ? Color(red: 1, green: 0.42, blue: 0.42) : KhoaFyColors.textPrimary)
                    .frame(width: 24)
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(isDanger ? Color(red: 1, green: 0.42, blue: 0.42) : KhoaFyColors.textPrimary)
                Spacer()
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct AddToPlaylistSheetView: View {
    let song: Song
    let playlists: [PlaylistItem]
    let str: AppStrings
    let accent: Color
    let onSelect: (PlaylistItem) -> Void
    let onCreate: (String) -> Void
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField(str.isEn ? "New playlist name..." : "Tên playlist mới...", text: $newName)
                            .foregroundColor(KhoaFyColors.textPrimary)
                        Button(str.isEn ? "Create" : "Tạo") {
                            let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !clean.isEmpty { onCreate(clean) }
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .foregroundColor(accent)
                    }
                }
                Section {
                    ForEach(playlists) { pl in
                        Button(action: { onSelect(pl) }) {
                            HStack {
                                Image(systemName: "music.note.list").foregroundColor(accent)
                                VStack(alignment: .leading) {
                                    Text(pl.name).foregroundColor(KhoaFyColors.textPrimary)
                                    Text("\(pl.songCount) \(str.isEn ? "songs" : "bài hát")")
                                        .font(.caption).foregroundColor(KhoaFyColors.textSecondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(str.menuSaveToPlaylist)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
