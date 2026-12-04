import SwiftUI

struct DropdownOption: Identifiable {
    let id: Int
    let label: String
}

struct SettingsView: View {
    @ObservedObject var player: AudioPlayerManager
    let client: SubsonicClient
    let str: AppStrings
    let accent: Color
    let onLogout: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var pingMessage: String?
    @State private var syncMessage: String?
    @State private var syncing = false
    @State private var mobileExpanded = false
    @State private var wifiExpanded = false
    @State private var crossfadeExpanded = false
    @State private var cacheExpanded = false
    @State private var aurralInput: String = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 1. Server & K36 Cloud Sync
                    sectionHeader(str.sectionServer)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(client.config.url).font(.headline).foregroundColor(KhoaFyColors.textPrimary)
                        Text("Account: \(client.config.username)").font(.caption).foregroundColor(KhoaFyColors.textSecondary)
                        HStack(spacing: 10) {
                            Button(action: {
                                Task {
                                    let res = await client.ping()
                                    switch res {
                                    case .success(let ms): pingMessage = "OK • \(ms) ms"
                                    case .failure(let e): pingMessage = "Lỗi: \(e.localizedDescription)"
                                    }
                                }
                            }) {
                                Text(str.testConnection)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(accent)
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .overlay(Capsule().stroke(accent, lineWidth: 1))
                            }
                            Button(action: { dismiss(); onLogout() }) {
                                Text(str.signOut)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(Color(red: 1, green: 0.42, blue: 0.42))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(Color(red: 0.23, green: 0.12, blue: 0.12))
                                    .clipShape(Capsule())
                            }
                        }
                        if let pm = pingMessage {
                            Text(pm).font(.caption).foregroundColor(pm.hasPrefix("OK") ? .green : .red)
                        }
                        Divider().background(Color.white.opacity(0.08))
                        HStack(spacing: 8) {
                            Button(action: {
                                syncing = true; syncMessage = nil
                                Task {
                                    let res = await player.backupSettingsToServer(client: client)
                                    syncing = false
                                    switch res {
                                    case .success: syncMessage = str.savedSettingsMsg
                                    case .failure(let e): syncMessage = "Lỗi: \(e.localizedDescription)"
                                    }
                                }
                            }) {
                                Label(str.saveToServer, systemImage: "icloud.and.arrow.up")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(KhoaFyColors.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(KhoaFyColors.surfaceLight)
                                    .clipShape(Capsule())
                            }.disabled(syncing)

                            Button(action: {
                                syncing = true; syncMessage = nil
                                Task {
                                    let res = await player.restoreSettingsFromServer(client: client, onlyIfFreshInstall: false)
                                    syncing = false
                                    switch res {
                                    case .success(let restored):
                                        syncMessage = restored ? str.restoredSettingsMsg : str.emptySettingsBackupMsg
                                    case .failure(let e):
                                        syncMessage = "Lỗi: \(e.localizedDescription)"
                                    }
                                }
                            }) {
                                Label(str.restoreFromServer, systemImage: "icloud.and.arrow.down")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(KhoaFyColors.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(KhoaFyColors.surfaceLight)
                                    .clipShape(Capsule())
                            }.disabled(syncing)
                        }
                        if let sm = syncMessage {
                            Text(sm).font(.caption).foregroundColor(sm.hasPrefix("Lỗi") ? .red : accent)
                        }
                    }
                    .padding(14)
                    .background(KhoaFyColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // 2. Language
                    sectionHeader(str.sectionLanguage)
                    HStack(spacing: 8) {
                        langPill("Tiếng Việt", code: "vi")
                        langPill("English", code: "en")
                    }
                    .padding(8)
                    .background(KhoaFyColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // 3. Theme & UI Style (All 3 pills centered evenly!)
                    sectionHeader(str.sectionTheme)
                    VStack(alignment: .leading, spacing: 12) {
                        Text(str.uiStyleTitle).font(.caption.weight(.semibold)).foregroundColor(KhoaFyColors.textSecondary)
                        HStack(spacing: 8) {
                            uiStylePill(str.styleClassic, id: "classic")
                            uiStylePill(str.styleLiquidGlass, id: "liquid_glass")
                            uiStylePill(str.styleMaterialYou, id: "material_you")
                        }

                        Button(action: {
                            var s = player.settings; s.themeId = "cover_art"; player.updateSettings(s)
                        }) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(str.autoCoverColorTitle).font(.subheadline.weight(.bold)).foregroundColor(KhoaFyColors.textPrimary)
                                    Text(str.autoCoverColorSub).font(.caption).foregroundColor(KhoaFyColors.textSecondary)
                                }
                                Spacer()
                                if player.settings.themeId == "cover_art" {
                                    Image(systemName: "checkmark.circle.fill").foregroundColor(accent)
                                }
                            }
                            .padding(12)
                            .background(player.settings.themeId == "cover_art" ? accent.opacity(0.18) : KhoaFyColors.surfaceLight)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(player.settings.themeId == "cover_art" ? accent : .clear, lineWidth: 1.2))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        Text(str.seekBarStyleTitle).font(.caption.weight(.semibold)).foregroundColor(KhoaFyColors.textSecondary)
                        HStack(spacing: 8) {
                            seekPill(str.seekClassic, wave: false)
                            seekPill(str.seekWaveform, wave: true)
                        }
                    }
                    .padding(14)
                    .background(KhoaFyColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // 4. Dual Audio Quality (YouTube Music style)
                    sectionHeader(str.sectionAudioQuality)
                    VStack(spacing: 10) {
                        qualityDropdown(
                            icon: "antenna.radiowaves.left.and.right",
                            title: str.qualityMobileTitle,
                            current: player.settings.mobileBitRateKbps,
                            options: [(-1, str.qualityAutomatic), (0, str.qualityOriginal), (320, str.qualityVeryHigh), (256, str.qualityHigh), (192, str.qualityStandard), (128, str.qualitySaver)],
                            expanded: $mobileExpanded
                        ) { kbps in
                            var s = player.settings; s.mobileBitRateKbps = kbps; player.updateSettings(s)
                        }
                        Divider().background(Color.white.opacity(0.08))
                        qualityDropdown(
                            icon: "wifi",
                            title: str.qualityWifiTitle,
                            current: player.settings.wifiBitRateKbps,
                            options: [(0, str.qualityOriginal), (-1, str.qualityAutomatic), (320, str.qualityVeryHigh), (256, str.qualityHigh), (192, str.qualityStandard), (128, str.qualitySaver)],
                            expanded: $wifiExpanded
                        ) { kbps in
                            var s = player.settings; s.wifiBitRateKbps = kbps; player.updateSettings(s)
                        }
                    }
                    .padding(12)
                    .background(KhoaFyColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // 5. Playback + Crossfade Dropdown
                    sectionHeader(str.sectionPlayback)
                    VStack(spacing: 12) {
                        Toggle(isOn: Binding(
                            get: { player.settings.autoPlaySimilar },
                            set: { var s = player.settings; s.autoPlaySimilar = $0; player.updateSettings(s) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(str.autoRadioTitle).font(.subheadline.weight(.semibold)).foregroundColor(KhoaFyColors.textPrimary)
                                Text(str.autoRadioSub).font(.caption).foregroundColor(KhoaFyColors.textSecondary)
                            }
                        }.tint(accent)

                        Divider().background(Color.white.opacity(0.08))

                        qualityDropdown(
                            icon: "waveform.path.ecg",
                            title: str.crossfadeTitle,
                            current: player.settings.crossfadeSeconds,
                            options: [(0, str.crossfadeOff), (2, "2s"), (4, "4s"), (6, "6s"), (8, "8s")],
                            expanded: $crossfadeExpanded
                        ) { sec in
                            var s = player.settings; s.crossfadeSeconds = sec; player.updateSettings(s)
                        }

                        Divider().background(Color.white.opacity(0.08))

                        Toggle(isOn: Binding(
                            get: { player.settings.syncPlayQueue },
                            set: { var s = player.settings; s.syncPlayQueue = $0; player.updateSettings(s) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(str.syncQueueTitle).font(.subheadline.weight(.semibold)).foregroundColor(KhoaFyColors.textPrimary)
                                Text(str.syncQueueSub).font(.caption).foregroundColor(KhoaFyColors.textSecondary)
                            }
                        }.tint(accent)

                        Divider().background(Color.white.opacity(0.08))

                        Toggle(isOn: Binding(
                            get: { player.settings.enableLrcLib },
                            set: { var s = player.settings; s.enableLrcLib = $0; player.updateSettings(s) }
                        )) {
                            Text(str.lrcLibTitle).font(.subheadline.weight(.semibold)).foregroundColor(KhoaFyColors.textPrimary)
                        }.tint(accent)
                    }
                    .padding(14)
                    .background(KhoaFyColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // 6. Cache & Offline
                    sectionHeader(str.sectionCache)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(String(format: "%.1f MB / %d MB", player.cacheSizeMB(), player.settings.audioCacheMaxMb))
                            .font(.caption).foregroundColor(KhoaFyColors.textSecondary)
                        qualityDropdown(
                            icon: "internaldrive",
                            title: str.isEn ? "Cache Limit" : "Giới hạn bộ nhớ đệm",
                            current: player.settings.audioCacheMaxMb,
                            options: [(512, "512 MB"), (1024, "1 GB"), (1536, "1.5 GB"), (2048, "2 GB"), (3072, "3 GB")],
                            expanded: $cacheExpanded
                        ) { mb in
                            var s = player.settings; s.audioCacheMaxMb = mb; player.updateSettings(s)
                        }
                        Button(action: { player.clearCache() }) {
                            Text(str.clearCacheBtn)
                                .font(.caption.weight(.bold))
                                .foregroundColor(KhoaFyColors.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(KhoaFyColors.surfaceLight)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .padding(14)
                    .background(KhoaFyColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // 7. Aurral URL (Admin only)
                    if client.isAdminUser {
                        sectionHeader("AURRAL (ADMIN)")
                        HStack {
                            TextField("https://aurral.nhacuakhoa.online", text: $aurralInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .foregroundColor(KhoaFyColors.textPrimary)
                            Button("Lưu") {
                                var s = player.settings; s.aurralUrl = aurralInput.trimmingCharacters(in: .whitespacesAndNewlines); player.updateSettings(s)
                            }
                            .foregroundColor(accent)
                        }
                        .padding(12)
                        .background(KhoaFyColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    Text("KhoaFy iOS v1.8.7")
                        .font(.caption)
                        .foregroundColor(KhoaFyColors.textSecondary.opacity(0.7))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 10)
                }
                .padding(16)
            }
            .background(KhoaFyColors.bg.ignoresSafeArea())
            .navigationTitle(str.settingsTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(str.close) { dismiss() } } }
            .onAppear { aurralInput = player.settings.aurralUrl }
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundColor(KhoaFyColors.textSecondary)
            .padding(.leading, 4)
    }

    private func langPill(_ title: String, code: String) -> some View {
        let sel = player.settings.language == code
        return Button(action: {
            var s = player.settings; s.language = code; player.updateSettings(s)
        }) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundColor(sel ? .black : KhoaFyColors.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(sel ? accent : KhoaFyColors.surfaceLight)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private func uiStylePill(_ title: String, id: String) -> some View {
        let sel = player.settings.uiStyle == id
        return Button(action: {
            var s = player.settings; s.uiStyle = id; player.updateSettings(s)
        }) {
            Text(title)
                .font(.caption.weight(.bold))
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .foregroundColor(sel ? .black : KhoaFyColors.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(sel ? accent : KhoaFyColors.surfaceLight)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private func seekPill(_ title: String, wave: Bool) -> some View {
        let sel = player.settings.waveformSeekBar == wave
        return Button(action: {
            var s = player.settings; s.waveformSeekBar = wave; player.updateSettings(s)
        }) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundColor(sel ? .black : KhoaFyColors.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(sel ? accent : KhoaFyColors.surfaceLight)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private func qualityDropdown(
        icon: String,
        title: String,
        current: Int,
        options: [(Int, String)],
        expanded: Binding<Bool>,
        onSelect: @escaping (Int) -> Void
    ) -> some View {
        let items = options.map { DropdownOption(id: $0.0, label: $0.1) }
        let curLabel = items.first(where: { $0.id == current })?.label ?? items.first?.label ?? ""
        return VStack(spacing: 4) {
            Button(action: { withAnimation { expanded.wrappedValue.toggle() } }) {
                HStack(spacing: 10) {
                    Image(systemName: icon).foregroundColor(accent).frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.subheadline.weight(.semibold)).foregroundColor(KhoaFyColors.textPrimary)
                        Text(curLabel).font(.caption.weight(.medium)).foregroundColor(accent)
                    }
                    Spacer()
                    Image(systemName: expanded.wrappedValue ? "chevron.up" : "chevron.down").foregroundColor(accent)
                }
                .padding(10)
                .background(accent.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            if expanded.wrappedValue {
                ForEach(items) { opt in
                    let sel = (opt.id == current)
                    Button(action: {
                        onSelect(opt.id)
                        withAnimation { expanded.wrappedValue = false }
                    }) {
                        HStack {
                            Text(opt.label)
                                .font(.subheadline.weight(sel ? .semibold : .regular))
                                .foregroundColor(sel ? accent : KhoaFyColors.textPrimary)
                            Spacer()
                            if sel { Image(systemName: "checkmark").foregroundColor(accent) }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(sel ? accent.opacity(0.14) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }
}
