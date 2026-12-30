import SwiftUI
import AppKit

struct AppearancePanel: View {
    @AppStorage("menuMotion.enabled") private var menuAnimation = false
    @AppStorage("menuMotion.downloads") private var animateDownloads = true
    @AppStorage("menuMotion.playback") private var animatePlayback = true
    @AppStorage("window.dockVisible") private var dockVisible = true
    var embeddedPage: String? = nil
    @EnvironmentObject var look: Appearance
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var page = "Style"
    @State private var libraryOpen = false
    @State private var customOpen = false
    @State private var query = ""
    @State private var brightness = "All"
    @State private var favoritesOnly = false
    private let roles = ["Background", "Accent", "Highlight", "Text"]
    private var transparencyPosition: Binding<Double> {
        Binding(get: { look.transparencyPosition }, set: { look.transparencyPosition = $0 })
    }
    private var surfaceStyle: Binding<String> {
        Binding(get: { look.cardSurfaces ? "Glass cards" : "Single surface" },
                set: { look.cardSurfaces = $0 == "Glass cards" })
    }
    private func matches(_ name: String, light: Bool, id: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return (term.isEmpty || name.localizedCaseInsensitiveContains(term))
            && (brightness == "All" || light == (brightness == "Light"))
            && (!favoritesOnly || look.favoriteThemes.contains(id))
    }
    private var builtIn: [LibraryTheme] {
        LibraryTheme.allCases.filter { matches($0.rawValue, light: $0.isLight, id: "theme:" + $0.id) }
    }
    private var imported: [PaletteEntry] {
        PaletteEntry.all.filter { matches($0.name, light: $0.isLight, id: "palette:" + $0.id) }
    }
    var body: some View {
        if let embeddedPage {
            VStack(alignment: .leading, spacing: 16) {
                if embeddedPage == "Style" { styleOptions } else { motionOptions }
            }.toggleStyle(SettingsSwitchStyle()).frame(maxWidth: .infinity, alignment: .leading)
        } else {
            standalone
        }
    }
    private var standalone: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("APPEARANCE").font(.system(size: 10, weight: .semibold)).tracking(2)
                        .foregroundStyle(look.style.accent)
                    Text("Style & motion").font(.system(size: 27, weight: .semibold)).tracking(-0.7)
                }
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(GlowButtonStyle()).keyboardShortcut(.defaultAction)
            }
            Picker("Appearance section", selection: $page) {
                Text("Style").tag("Style"); Text("Motion").tag("Motion")
            }.pickerStyle(.segmented)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if page == "Style" {
                        styleOptions
                    } else {
                        motionOptions
                    }
                }.toggleStyle(SettingsSwitchStyle()).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxHeight: 420)
            Divider()
            HStack {
                Text("Changes save automatically.").font(.caption).foregroundStyle(look.style.muted)
                Spacer()
                Button("Reset appearance") {
                    look.dockLayout = .bottom; look.theme = .cinema; look.glass = true; look.bloom = true; look.resetMotion()
                    look.grain = true; look.opacity = 0.86
                }.buttonStyle(GlowButtonStyle())
            }
        }.padding(26).frame(width: 560).foregroundStyle(look.style.foreground)
            .background { LibraryBackdrop() }
            .preferredColorScheme(look.style.scheme).tint(look.style.accent)
    }
    private var motionOptions: some View {
        VStack(alignment: .leading, spacing: 14) {
            PreferenceCard("Motion", icon: "waveform.path") {
                SettingToggle("Enable animations", isOn: $look.motion)
                SettingPicker("Animation refresh target", selection: $look.refreshQuality) {
                    ForEach(["Display", "120 Hz", "60 Hz", "30 Hz"], id: \.self) { Text($0).tag($0) }
                }.disabled(!look.motion)
                Text("Display follows the system cadence. Refresh targets apply to Cairo’s ambient lighting; native scrolling and controls follow macOS and your display.")
                    .font(.caption).foregroundStyle(look.style.muted)
                SettingPicker("Motion style", selection: $look.motionStyle) {
                    Text("Balanced").tag("Balanced")
                    Text("Cinematic").tag("Cinematic")
                }.pickerStyle(.segmented).disabled(!look.motion)
                HStack {
                    Text("Transition speed")
                    Spacer()
                    Text(String(format: "%.2f×", look.motionSpeed)).monospacedDigit().foregroundStyle(.secondary)
                }
                CairoSlider(value: $look.motionSpeed, range: 0.65...1.5, label: "Transition speed", step: 0.05)
                    .disabled(!look.motion)
            }
            PreferenceCard("Animation details", icon: "slider.horizontal.3") {
                SettingToggle("Scroll feedback", isOn: $look.scrollEffects)
                SettingToggle("Page transitions", isOn: $look.animatePages)
                SettingToggle("Sidebar and selection", isOn: $look.animateSidebar)
                SettingToggle("Button and hover feedback", isOn: $look.animateControls)
                SettingToggle("Ambient glass lighting", isOn: $look.ambient)
            }.disabled(!look.motion)
            PreferenceCard("Energy & accessibility", icon: "battery.50") {
                SettingPicker("Battery saving", selection: $look.energyMode) {
                    Text("Automatic").tag("Automatic")
                    Text("Always").tag("Always")
                    Text("Off").tag("Off")
                }.pickerStyle(.segmented)
                Text(look.savingEnergy ? "Battery saving is active. Motion is paused." : "Automatic pauses motion when macOS Low Power Mode is enabled.")
                    .font(.caption).foregroundStyle(look.style.muted)
                if reduceMotion {
                    Label("macOS Reduce Motion is enabled.", systemImage: "accessibility")
                        .font(.caption).foregroundStyle(look.style.muted)
                }
            }
        }
    }
    private var styleOptions: some View {
        VStack(alignment: .leading, spacing: 14) {
            PreferenceCard("Theme", icon: "circle.lefthalf.filled") {
                HStack {
                    Button {
                        withAnimation(reduceMotion ? nil : look.controlAnimation) { libraryOpen.toggle() }
                    } label: {
                        HStack {
                            Image(systemName: libraryOpen ? "chevron.down" : "chevron.right").font(.caption)
                            Text("Theme library")
                            Spacer()
                            Text(look.selectedName).foregroundStyle(look.style.muted)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    SettingInfo("Theme library")
                }
                if libraryOpen {
                    Picker("Themes", selection: $favoritesOnly) {
                        Text("All themes").tag(false)
                        Text("Favorites").tag(true)
                    }.pickerStyle(.segmented).labelsHidden()
                    TextField("Search themes", text: $query).textFieldStyle(.roundedBorder)
                    SettingPicker("Brightness", selection: $brightness) {
                        ForEach(["All", "Dark", "Light"], id: \.self) { Text($0).tag($0) }
                    }.pickerStyle(.segmented)
                    if favoritesOnly { accentFavorites }
                    if builtIn.isEmpty && imported.isEmpty {
                        Text(favoritesOnly && query.isEmpty ? "Star a theme to save it here." : "No matching themes.")
                            .font(.caption).foregroundStyle(look.style.muted)
                    } else {
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 8) {
                                ForEach(builtIn) { theme in
                                    paletteButton(id: "theme:" + theme.id, name: theme.rawValue,
                                                  base: theme.colors.0, accent: theme.colors.1,
                                                  selected: look.imported == nil && look.theme == theme) { look.theme = theme }
                                }
                                ForEach(imported) { entry in
                                    paletteButton(id: "palette:" + entry.id, name: entry.name,
                                                  base: entry.base, accent: entry.accent,
                                                  selected: look.imported == entry.id) { look.select(entry) }
                                }
                            }
                        }.frame(height: 180)
                    }
                }
                HStack {
                    Button {
                        withAnimation(reduceMotion ? nil : look.controlAnimation) { customOpen.toggle() }
                    } label: {
                        HStack {
                            Image(systemName: customOpen ? "chevron.down" : "chevron.right").font(.caption)
                            Text("Custom colors")
                            Spacer()
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    SettingInfo("Custom colors")
                }
                if customOpen {
                    ForEach(roles, id: \.self) { role in
                        HStack {
                            Text(role)
                            Spacer()
                            ColorPicker(role, selection: Binding(
                                get: { Color(hex: look.colorValue(role)) },
                                set: { color in
                                    guard let rgb = NSColor(color).usingColorSpace(.deviceRGB) else { return }
                                    let value = (Int(rgb.redComponent * 255) << 16) | (Int(rgb.greenComponent * 255) << 8) | Int(rgb.blueComponent * 255)
                                    look.overrides[role] = value
                                }
                            ), supportsOpacity: false).labelsHidden()
                            if role == "Accent" { accentStar(look.colorValue(role)) }
                            Button("Reset") { look.overrides.removeValue(forKey: role) }.disabled(look.overrides[role] == nil)
                        }
                    }
                }
            }
            PreferenceCard("Navigation", icon: "rectangle.3.group") {
                SettingPicker("Menu bar icon", selection: $look.menuMascot) {
                    ForEach(MenuMascot.allCases) { mascot in
                        Label { Text(mascot.rawValue) } icon: {
                            KairoGlyph(mascot: mascot).fill(look.style.accent).frame(width: 20, height: 20)
                        }.tag(mascot)
                    }
                }.pickerStyle(.menu)
                SettingToggle("Show navigation dock", isOn: $dockVisible)
                SettingToggle("Animate menu bar icon", isOn: $menuAnimation)
                if menuAnimation {
                    SettingToggle("During downloads", isOn: $animateDownloads)
                    SettingToggle("During playback", isOn: $animatePlayback)
                }
                SettingPicker("Dock layout", selection: $look.dockLayout) {
                    ForEach(DockLayout.allCases) { layout in Text(layout.rawValue).tag(layout) }
                }.pickerStyle(.menu)
                Text(look.dockLayout.description)
                    .font(.caption).foregroundStyle(look.style.muted)
            }
            PreferenceCard("Materials", icon: "square.on.square") {
                SettingPicker("Surface style", selection: surfaceStyle) {
                    Text("Glass cards").tag("Glass cards")
                    Text("Single surface").tag("Single surface")
                }.pickerStyle(.segmented)
                SettingToggle("System glass blur", isOn: $look.glass).disabled(reduceTransparency)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Transparency")
                        Spacer()
                        Text("\(Int(look.transparencyPosition.rounded()))%")
                            .monospacedDigit().foregroundStyle(look.style.muted)
                    }.font(.system(size: 12))
                    CairoSlider(value: transparencyPosition, range: 1...100, label: "Transparency level", step: 1)
                }.disabled(reduceTransparency)
                SettingPicker("Backdrop resolution", selection: $look.artworkQuality) {
                    Text("High").tag("High")
                    Text("Balanced").tag("Balanced")
                }.pickerStyle(.segmented).disabled(!look.artworkBackdrop)
                SettingToggle("Series artwork backdrop", isOn: $look.artworkBackdrop)
                EmberSlider(value: $look.artworkStrength, range: 0...1, label: "Artwork visibility").disabled(!look.artworkBackdrop || reduceTransparency)
                SettingToggle("Fine grain", isOn: $look.grain)
                Text(reduceTransparency ? "Reduce Transparency is enabled in macOS." : "100% is the maximum setting and uses 50% transparency to keep the interface readable.")
                    .font(.caption).foregroundStyle(look.style.muted)
            }
            PreferenceCard("Lighting", icon: "sun.max") {
                SettingToggle("Text glow on hover", isOn: $look.bloom)
                EmberSlider(value: $look.glowStrength, range: 0...1, label: "Glow intensity").disabled(!look.bloom)
            }
        }
    }
    private var accentFavorites: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Favorite accents").font(.caption.weight(.semibold))
                Spacer()
                Text("Current accent").font(.caption)
                accentStar(look.colorValue("Accent"))
            }
            if !look.favoriteAccents.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(look.favoriteAccents, id: \.self) { value in
                            let hex = String(format: "#%06X", value)
                            Button {
                                look.overrides["Accent"] = value
                            } label: {
                                Circle().fill(Color(hex: value)).frame(width: 26, height: 26)
                                    .overlay {
                                        if value == look.colorValue("Accent") {
                                            Image(systemName: "checkmark").foregroundStyle(look.style.onAccent)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .help(hex)
                            .accessibilityLabel("Apply accent " + hex)
                            .contextMenu {
                                Button("Remove from favorites") { look.favoriteAccents.removeAll { $0 == value } }
                            }
                        }
                    }.padding(.vertical, 3)
                }
            }
        }
    }

    private func accentStar(_ value: Int) -> some View {
        let saved = look.favoriteAccents.contains(value)
        let label = saved ? "Remove accent from favorites" : "Favorite accent"
        return Button {
            if saved { look.favoriteAccents.removeAll { $0 == value } }
            else { look.favoriteAccents.insert(value, at: 0) }
        } label: {
            Image(systemName: saved ? "star.fill" : "star").foregroundStyle(look.style.accent)
        }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }

    private func paletteButton(id: String, name: String, base: Int, accent: Int, selected: Bool,
                               action: @escaping () -> Void) -> some View {
        let saved = look.favoriteThemes.contains(id)
        let label = saved ? "Unfavorite " + name : "Favorite " + name
        return HStack(spacing: 6) {
            Button(action: action) {
                HStack(spacing: 7) {
                    Circle().fill(Color(hex: accent)).frame(width: 12, height: 12)
                    Text(name).font(.system(size: 11, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 0)
                    if selected { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
                }.contentShape(Rectangle())
            }.help(name)
            Button {
                if saved { look.favoriteThemes.remove(id) }
                else { look.favoriteThemes.insert(id) }
            } label: {
                Image(systemName: saved ? "star.fill" : "star").frame(width: 20, height: 20)
            }.help(label).accessibilityLabel(label)
        }
        .buttonStyle(.plain)
        .padding(8).background(Color(hex: base), in: RoundedRectangle(cornerRadius: 8))
        .foregroundStyle(Color(hex: PaletteEntry(name: name, base: base, accent: accent, highlight: accent, text: 0).isLight ? 0x202020 : 0xf5f5f5))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(look.style.foreground.opacity(selected ? 0.7 : 0.14)))
    }
}


private struct PreferenceCard<Content: View>: View {
    @EnvironmentObject var look: Appearance
    let title: String
    let icon: String
    @ViewBuilder var content: Content
    init(_ title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.icon = icon; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label(title, systemImage: icon).font(.system(size: 15, weight: .semibold))
            Rectangle().fill(look.style.foreground.opacity(0.09)).frame(height: 1)
            content
        }.frame(maxWidth: .infinity, alignment: .leading).padding(17).librarySurface(radius: CairoDesign.Radius.settings)
    }
}
