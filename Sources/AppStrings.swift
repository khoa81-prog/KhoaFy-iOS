import Foundation

struct AppStrings {
    let isEn: Bool

    var navHome: String { isEn ? "Home" : "Trang chủ" }
    var navSearch: String { isEn ? "Search" : "Tìm kiếm" }
    var navLibrary: String { isEn ? "Library" : "Thư viện" }

    var filterAll: String { isEn ? "All" : "Tất cả" }
    var filterYourMixes: String { "Your mixes" }
    var filterRecent: String { isEn ? "Recent" : "Gần đây" }
    var filterMostPlayed: String { isEn ? "Most Played" : "Nghe nhiều" }
    var filterSelfHosted: String { isEn ? "Self-Hosted" : "Tự host" }
    var filterFavorites: String { isEn ? "Favorites" : "Yêu thích" }
    var filterArtists: String { isEn ? "Artists" : "Nghệ sĩ" }

    var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        if isEn {
            switch h {
            case 5...11: return "Good morning"
            case 12...17: return "Good afternoon"
            default: return "Good evening"
            }
        } else {
            switch h {
            case 5...10: return "Chào buổi sáng"
            case 11...13: return "Chào buổi trưa"
            case 14...17: return "Chào buổi chiều"
            default: return "Chào buổi tối"
            }
        }
    }

    var likedSongs: String { isEn ? "Liked Songs" : "Bài hát đã thích" }
    var recentlyPlayed: String { isEn ? "Recently Played" : "Đã phát gần đây" }
    var recentAlbums: String { isEn ? "Recently Played Albums" : "Album nghe gần đây" }
    var mostPlayed: String { isEn ? "Most Played" : "Phát nhiều nhất" }
    var selfHostedMusic: String { isEn ? "Self-Hosted Music" : "Nhạc Tự Host" }
    var favoriteArtists: String { isEn ? "Favorite Artists" : "Nghệ sĩ yêu thích" }
    var featuredArtists: String { isEn ? "Featured Artists" : "Nghệ sĩ nổi bật" }
    var favoriteSongs: String { isEn ? "Favorite Songs" : "Bài hát yêu thích" }
    var yourPlaylists: String { isEn ? "Your Playlists" : "Playlist của bạn" }
    var quickPicks: String { isEn ? "Quick Picks" : "Gợi ý nghe nhanh" }
    var seeAll: String { isEn ? "See all" : "Xem tất cả" }
    var playAll: String { isEn ? "PLAY ALL" : "PHÁT TẤT CẢ" }
    var artistLabel: String { isEn ? "Artist" : "Nghệ sĩ" }
    func songsCount(_ n: Int) -> String { isEn ? "\(n) songs" : "\(n) bài hát" }

    var searchPlaceholder: String { isEn ? "Search Mirasonic / YTM / HDD..." : "Bạn muốn nghe gì? (YTM / HDD)..." }
    var recentSearches: String { isEn ? "Recent Searches" : "Tìm gần đây" }

    var playingFrom: String { isEn ? "PLAYING FROM" : "ĐANG PHÁT TỪ" }
    var upNext: String { isEn ? "Up Next" : "Tiếp theo" }
    var lyrics: String { isEn ? "Lyrics" : "Lời bài hát" }
    var noLyrics: String { isEn ? "No lyrics available for this track" : "Chưa có lời bài hát cho ca khúc này" }
    var swipeUpQueueHint: String { isEn ? "Tap or swipe up for Play Queue" : "Chạm hoặc vuốt lên để mở Hàng chờ" }
    var queueHint: String { isEn ? "Swipe left to remove (auto-refill) • Drag to reorder" : "Vuốt trái để xóa (tự bù bài) • Kéo thả để sắp xếp" }
    var addedToQueue: String { isEn ? "Added to play queue" : "Đã thêm vào danh sách phát" }
    var alreadyInQueue: String { isEn ? "Already in play queue" : "Bài hát đã có trong danh sách phát" }

    var relatedTitle: String { isEn ? "Related" : "Liên quan" }
    var youMightLike: String { isEn ? "You might also like" : "Có thể bạn cũng thích" }
    var albumInfoTitle: String { isEn ? "Album Info" : "Thông tin Album" }
    var playAlbum: String { isEn ? "Play Album" : "Phát Album" }

    var settingsTitle: String { isEn ? "Settings" : "Cài đặt" }
    var serverSection: String { isEn ? "MIRASONIC SERVER" : "MÁY CHỦ MIRASONIC" }
    var accountLabel: String { isEn ? "Account" : "Tài khoản" }
    var logoutLabel: String { isEn ? "Sign Out" : "Đăng xuất" }
    var languageSection: String { isEn ? "LANGUAGE / NGÔN NGỮ" : "NGÔN NGỮ / LANGUAGE" }
    var themeSection: String { isEn ? "THEME & ACCENT COLOR" : "GIAO DIỆN & MÀU CHỦ ĐẠO" }
    var qualitySection: String { isEn ? "STREAMING QUALITY" : "CHẤT LƯỢNG PHÁT NHẠC" }
    var qualityOriginal: String { isEn ? "Original (Lossless)" : "Chất lượng gốc (Lossless)" }
    var quality320: String { isEn ? "Very High (320 kbps)" : "Rất cao (320 kbps)" }
    var quality256: String { isEn ? "High (256 kbps)" : "Cao (256 kbps)" }
    var quality192: String { isEn ? "Standard (192 kbps)" : "Tiêu chuẩn (192 kbps)" }
    var quality128: String { isEn ? "Data Saver (128 kbps)" : "Tiết kiệm 4G (128 kbps)" }
    var autoRadioTitle: String { isEn ? "Autoplay similar tracks (Radio)" : "Tự phát bài tương tự (Radio)" }
    var sleepTimerTitle: String { isEn ? "Sleep Timer" : "Hẹn giờ tắt nhạc" }
    var sleepTimerOff: String { isEn ? "Off" : "Đang tắt" }
    var clearHistoryBtn: String { isEn ? "Clear History" : "Xóa lịch sử" }
    func restoreHiddenPlaylists(_ n: Int) -> String {
        isEn ? "Restore \(n) hidden playlists" : "Hiện lại \(n) playlist đã ẩn"
    }
    var deletePlaylistLabel: String { isEn ? "Delete / Hide Playlist" : "Xóa / Ẩn Playlist" }
    var closeLabel: String { isEn ? "Close" : "Đóng" }
}
