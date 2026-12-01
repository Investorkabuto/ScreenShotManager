import SwiftUI

/// 設定 → タイムラインの表示
///
/// シンプル（一覧）とダイナミック（カードが流れる）を切り替え、ダイナミックの動き方を微調整する。
/// 上部のプレビューは、スライダーを動かすとその場で動きが変わる。
struct TimelineDisplaySettingsView: View {
    @AppStorage(TimelinePrefs.styleKey) private var style: TimelineStyle = .simple
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var prefs = DynamicTimelinePrefs()
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section {
                Picker("タイムラインの表示", selection: $style) {
                    ForEach(TimelineStyle.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text(style == .simple
                     ? "日ごとに、時刻の線に沿って横長のカードを並べます。"
                     : "スクショを大きなカードで表示し、上にスワイプして次々にめくります。")
            }

            if style == .dynamic {
                Section {
                    Picker("動き方", selection: prefs.$motion) {
                        ForEach(TimelineMotion.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("動き方")
                } footer: {
                    Text(prefs.motion == .depth
                         ? "上下のカードが奥へ倒れ込み、中央のカードだけが手前に立ちます。"
                         : "左右交互に傾いたカードが、止まる位置に来るとまっすぐになります。")
                }

                Section("プレビュー") {
                    DynamicMotionPreview(
                        effect: prefs.effect(anchor: 16, gap: 18, reduceMotion: reduceMotion),
                        snap: prefs.snap
                    )
                    .frame(height: 320)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    if prefs.motion == .depth {
                        slider("倒れ込む角度", value: prefs.$depthAngle, range: 0...45, step: 1, unit: "°")
                    } else {
                        slider("傾く角度", value: prefs.$scatterAngle, range: 0...10, step: 0.5, unit: "°")
                        slider("左右へのずれ", value: prefs.$scatterOffset, range: 0...40, step: 1, unit: "pt")
                    }
                    percentSlider("上下のカードの大きさ", value: prefs.$neighborScale, range: 0.7...1.0)
                    percentSlider("上下のカードの薄さ", value: prefs.$neighborFade, range: 0...0.8)
                    Toggle("1枚ずつ止まる", isOn: prefs.$snap)
                    Picker("画像の大きさ", selection: prefs.$imageSize) {
                        ForEach(TimelineImageSize.allCases) { Text($0.label).tag($0) }
                    }
                } header: {
                    Text("詳細")
                } footer: {
                    if reduceMotion {
                        Text("iPhone の「視差効果を減らす」がオンのため、カードの傾きや縮小は表示されません。")
                    }
                }

                Section {
                    Button("標準に戻す") { confirmReset = true }
                }
            }
        }
        .tint(AppTheme.accent)
        .navigationTitle("タイムラインの表示")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("ダイナミック表示の設定を標準に戻します。", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("標準に戻す") { prefs.resetToDefaults() }
            Button("キャンセル", role: .cancel) {}
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(step < 1 ? String(format: "%.1f%@", value.wrappedValue, unit) : "\(Int(value.wrappedValue))\(unit)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: value, in: range, step: step)
        }
    }

    private func percentSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int((value.wrappedValue * 100).rounded()))%")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: value, in: range, step: 0.01)
        }
    }
}

/// 設定画面のプレビュー（サンプルのカードを同じ動きでスクロールできる）
private struct DynamicMotionPreview: View {
    let effect: DynamicCardEffect
    let snap: Bool

    private let samples: [(String, Color)] = [
        ("10:24", Color(red: 0.23, green: 0.51, blue: 0.96)),
        ("09:40", Color(red: 0.05, green: 0.48, blue: 0.36)),
        ("09:02", Color(red: 0.55, green: 0.49, blue: 0.96)),
        ("08:15", Color(red: 0.0, green: 0.57, blue: 0.42)),
        ("07:48", Color(red: 0.85, green: 0.33, blue: 0.31)),
        ("07:10", Color(red: 0.63, green: 0.47, blue: 0.31))
    ]

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(samples.indices, id: \.self) { index in
                    HStack(alignment: .top, spacing: 10) {
                        Text(samples[index].0)
                            .font(.caption.weight(.bold).monospacedDigit())
                            .frame(width: 40, alignment: .trailing)
                            .padding(.top, 4)
                        sampleCard(color: samples[index].1)
                            .modifier(DynamicCardMotion(effect: effect, index: index))
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.trailing, 12)
                    .padding(.bottom, effect.gap)
                }
            }
            .scrollTargetLayout()
            .padding(.bottom, 200)
        }
        .contentMargins(.top, effect.anchor, for: .scrollContent)
        .modifier(OptionalViewAlignedScroll(enabled: snap))
        .scrollIndicators(.hidden)
        .background(AppTheme.background)
        .accessibilityLabel("動きのプレビュー。上下にスクロールして確認できます")
    }

    private func sampleCard(color: Color) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Color(.tertiarySystemFill)
                RoundedRectangle(cornerRadius: 8)
                    .fill(color.gradient)
                    .frame(width: 70, height: 150)
                    .overlay(alignment: .top) {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(0..<4, id: \.self) { _ in
                                Capsule().fill(.white.opacity(0.6)).frame(height: 5)
                            }
                        }
                        .padding(10)
                    }
            }
            .frame(height: 166)
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(Color(.tertiaryLabel)).frame(height: 7)
                Capsule().fill(Color(.tertiaryLabel)).frame(width: 90, height: 7)
            }
            .padding(12)
        }
        .frame(width: 160)
        .background(AppTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.14), radius: 10, y: 6)
    }
}
