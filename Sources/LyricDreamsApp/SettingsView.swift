import AppKit
import SwiftUI
import LyricCore

struct SettingsRoot: View {
    @ObservedObject var model: PlayerModel
    let beat: BeatMonitor

    var body: some View {
        TabView {
            StyleTab(model: model)
                .tabItem { Label("Effect", systemImage: "sparkles") }
            TypeTab(model: model)
                .tabItem { Label("Type", systemImage: "textformat") }
            ColorTab(model: model)
                .tabItem { Label("Color", systemImage: "paintpalette") }
            MotionTab(model: model)
                .tabItem { Label("Motion", systemImage: "wind") }
            PlaceTab(model: model)
                .tabItem { Label("Placement", systemImage: "rectangle.inset.filled") }
            GlowTab(model: model, beat: beat)
                .tabItem { Label("Edge light", systemImage: "light.max") }
        }
        .padding(.top, 6)
        .frame(width: 580, height: 560)
    }
}

// MARK: - Reusable rows

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var format: String = "%.2f"

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .frame(width: 150, alignment: .leading)
            Slider(value: $value, in: range)
            Text(String(format: format, value))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .trailing)
        }
    }
}

struct ColorRow: View {
    let title: String
    @Binding var value: RGBAColor

    var body: some View {
        ColorPicker(title, selection: Binding(
            get: { value.color },
            set: { value = RGBAColor(color: $0) }
        ), supportsOpacity: true)
    }
}

struct SectionBox<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold))
                .kerning(1.2)
                .foregroundStyle(.secondary)
            content
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Tabs

struct StyleTab: View {
    @ObservedObject var model: PlayerModel

    private let columns = [GridItem(.adaptive(minimum: 154), spacing: 10)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionBox(title: "Effect") {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(LyricEffect.allCases, id: \.self) { effect in
                            Button {
                                model.settings.effect = effect
                            } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: effect.symbol)
                                        .font(.system(size: 22, weight: .semibold))
                                    Text(effect.title)
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(model.settings.effect == effect
                                              ? Color.accentColor.opacity(0.22)
                                              : Color.gray.opacity(0.10))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(model.settings.effect == effect
                                                ? Color.accentColor
                                                : Color.gray.opacity(0.25),
                                                lineWidth: 1)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                switch model.settings.effect {
                case .fisheye:
                    SectionBox(title: "Fish eye") {
                        SliderRow(title: "Sphere strength", value: $model.settings.fisheyeBulge, range: 0...1, format: "%.0f%%")
                        Text("Lines flow top to bottom. The line being sung swells in the middle of the sphere.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                case .flythrough:
                    SectionBox(title: "Fly through") {
                        SliderRow(title: "Size", value: $model.settings.flyZoom, range: 0.4...2.0)
                        SliderRow(title: "Tilt", value: $model.settings.flyTilt, range: 0...3, format: "%.1f×")
                        SliderRow(title: "Dust", value: $model.settings.dustCount, range: 0...140, format: "%.0f")
                        SliderRow(title: "Dust strength", value: $model.settings.dustOpacity, range: 0...1)
                    }
                case .constellation:
                    SectionBox(title: "Constellations") {
                        SliderRow(title: "Words on screen", value: $model.settings.constellationKeep, range: 2...10, format: "%.0f")
                        SliderRow(title: "Fade after", value: $model.settings.constellationFade, range: 1...6, format: "%.0f words")
                        SliderRow(title: "Line width", value: $model.settings.constellationLineWidth, range: 0.5...6)
                        Toggle("Connect words with lines", isOn: $model.settings.constellationLinks)
                    }
                case .lines:
                    SectionBox(title: "Lines") {
                        Picker("Direction", selection: $model.settings.direction) {
                            ForEach(FlowDirection.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                case .waves:
                    SectionBox(title: "Waves") {
                        SliderRow(title: "Height", value: $model.settings.waveAmplitude, range: 0...160, format: "%.0f")
                        SliderRow(title: "Length", value: $model.settings.waveLength, range: 140...1200, format: "%.0f")
                    }
                }

                SectionBox(title: "Spacing") {
                    SliderRow(title: "Space between lines", value: $model.settings.lineSpacing, range: 40...400, format: "%.0f")
                    SliderRow(title: "Space between words", value: $model.settings.wordSpacing, range: 0...60, format: "%.0f")
                }

                Button("Reset all settings") {
                    model.settings = AppSettings()
                }
                .padding(.bottom, 12)
            }
            .padding(20)
        }
    }
}

struct TypeTab: View {
    @ObservedObject var model: PlayerModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionBox(title: "Font") {
                    Picker("Family", selection: $model.settings.fontName) {
                        Text("System").tag("")
                        Divider()
                        ForEach(AppSettings.fonts, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    Picker("Weight", selection: $model.settings.fontWeight) {
                        ForEach(FontWeightOption.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    SliderRow(title: "Size", value: $model.settings.fontSize, range: 18...140, format: "%.0f pt")
                    SliderRow(title: "Letter spacing", value: $model.settings.letterSpacing, range: -4...20, format: "%.1f")
                }

                SectionBox(title: "Preview") {
                    VStack(spacing: 0) {
                        HStack(spacing: CGFloat(model.settings.wordSpacing)) {
                            Text("Singing")
                                .font(Font(model.settings.nsFont()))
                                .foregroundStyle(model.settings.highlightColor.color)
                            Text("these")
                                .font(Font(model.settings.nsFont()))
                                .foregroundStyle(model.settings.textColor.color)
                            Text("words")
                                .font(Font(model.settings.nsFont()))
                                .foregroundStyle(model.settings.textColor.color.opacity(model.settings.upcomingOpacity))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 110)
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(20)
        }
    }
}

struct ColorTab: View {
    @ObservedObject var model: PlayerModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionBox(title: "Lyrics") {
                    ColorRow(title: "Base text", value: $model.settings.textColor)
                    ColorRow(title: "Highlighted word", value: $model.settings.highlightColor)
                    SliderRow(title: "Upcoming fade", value: $model.settings.upcomingOpacity, range: 0.05...1)
                    SliderRow(title: "Glow", value: $model.settings.glow, range: 0...2)
                }
                SectionBox(title: "Background") {
                    Picker("Style", selection: $model.settings.background) {
                        ForEach(BackgroundStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if model.settings.background == .gradient {
                        ColorRow(title: "Top", value: $model.settings.gradientTop)
                        ColorRow(title: "Bottom", value: $model.settings.gradientBottom)
                    }
                    if model.settings.background == .artwork {
                        SliderRow(title: "Blur", value: $model.settings.artworkBlur, range: 0...200, format: "%.0f")
                    }
                    SliderRow(title: "Darkness", value: $model.settings.dimOpacity, range: 0...1)
                }
            }
            .padding(20)
        }
    }
}

struct MotionTab: View {
    @ObservedObject var model: PlayerModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionBox(title: "Motion") {
                    SliderRow(title: "Speed", value: $model.settings.motionSpeed, range: 0.2...3, format: "%.1f×")
                    SliderRow(title: "Vibration", value: $model.settings.vibration, range: 0...3, format: "%.1f×")
                    SliderRow(title: "Frame rate", value: $model.settings.maxFPS, range: 20...60, format: "%.0f")
                }
                SectionBox(title: "Stage") {
                    SliderRow(title: "Vertical focus", value: $model.settings.focusY, range: 0.15...0.85)
                    Toggle("Show song title", isOn: $model.settings.showTitle)
                }
                Text("Every word is highlighted as it is sung. The highlight moves in real time with Apple Music or Spotify playback.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
        }
    }
}

struct GlowTab: View {
    @ObservedObject var model: PlayerModel
    @ObservedObject var beat: BeatMonitor

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionBox(title: "Edge light") {
                    Toggle("Turn on edge light", isOn: $model.settings.edgeLight.enabled)
                    Picker("Style", selection: $model.settings.edgeLight.style) {
                        ForEach(GlowStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                SectionBox(title: "Appearance") {
                    SliderRow(title: "Thickness", value: $model.settings.edgeLight.thickness, range: 4...60, format: "%.0f")
                    SliderRow(title: "Brightness", value: $model.settings.edgeLight.brightness, range: 0.1...1)
                    ColorPicker("Colour", selection: Binding(
                        get: { model.settings.edgeLight.color.color },
                        set: { model.settings.edgeLight.color = RGBAColor(color: $0) }
                    ), supportsOpacity: false)
                    if model.settings.edgeLight.style == .corners {
                        SliderRow(title: "Corner length", value: $model.settings.edgeLight.cornerLength, range: 40...400, format: "%.0f")
                    }
                }

                SectionBox(title: "Beat") {
                    if model.settings.edgeLight.style == .borders {
                        Toggle("Pulse border light with the beat", isOn: $model.settings.edgeLight.bordersBeat)
                    } else {
                        Toggle("Pulse corner light with the beat", isOn: $model.settings.edgeLight.cornersBeat)
                    }
                    Text("Needs permission to record system audio. Audio is only measured, never saved.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let problem = beat.problem {
                        Text(problem)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(20)
        }
    }
}

struct PlaceTab: View {
    @ObservedObject var model: PlayerModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionBox(title: "Where the lyrics live") {
                    Picker("Placement", selection: $model.settings.placement) {
                        ForEach(Placement.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.radioGroup)
                }

                SectionBox(title: "Lock screen") {
                    Text("A menu bar app cannot draw on the lock screen. To show these lyrics on the lock screen, open System Settings › Screen Saver and choose LyricDreams.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Open Screen Saver settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }

                SectionBox(title: "Current status") {
                    Text(model.status)
                        .font(.callout)
                    Text(model.session.track.isReal
                         ? "\(model.session.track.title) — \(model.session.track.artist)"
                         : "Nothing playing")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
    }
}
