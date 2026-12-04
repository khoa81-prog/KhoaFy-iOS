# KhoaFy iOS v1.8.7 (Native SwiftUI Port of KhoaFy Android v1.8.7)

Bản port đầy đủ của **KhoaFy v1.8.7** viết thuần SwiftUI (iOS 16+, không cần thư viện ngoài) tự động build ra file **`KhoaFy-iOS-v1.8.7.ipa`** qua GitHub Actions (`macos-15` + XcodeGen).

## Tính năng đầy đủ ngang bản Android v1.8.7
- **Phát nhạc Lossless (FLAC/ALAC/WAV) & nền + AirPlay 2 + Lock Screen / CarPlay:** Dùng `AVPlayer` + `AVAudioSession(.playback)` + `MPNowPlayingInfoCenter` + `AVRoutePickerView`.
- **Chất lượng âm thanh tách riêng Wi-Fi / Mạng di động (chuẩn YouTube Music):** Wi-Fi mặc định **Gốc (Lossless)**, mạng di động mặc định **Tự động (Automatic)** qua `NWPathMonitor`.
- **Tự động phát tiếp theo (20–25 bài) tách biệt tuyệt đối HDD ↔ Online (v1.8.7):** Gồm cả tự nối bài cho album đơn 1 bài trên Trang chủ.
- **Ưu tiên đưa bài hát lên phát kế tiếp (`playNextInQueue` v1.8.1):** Kéo ngay bài nằm dưới hàng chờ lên vị trí kế tiếp.
- **Chống trùng bài + Dọn bài trùng 1 chạm + Menu nhấn giữ chuẩn YTM (v1.8.5–1.8.6):** Có mục *Xóa khỏi danh sách phát* trong menu nhấn giữ, nút *Dọn bài trùng*, và hộp thoại xác nhận khi admin xóa vĩnh viễn file trên HDD.
- **Lọc sạch bài lạc nghệ sĩ trong Album HDD & tìm kiếm HDD chuẩn xác.**
- **Đồng bộ cấu hình cá nhân K36 lên máy chủ (`saveUserPrefs` / `getUserPrefs`)** dùng chung dữ liệu với bản Android.
- **Lời bài hát đồng bộ chạy chữ (Server + LRCLIB), thanh tua sóng nhạc (Waveform), màu tự động theo ảnh bìa & 3 kiểu UI Style căn giữa đều.**
